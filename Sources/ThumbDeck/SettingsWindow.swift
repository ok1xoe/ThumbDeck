import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings window – editing buttons and groups (the whole tree at once).
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let model = SettingsModel()

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 600),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.title = t("settings.title")
        window.minSize = Self.minSize
        window.isReleasedWhenClosed = false
        super.init(window: window)
        let host = NSHostingController(rootView: SettingsView(model: model))
        // Don't let SwiftUI shrink the window to the (small) ideal size of the list.
        host.sizingOptions = []
        window.contentViewController = host
        window.setContentSize(Self.defaultSize)
        window.delegate = self
        window.center()
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Small enough for a laptop screen, large enough for both bottom bars to be fully visible.
    static let minSize = NSSize(width: 980, height: 420)
    static let defaultSize = NSSize(width: 1040, height: 640)

    func show() {
        window?.title = t("settings.title")
        // Never open squeezed (e.g. after the window was shrunk or the screen changed).
        if let w = window, w.frame.width < Self.minSize.width || w.frame.height < Self.minSize.height {
            w.setContentSize(Self.defaultSize)
            w.center()
        }
        if !model.isDirty { model.reload() } // don't throw away unsaved work
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        model.stopRecording()
        guard model.isDirty else { return true }
        let alert = NSAlert()
        alert.messageText = t("settings.unsavedTitle")
        alert.informativeText = t("settings.unsavedText")
        alert.addButton(withTitle: t("common.save"))
        alert.addButton(withTitle: t("common.cancel"))
        alert.addButton(withTitle: t("common.discard"))
        switch alert.runModal() {
        case .alertFirstButtonReturn: model.save(); return true
        case .alertThirdButtonReturn: model.reload(); return true
        default: return false
        }
    }

    func windowWillClose(_ notification: Notification) {
        model.stopRecording()
    }
}

/// One visible row of the tree.
struct TreeRow: Identifiable {
    let id: UUID
    let path: [Int]          // indices from the root
    var depth: Int { path.count }   // 1 = main level
}

final class SettingsModel: ObservableObject {
    /// The whole button tree.
    @Published var buttons: [ButtonConfig] = []
    @Published var savedButtons: [ButtonConfig] = []
    /// Panel settings (saved together with the buttons).
    @Published var hoverDelay = AppConfig.defaultHoverDelay
    @Published var glass = false
    @Published var transparency = Double(AppConfig.defaultGlassTransparency)
    private var savedPanel: (Double, Bool, Double) = (AppConfig.defaultHoverDelay, false, Double(AppConfig.defaultGlassTransparency))
    /// Collapsed groups (UI only).
    @Published var collapsed = Set<UUID>()
    /// Button (and whether the second action) for which a shortcut is being recorded.
    @Published var recording: RecordTarget?
    /// Button currently being dragged (drag & drop) and where it would be dropped.
    @Published var dragging: UUID?
    @Published var dropTarget: DropTarget?
    private var recordMonitor: Any?

    var isDirty: Bool { buttons != savedButtons || hoverDelay != savedPanel.0 || glass != savedPanel.1 || transparency != savedPanel.2 }

    // MARK: Tree

    /// Visible rows (contents of collapsed groups are skipped).
    var rows: [TreeRow] {
        var out: [TreeRow] = []
        func walk(_ list: [ButtonConfig], _ prefix: [Int]) {
            for (i, b) in list.enumerated() {
                out.append(TreeRow(id: b.id, path: prefix + [i]))
                if b.kind == .group, !collapsed.contains(b.id) { walk(b.children ?? [], prefix + [i]) }
            }
        }
        walk(buttons, [])
        return out
    }

    func locate(_ id: UUID) -> [Int]? {
        func find(_ list: [ButtonConfig], _ prefix: [Int]) -> [Int]? {
            for (i, b) in list.enumerated() {
                if b.id == id { return prefix + [i] }
                if let kids = b.children, let p = find(kids, prefix + [i]) { return p }
            }
            return nil
        }
        return find(buttons, [])
    }

    func node(_ id: UUID) -> ButtonConfig? {
        locate(id).map { Self.get(buttons, $0[...]) }
    }

    private static func get(_ list: [ButtonConfig], _ p: ArraySlice<Int>) -> ButtonConfig {
        let b = list[p.first!]
        return p.count == 1 ? b : get(b.children ?? [], p.dropFirst())
    }

    /// Mutates a list: the root (empty path) or the contents of the group at path `parent`.
    private static func mutateList(_ list: inout [ButtonConfig], parent p: ArraySlice<Int>, _ f: (inout [ButtonConfig]) -> Void) {
        guard let first = p.first else { f(&list); return }
        var kids = list[first].children ?? []
        mutateList(&kids, parent: p.dropFirst(), f)
        list[first].children = kids
    }

    func update(_ id: UUID, _ f: (inout ButtonConfig) -> Void) {
        guard let p = locate(id) else { return }
        Self.mutateList(&buttons, parent: p.dropLast()[...]) { list in f(&list[p.last!]) }
    }

    private func siblings(of p: [Int]) -> [ButtonConfig] {
        p.count == 1 ? buttons : (Self.get(buttons, p.dropLast()[...]).children ?? [])
    }

    // MARK: Load / save

    func reload() {
        stopRecording()
        let config = ConfigStore.load()
        buttons = config.buttons
        savedButtons = buttons
        hoverDelay = config.effectiveHoverDelay
        glass = config.glassBackground
        transparency = Double(config.effectiveGlassTransparency)
        savedPanel = (hoverDelay, glass, transparency)
        collapsed = []
    }

    func save() {
        // Save shortcuts in a normalized form (⌘⇧4), across the whole tree.
        // (The Accessibility permission is handled only when a shortcut is first sent.)
        for i in buttons.indices {
            buttons[i].forEachDeep { b in
                if let sc = b.parsedShortcut { b.shortcut = sc.displayString }
                if let sc = b.parsedSecondShortcut { b.secondShortcut = sc.displayString }
            }
        }
        ConfigStore.save(AppConfig(buttons: buttons, hoverDelay: hoverDelay, background: glass ? "glass" : "none",
                                   glassTransparency: Int(transparency.rounded())))
        savedButtons = buttons
        savedPanel = (hoverDelay, glass, transparency)
    }

    // MARK: Editing

    /// Adds a button or group to the main level, or into group `into`.
    func add(group: Bool = false, into parent: UUID? = nil) {
        var parentPath: [Int] = []
        if let parent {
            guard let p = locate(parent) else { return }
            parentPath = p
        }
        let item = group ? ButtonConfig(name: t("settings.newGroup"), kind: .group) : ButtonConfig(name: "", kind: .app)
        Self.mutateList(&buttons, parent: parentPath[...]) { $0.append(item) }
        if let parent { collapsed.remove(parent) }
    }

    func remove(_ id: UUID) {
        guard let p = locate(id) else { return }
        if recording?.id == id { stopRecording() }
        Self.mutateList(&buttons, parent: p.dropLast()[...]) { $0.remove(at: p.last!) }
    }

    /// Moves by one position among siblings.
    func move(_ id: UUID, by offset: Int) {
        guard let p = locate(id) else { return }
        Self.mutateList(&buttons, parent: p.dropLast()[...]) { list in
            let i = p.last!, j = i + offset
            guard list.indices.contains(j) else { return }
            list.swapAt(i, j)
        }
    }

    func canMoveUp(_ id: UUID) -> Bool { (locate(id)?.last ?? 0) > 0 }
    func canMoveDown(_ id: UUID) -> Bool {
        guard let p = locate(id) else { return false }
        return p.last! < siblings(of: p).count - 1
    }

    func toggleCollapsed(_ id: UUID) {
        if collapsed.contains(id) { collapsed.remove(id) } else { collapsed.insert(id) }
    }

    // MARK: Drag & drop

    /// Can `id` be dropped on `target` in the given zone (only into a group, never into its own subtree)?
    /// Groups can be nested without limit.
    func canDrop(_ id: UUID, on target: UUID, zone: DropZone) -> Bool {
        guard id != target, let from = locate(id), let to = locate(target), let targetNode = node(target) else { return false }
        if to.starts(with: from) { return false } // into its own subtree
        if zone == .into, targetNode.kind != .group { return false }
        return true
    }

    func drop(_ id: UUID, on target: UUID, zone: DropZone) {
        guard canDrop(id, on: target, zone: zone), let from = locate(id), let item = node(id) else { return }
        if recording?.id == id { stopRecording() }
        // Remove, then locate the target again (indices may have shifted) and insert.
        Self.mutateList(&buttons, parent: from.dropLast()[...]) { $0.remove(at: from.last!) }
        guard let to = locate(target) else { return }
        switch zone {
        case .into:
            Self.mutateList(&buttons, parent: to[...]) { $0.append(item) }
            collapsed.remove(target)
        case .before, .after:
            let at = to.last! + (zone == .after ? 1 : 0)
            Self.mutateList(&buttons, parent: to.dropLast()[...]) { $0.insert(item, at: at) }
        }
    }

    /// Move to the main level (at the end).
    func dropToRoot(_ id: UUID) {
        guard let from = locate(id), from.count > 1, let item = node(id) else { return }
        if recording?.id == id { stopRecording() }
        Self.mutateList(&buttons, parent: from.dropLast()[...]) { $0.remove(at: from.last!) }
        buttons.append(item)
    }

    // MARK: Apps and icons

    func chooseApp(for id: UUID) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = t("settings.choose")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        update(id) { b in
            b.appPath = url.path
            b.bundleID = Bundle(url: url)?.bundleIdentifier
            if b.name.isEmpty {
                b.name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            }
        }
    }

    func chooseIconFile(for id: UUID) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .application, .icns]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = t("settings.useAsIcon")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Keep a copy next to the configuration: the original may move, and a sandboxed app
        // could not read it again after a restart.
        update(id) { $0.customIcon = "file:" + (Self.storeIconCopy(of: url) ?? url.path) }
    }

    /// Saves the chosen image (or the icon of a chosen app) as a 512 px PNG in …/ThumbDeck/Icons.
    static func storeIconCopy(of url: URL) -> String? {
        let isApp = url.pathExtension == "app"
        guard let image = isApp ? NSWorkspace.shared.icon(forFile: url.path) : NSImage(contentsOf: url) else { return nil }
        let side = 512
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = NSSize(width: side, height: side)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        // Fit the image into the square, keeping its aspect ratio.
        let s = image.size
        let k = s.width > 0 && s.height > 0 ? min(CGFloat(side) / s.width, CGFloat(side) / s.height) : 1
        let w = s.width * k, h = s.height * k
        image.draw(in: NSRect(x: (CGFloat(side) - w) / 2, y: (CGFloat(side) - h) / 2, width: w, height: h))
        NSGraphicsContext.restoreGraphicsState()
        let dir = ConfigStore.fileURL.deletingLastPathComponent().appendingPathComponent("Icons", isDirectory: true)
        let dest = dir.appendingPathComponent(UUID().uuidString + ".png")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            guard let png = rep.representation(using: .png, properties: [:]) else { return nil }
            try png.write(to: dest)
            return dest.path
        } catch {
            return nil
        }
    }

    // MARK: Shortcut recording

    func toggleRecording(for target: RecordTarget) {
        if recording == target { stopRecording(); return }
        stopRecording()
        recording = target
        recordMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let target = self.recording else { return event }
            let sc = KeyShortcut(event: event)
            // Esc on its own cancels recording.
            if event.keyCode == 53, sc?.modifiers.isEmpty == true { self.stopRecording(); return nil }
            if let sc {
                self.update(target.id) { b in
                    if target.second { b.secondShortcut = sc.displayString } else { b.shortcut = sc.displayString }
                    if b.name.isEmpty { b.name = sc.displayString }
                }
            }
            self.stopRecording()
            return nil
        }
    }

    func stopRecording() {
        if let m = recordMonitor { NSEvent.removeMonitor(m); recordMonitor = nil }
        recording = nil
    }
}

struct RecordTarget: Equatable {
    let id: UUID
    let second: Bool
}

// MARK: - Window

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject private var lang = Lang.shared
    @State private var rootTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                        ButtonRow(model: model, row: row)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(index % 2 == 1 ? Color.primary.opacity(0.04) : Color.clear)
                            .modifier(RowDropModifier(model: model, id: row.id,
                                                      isGroup: model.node(row.id)?.kind == .group))
                    }
                    // Empty space below the list = move to the main level.
                    Color.clear
                        .frame(height: 40)
                        .overlay(alignment: .top) {
                            if rootTargeted { Rectangle().fill(Color.accentColor).frame(height: 3) }
                        }
                        .onDrop(of: [.plainText], isTargeted: Binding(
                            get: { rootTargeted },
                            set: { rootTargeted = $0 && (model.dragging.flatMap(model.locate)?.count ?? 0) > 1 })) { _ in
                            defer { model.dragging = nil; model.dropTarget = nil }
                            guard let d = model.dragging else { return false }
                            model.dropToRoot(d)
                            return true
                        }
                }
                .padding(.vertical, 4)
            }

            Divider()
            // Panel appearance and behaviour.
            HStack(spacing: 16) {
                Text(t("settings.panel")).font(.headline).fixedSize()
                // Unfold delay: type any number, or pick a preset from the ▾ menu.
                HStack(spacing: 4) {
                    Text(t("settings.hoverDelay")).fixedSize()
                    TextField("", value: Binding(
                        get: { model.hoverDelay },
                        set: { model.hoverDelay = AppConfig.clampHoverDelay($0) }),
                              format: .number.precision(.fractionLength(0...2)))
                        .multilineTextAlignment(.trailing)
                        .frame(width: 52)
                    Menu {
                        ForEach(AppConfig.hoverDelayChoices, id: \.self) { v in
                            Button(t("settings.seconds", v.formatted(.number.precision(.fractionLength(0...2))))) {
                                model.hoverDelay = v
                            }
                        }
                    } label: { Image(systemName: "chevron.down") }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 18)
                    Text("s")
                }
                .help(t("settings.hoverDelayHelp"))
                Picker(t("settings.background"), selection: $model.glass) {
                    Text(t("settings.backgroundNone")).tag(false)
                    Text(t("settings.backgroundGlass")).tag(true)
                }
                .fixedSize()
                if model.glass {
                    // Transparency of the glass: just a slider (stored in whole per cent, 0 = solid, 100 = clear).
                    HStack(spacing: 10) {
                        Text(t("settings.transparency"))
                            .fixedSize()
                        Slider(value: Binding(get: { model.transparency },
                                              set: { model.transparency = $0.rounded() }), in: 0...100)
                            .frame(width: 220)
                    }
                    .padding(.leading, 8)
                    .help(t("settings.transparencyHelp"))
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .fixedSize(horizontal: false, vertical: true) // never squeezed

            Divider()
            HStack {
                Button {
                    model.add()
                } label: {
                    Label(t("settings.addButton"), systemImage: "plus")
                }
                Button {
                    model.add(group: true)
                } label: {
                    Label(t("settings.addGroup"), systemImage: "folder.badge.plus")
                }
                Button(t("settings.configFile")) {
                    NSWorkspace.shared.activateFileViewerSelecting([ConfigStore.fileURL])
                }
                .help(ConfigStore.fileURL.path)
                Spacer()
                Button(t("settings.revert")) { model.reload() }
                    .disabled(!model.isDirty)
                Button(t("common.save")) { model.stopRecording(); model.save() }
                    .keyboardShortcut("s", modifiers: .command)
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.isDirty)
            }
            .padding(12)
            .fixedSize(horizontal: false, vertical: true) // never squeezed
        }
        .frame(minWidth: SettingsWindowController.minSize.width, minHeight: SettingsWindowController.minSize.height)
    }
}

// MARK: - Row

struct ButtonRow: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject private var lang = Lang.shared
    let row: TreeRow

    private static let indentStep: CGFloat = 26
    /// Width of the Name field at the main level; nested levels shrink it by the indent so field ends line up.
    private static let nameWidth: CGFloat = 260
    private static let kindWidth: CGFloat = 118
    /// Where the action editor column starts (indent + handle + chevron + number + icon + name + kind + spacing).
    /// Deep levels keep at least this much room for the name (then the columns stop lining up).
    private static let minNameWidth: CGFloat = 140
    private static func editorOffset(indent: CGFloat) -> CGFloat {
        max(minNameWidth, nameWidth - indent) + indent + 16 + 14 + 32 + kindWidth + 5 * 8
    }
    private var id: UUID { row.id }

    private var binding: Binding<ButtonConfig> {
        Binding(
            get: { model.node(id) ?? ButtonConfig(name: "", kind: .app) },
            set: { new in
                guard let old = model.node(id) else { return }
                // A group can't be created at the deepest level, nor removed while it has contents.
                if old.kind == .group, new.kind != .group, !(old.children ?? []).isEmpty { NSSound.beep(); return }
                model.update(id) { $0 = new }
            })
    }

    var body: some View {
        let button = binding.wrappedValue
        let indent = CGFloat(row.depth - 1) * Self.indentStep
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Color.clear.frame(width: indent, height: 1)
                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 28)
                    .contentShape(Rectangle())
                    .help(t("settings.dragHelp"))
                    .onDrag {
                        model.dragging = id
                        return NSItemProvider(object: id.uuidString as NSString)
                    }

                // Collapse chevron for a group, otherwise a spacer.
                if button.kind == .group {
                    Button { model.toggleCollapsed(id) } label: {
                        Image(systemName: model.collapsed.contains(id) ? "chevron.right" : "chevron.down")
                            .frame(width: 14)
                    }
                    .buttonStyle(.borderless)
                    .help(model.collapsed.contains(id) ? t("settings.expand") : t("settings.collapse"))
                } else {
                    Color.clear.frame(width: 14, height: 1)
                }

                IconPicker(model: model, id: id, image: button.icon, hasCustom: button.customIcon != nil)

                TextField(t("settings.name"), text: binding.name)
                    .frame(width: max(Self.minNameWidth, Self.nameWidth - indent))

                Picker("", selection: binding.kind) {
                    Text(t("kind.app")).tag(ActionKind.app)
                    Text(t("kind.shortcut")).tag(ActionKind.shortcut)
                    Text(t("kind.url")).tag(ActionKind.url)
                    Text(t("kind.group")).tag(ActionKind.group)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: Self.kindWidth)

                switch button.kind {
                case .app:
                    Text(button.appURL.map { FileManager.default.displayName(atPath: $0.path) } ?? t("settings.noApp"))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(button.appURL == nil ? .secondary : .primary)
                        .help(button.appURL?.path ?? "")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(t("settings.chooseApp")) { model.chooseApp(for: id) }
                case .shortcut:
                    shortcutEditor(\.shortcut, second: false)
                case .url:
                    urlEditor(\.url, placeholder: t("settings.urlPlaceholder"))
                case .group:
                    Text(itemsLabel(button.children?.count ?? 0))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { model.add(into: id) } label: { Label(t("settings.addToGroup"), systemImage: "plus") }
                        .help(t("settings.addToGroupHelp"))
                }

                Button { model.move(id, by: -1) } label: { Image(systemName: "chevron.up") }
                    .buttonStyle(.borderless)
                    .disabled(!model.canMoveUp(id))
                Button { model.move(id, by: 1) } label: { Image(systemName: "chevron.down") }
                    .buttonStyle(.borderless)
                    .disabled(!model.canMoveDown(id))
                Button { model.remove(id) } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
                    .help(button.kind == .group ? t("settings.removeGroup") : t("settings.removeButton"))
            }
            if button.kind == .shortcut || button.kind == .url {
                HStack(spacing: 8) {
                    Text(t("settings.secondPress"))
                        .foregroundStyle(.secondary)
                        .frame(width: Self.editorOffset(indent: indent), alignment: .trailing)
                        .help(t("settings.secondPressHelp"))
                    if button.kind == .shortcut {
                        shortcutEditor(\.secondShortcut, second: true)
                    } else {
                        urlEditor(\.secondURL, placeholder: t("settings.secondUrlPlaceholder"))
                    }
                    Color.clear.frame(width: 76, height: 1) // space below the buttons on the right
                }
            }
        }
    }

    private func itemsLabel(_ n: Int) -> String {
        switch n {
        case 0: return t("settings.groupEmpty")
        case 1: return t("settings.groupOne")
        case 2...4: return t("settings.groupFew", n)
        default: return t("settings.groupMany", n)
        }
    }

    private func urlEditor(_ keyPath: WritableKeyPath<ButtonConfig, String?>, placeholder: String) -> some View {
        let value = binding.wrappedValue[keyPath: keyPath] ?? ""
        return TextField(placeholder, text: Binding(
            get: { binding.wrappedValue[keyPath: keyPath] ?? "" },
            set: { binding.wrappedValue[keyPath: keyPath] = $0 }))
            .foregroundStyle(!value.isEmpty && ButtonConfig.parseURL(value) == nil ? .red : .primary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func shortcutEditor(_ keyPath: WritableKeyPath<ButtonConfig, String?>, second: Bool) -> some View {
        let target = RecordTarget(id: id, second: second)
        let recording = model.recording == target
        let text = Binding<String>(
            get: { binding.wrappedValue[keyPath: keyPath] ?? "" },
            set: { binding.wrappedValue[keyPath: keyPath] = $0 })
        let raw = binding.wrappedValue[keyPath: keyPath]
        let parsed = raw.flatMap(KeyShortcut.init(string:))
        let invalid = !(raw ?? "").isEmpty && parsed == nil

        HStack(spacing: 6) {
            TextField(t("settings.shortcutPlaceholder"), text: text)
                .foregroundStyle(invalid ? .red : .primary)
                .disabled(recording)
                .help(invalid ? t("settings.shortcutInvalid") : (parsed?.displayString ?? t("settings.shortcutHint")))
            if let parsed, parsed.displayString != raw {
                Text(parsed.displayString).foregroundStyle(.secondary)
            }
            Button(recording ? t("settings.recording") : t("settings.record")) { model.toggleRecording(for: target) }
                .tint(recording ? .red : nil)
                .help(t("settings.recordHelp"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Icon picker

struct IconPicker: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject private var lang = Lang.shared
    let id: UUID
    let image: NSImage?
    let hasCustom: Bool
    @State private var showing = false
    @State private var emoji = ""

    static let symbols: [String] = [
        "folder.fill", "star.fill", "heart.fill", "bolt.fill", "sparkles", "brain.head.profile",
        "message.fill", "bubble.left.and.bubble.right.fill", "phone.fill", "envelope.fill", "globe", "safari.fill",
        "terminal.fill", "chevron.left.forwardslash.chevron.right", "hammer.fill", "wrench.and.screwdriver.fill",
        "gearshape.fill", "doc.fill", "doc.text.fill", "tray.full.fill", "calendar", "clock.fill",
        "music.note", "headphones", "mic.fill", "waveform", "camera.fill", "photo.fill",
        "video.fill", "gamecontroller.fill", "cart.fill", "creditcard.fill", "house.fill", "briefcase.fill",
        "person.fill", "person.2.fill", "lock.fill", "key.fill", "cloud.fill", "antenna.radiowaves.left.and.right",
        "dot.radiowaves.left.and.right", "network", "cpu", "desktopcomputer", "keyboard", "printer.fill",
        "book.fill", "graduationcap.fill", "paintbrush.fill", "scissors", "map.fill", "airplane",
        "car.fill", "leaf.fill", "flame.fill", "moon.fill", "sun.max.fill", "bell.fill",
        "flag.fill", "bookmark.fill", "tag.fill", "link", "magnifyingglass", "chart.bar.fill",
        "list.bullet", "checkmark.circle.fill", "1.circle.fill", "2.circle.fill", "3.circle.fill", "a.circle.fill",
    ].filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }

    var body: some View {
        Button { showing.toggle() } label: {
            Image(nsImage: image ?? NSImage(systemSymbolName: "questionmark.square.dashed", accessibilityDescription: nil)!)
                .resizable()
                .scaledToFit()
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.borderless)
        .frame(width: 32)
        .help(t("icon.change"))
        .popover(isPresented: $showing, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                Text(t("icon.symbol")).font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 12), spacing: 6) {
                    ForEach(Self.symbols, id: \.self) { name in
                        Button {
                            model.update(id) { $0.customIcon = "sf:" + name }
                            showing = false
                        } label: {
                            Image(systemName: name).font(.system(size: 17)).frame(width: 30, height: 30)
                        }
                        .buttonStyle(.borderless)
                        .help(name)
                    }
                }
                Divider()
                HStack {
                    Text(t("icon.emoji")).font(.headline)
                    TextField(t("icon.emojiPlaceholder"), text: $emoji)
                        .frame(width: 90)
                        .onSubmit(applyEmoji)
                    Button(t("icon.use"), action: applyEmoji)
                        .disabled(emoji.trimmingCharacters(in: .whitespaces).isEmpty)
                    Text(t("icon.emojiHint")).foregroundStyle(.secondary).font(.caption)
                }
                Divider()
                HStack {
                    Button(t("icon.file")) {
                        showing = false
                        DispatchQueue.main.async { model.chooseIconFile(for: id) }
                    }
                    Spacer()
                    Button(t("icon.default")) {
                        model.update(id) { $0.customIcon = nil }
                        showing = false
                    }
                    .disabled(!hasCustom)
                }
            }
            .padding(14)
        }
    }

    private func applyEmoji() {
        let e = emoji.trimmingCharacters(in: .whitespaces)
        guard let first = e.first else { return }
        model.update(id) { $0.customIcon = "emoji:" + String(first) }
        emoji = ""
        showing = false
    }
}

// MARK: - Drag & drop

enum DropZone { case before, after, into }

struct DropTarget: Equatable {
    let id: UUID
    let zone: DropZone
}

/// Row as a drop target: top/bottom half = before/after, middle of a group = into the group.
struct RowDropModifier: ViewModifier {
    @ObservedObject var model: SettingsModel
    let id: UUID
    let isGroup: Bool
    @State private var height: CGFloat = 40

    func body(content: Content) -> some View {
        let target = model.dropTarget?.id == id ? model.dropTarget?.zone : nil
        content
            .background(GeometryReader { geo in
                Color.clear
                    .onAppear { height = geo.size.height }
                    .onChange(of: geo.size.height) { height = $0 }
            })
            .overlay(alignment: .top) {
                if target == .before { Rectangle().fill(Color.accentColor).frame(height: 3) }
            }
            .overlay(alignment: .bottom) {
                if target == .after { Rectangle().fill(Color.accentColor).frame(height: 3) }
            }
            .overlay {
                if target == .into {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.accentColor, lineWidth: 2)
                        .background(Color.accentColor.opacity(0.12).clipShape(RoundedRectangle(cornerRadius: 6)))
                        .allowsHitTesting(false)
                }
            }
            .onDrop(of: [.plainText], delegate: RowDropDelegate(model: model, id: id, isGroup: isGroup, height: height))
    }
}

struct RowDropDelegate: DropDelegate {
    let model: SettingsModel
    let id: UUID
    let isGroup: Bool
    let height: CGFloat

    private func zone(_ info: DropInfo) -> DropZone? {
        guard let d = model.dragging else { return nil }
        let y = info.location.y
        if isGroup, y > height * 0.25, y < height * 0.75, model.canDrop(d, on: id, zone: .into) { return .into }
        let edge: DropZone = y < height / 2 ? .before : .after
        return model.canDrop(d, on: id, zone: edge) ? edge : nil
    }

    func validateDrop(info: DropInfo) -> Bool { model.dragging != nil && model.dragging != id }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard let z = zone(info) else {
            if model.dropTarget?.id == id { model.dropTarget = nil }
            return DropProposal(operation: .forbidden)
        }
        let t = DropTarget(id: id, zone: z)
        if model.dropTarget != t { model.dropTarget = t }
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        if model.dropTarget?.id == id { model.dropTarget = nil }
    }

    func performDrop(info: DropInfo) -> Bool {
        defer { model.dropTarget = nil; model.dragging = nil }
        guard let d = model.dragging, let z = zone(info) else { return false }
        model.drop(d, on: id, zone: z)
        return true
    }
}
