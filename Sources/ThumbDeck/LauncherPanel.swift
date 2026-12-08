import AppKit

/// A button that reports mouse enter and exit (for expanding groups).
private final class HoverButton: NSButton {
    var path: [Int] = []
    var onHover: (([Int], Bool) -> Void)?
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let a = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(a)
        area = a
    }

    override func mouseEntered(with event: NSEvent) { onHover?(path, true) }
    override func mouseExited(with event: NSEvent) { onHover?(path, false) }
}

/// Small floating panel with buttons (grid of 8 per row) that appears at the cursor.
/// After a short hover (or a click) a group expands below itself – a strip with its contents.
final class LauncherPanel: NSPanel {
    private static let buttonSize: CGFloat = 56
    private static let iconSize: CGFloat = 38
    private static let spacing: CGFloat = 8
    private static let padding: CGFloat = 10
    private static let stripPadding: CGFloat = 6
    private static let maxColumns = 8

    /// The whole configuration.
    private var root: [ButtonConfig] = []
    /// Expanded groups: index in the main level, optionally index within the group (2nd level).
    private var expanded: [Int] = []
    private var hoverTimer: Timer?

    /// Buttons with a second-press action that are currently "on" (key = path + action).
    private static var activeToggles = Set<String>()

    /// Transparent container; with the "glass" background a blurred layer is put underneath the buttons.
    private let background = NSView()
    private let glassView = NSVisualEffectView()
    private var glassMode = false
    private var hoverDelay: TimeInterval = AppConfig.defaultHoverDelay
    private var outsideClickMonitor: Any?
    private var localKeyMonitor: Any?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        glassView.material = .hudWindow
        glassView.blendingMode = .behindWindow
        glassView.state = .active
        glassView.wantsLayer = true
        glassView.layer?.cornerRadius = 16
        glassView.layer?.masksToBounds = true
        glassView.alphaValue = 0.75 // see-through glass
        contentView = background
    }

    override var canBecomeKey: Bool { true }

    // MARK: - Tree

    private func node(at path: [Int]) -> ButtonConfig? {
        var list = root
        var result: ButtonConfig?
        for i in path {
            guard list.indices.contains(i) else { return nil }
            result = list[i]
            list = list[i].children ?? []
        }
        return result
    }

    private func toggleKey(_ config: ButtonConfig, path: [Int]) -> String {
        let where_ = path.map(String.init).joined(separator: "/")
        return "\(where_)|\(config.kind.rawValue)|\(config.url ?? "")|\(config.secondURL ?? "")|\(config.shortcut ?? "")|\(config.secondShortcut ?? "")"
    }

    // MARK: - Layout

    /// Builds the grid; below a row with an expanded group inserts a strip with its contents (and possibly another below it).
    private func rebuild() {
        background.subviews.forEach { $0.removeFromSuperview() }
        let size = Self.buttonSize, spacing = Self.spacing, padding = Self.padding, sp = Self.stripPadding
        let cell = size + spacing

        // Positions are computed from the top (y grows downward) and flipped at the end.
        var items: [(config: ButtonConfig, path: [Int], x: CGFloat, y: CGFloat)] = []
        var strips: [(rect: NSRect, level: Int)] = []
        var y = padding
        var maxRight = padding

        func layout(_ list: [ButtonConfig], prefix: [Int], originX: CGFloat) {
            let level = prefix.count // 0 = main level
            let rowCount = Int(ceil(Double(list.count) / Double(Self.maxColumns)))
            for r in 0..<rowCount {
                let range = (r * Self.maxColumns)..<min(list.count, (r + 1) * Self.maxColumns)
                for i in range {
                    let x = originX + CGFloat(i % Self.maxColumns) * cell
                    items.append((list[i], prefix + [i], x, y))
                    maxRight = max(maxRight, x + size)
                }
                y += cell
                // Expanded group in this row → strip below it.
                if expanded.count > level, range.contains(expanded[level]),
                   let kids = list[expanded[level]].children, !kids.isEmpty {
                    let gi = expanded[level]
                    let groupX = originX + CGFloat(gi % Self.maxColumns) * cell
                    let top = y - spacing / 2
                    y = top + sp
                    let cols = min(kids.count, Self.maxColumns)
                    layout(kids, prefix: prefix + [gi], originX: groupX)
                    let bottom = y - spacing + sp
                    let stripWidth = CGFloat(cols) * cell - spacing + 2 * sp
                    strips.append((NSRect(x: groupX - sp, y: top, width: stripWidth, height: bottom - top), level + 1))
                    maxRight = max(maxRight, groupX - sp + stripWidth)
                    y = bottom + spacing
                }
            }
        }
        layout(root, prefix: [], originX: padding)

        let width = max(maxRight + padding, 220)
        let height = max(y - spacing + padding, size + 2 * padding)
        setContentSize(NSSize(width: width, height: height))
        background.frame = NSRect(x: 0, y: 0, width: width, height: height)
        // Glass background only when chosen (or for the "no buttons" note, which needs something to sit on).
        let showGlass = glassMode || root.isEmpty
        hasShadow = showGlass
        if showGlass {
            glassView.frame = background.bounds
            background.addSubview(glassView)
        }

        if root.isEmpty {
            let label = NSTextField(labelWithString: t("panel.empty"))
            label.frame = NSRect(x: padding, y: height / 2 - 10, width: width - 2 * padding, height: 20)
            label.alignment = .center
            background.addSubview(label)
            return
        }

        // Strips of expanded groups (beneath the buttons) – only on glass; without a background just the icons unfold.
        for strip in strips where glassMode {
            let v = NSView(frame: NSRect(x: strip.rect.minX, y: height - strip.rect.maxY,
                                         width: strip.rect.width, height: strip.rect.height))
            v.wantsLayer = true
            v.layer?.cornerRadius = 10
            v.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(strip.level == 1 ? 0.16 : 0.26).cgColor
            background.addSubview(v)
        }

        for item in items {
            let button = makeButton(for: item.config, path: item.path)
            button.frame = NSRect(x: item.x, y: height - item.y - size, width: size, height: size)
            background.addSubview(button)
        }
    }

    private func makeButton(for config: ButtonConfig, path: [Int]) -> NSButton {
        let isTop = path.count == 1
        let label = isTop ? "\(path[0] + 1)" : path.map { String($0 + 1) }.joined(separator: ".")
        let button = HoverButton(title: label, target: self, action: #selector(buttonClicked(_:)))
        button.path = path
        button.onHover = { [weak self] path, entered in self?.hoverChanged(path: path, entered: entered) }
        button.bezelStyle = .regularSquare
        button.isBordered = false
        // Number under the icon; without a background white with a shadow, so it is readable on anything.
        let numberShadow = NSShadow()
        numberShadow.shadowColor = NSColor.black.withAlphaComponent(0.8)
        numberShadow.shadowBlurRadius = 3
        numberShadow.shadowOffset = NSSize(width: 0, height: -1)
        var attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: isTop ? 11 : 9, weight: .bold)]
        if glassMode {
            attrs[.foregroundColor] = NSColor.labelColor
        } else {
            attrs[.foregroundColor] = NSColor.white
            attrs[.shadow] = numberShadow
        }
        button.attributedTitle = NSAttributedString(string: label, attributes: attrs)
        button.image = config.icon.map { icon in
            let copy = icon.copy() as! NSImage
            copy.size = NSSize(width: Self.iconSize, height: Self.iconSize)
            return copy
        }
        if !glassMode {
            // Soft shadow under the icon so it stands out without any panel around it.
            let iconShadow = NSShadow()
            iconShadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
            iconShadow.shadowBlurRadius = 6
            iconShadow.shadowOffset = NSSize(width: 0, height: -2)
            button.shadow = iconShadow
        }
        button.imageScaling = .scaleProportionallyUpOrDown
        button.imagePosition = button.image == nil ? .noImage : .imageAbove
        button.toolTip = "\(label) – \(config.toolTip)"

        if config.kind == .group {
            let isOpen = expanded.count >= path.count && Array(expanded.prefix(path.count)) == path
            if isOpen {
                // Expanded group – tinted, joins the strip below it.
                button.wantsLayer = true
                button.layer?.cornerRadius = 10
                button.layer?.backgroundColor = NSColor.controlAccentColor
                    .withAlphaComponent(path.count == 1 ? 0.16 : 0.26).cgColor
            }
            let chevron = NSImageView(image: NSImage(systemSymbolName: isOpen ? "chevron.down.circle.fill" : "chevron.right.circle.fill",
                                                     accessibilityDescription: nil)!)
            chevron.contentTintColor = isOpen ? .controlAccentColor : (glassMode ? .secondaryLabelColor : .white)
            chevron.frame = NSRect(x: Self.buttonSize - 16, y: Self.buttonSize - 16, width: 13, height: 13)
            button.addSubview(chevron)
        }
        if config.hasSecondAction, Self.activeToggles.contains(toggleKey(config, path: path)) {
            // Running (e.g. recording) – red dot, the next press stops the action.
            let dot = NSView(frame: NSRect(x: Self.buttonSize - 16, y: Self.buttonSize - 16, width: 10, height: 10))
            dot.wantsLayer = true
            dot.layer?.backgroundColor = NSColor.systemRed.cgColor
            dot.layer?.cornerRadius = 5
            button.addSubview(dot)
            button.toolTip! += " – " + t("panel.running")
        }
        return button
    }

    // MARK: - Expanding groups

    private func hoverChanged(path: [Int], entered: Bool) {
        hoverTimer?.invalidate()
        guard entered else { return }
        hoverTimer = Timer.scheduledTimer(withTimeInterval: hoverDelay, repeats: false) { [weak self] _ in
            self?.applyHover(path)
        }
    }

    /// Hovering a button at level L: expansions above it stay; a group expands, any other button collapses levels ≥ L.
    private func applyHover(_ path: [Int]) {
        guard isVisible, let config = node(at: path) else { return }
        var newExpanded = Array(expanded.prefix(path.count - 1))
        if config.kind == .group, !(config.children ?? []).isEmpty {
            newExpanded.append(path.last!)
        }
        setExpanded(newExpanded)
    }

    private func setExpanded(_ value: [Int]) {
        guard value != expanded else { return }
        expanded = value
        relayoutKeepingTopLeft()
    }

    /// Rebuilds the panel (expanding changes its size) – the top-left corner stays in place.
    private func relayoutKeepingTopLeft() {
        let oldTop = frame.maxY, oldLeft = frame.minX
        rebuild()
        var origin = NSPoint(x: oldLeft, y: oldTop - frame.height)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - frame.width - 4)
            origin.y = max(min(origin.y, visible.maxY - frame.height - 4), visible.minY + 4)
        }
        setFrameOrigin(origin)
    }

    // MARK: - Running

    @objc private func buttonClicked(_ sender: NSButton) {
        guard let path = (sender as? HoverButton)?.path else { return }
        run(path: path)
    }

    private func run(path: [Int]) {
        guard let config = node(at: path) else { return }
        if config.kind == .group {
            // Clicking a group expands / collapses it immediately.
            hoverTimer?.invalidate()
            let isOpen = expanded.count >= path.count && Array(expanded.prefix(path.count)) == path
            setExpanded(isOpen ? Array(path.dropLast()) : path)
            return
        }
        hide()
        guard config.hasSecondAction else { config.perform(); return }
        // Toggle: first press = start, second press = stop. ⌥ on click forces stop (if the state gets out of sync).
        let key = toggleKey(config, path: path)
        let forceStop = NSEvent.modifierFlags.contains(.option)
        if Self.activeToggles.contains(key) || forceStop {
            Self.activeToggles.remove(key)
            config.perform(second: true)
        } else {
            Self.activeToggles.insert(key)
            config.perform()
        }
    }

    // MARK: - Show / hide

    func toggleAtMouse() {
        isVisible ? hide() : showAtMouse()
    }

    func showAtMouse() {
        let config = ConfigStore.load()
        root = config.buttons
        hoverDelay = config.effectiveHoverDelay
        glassMode = config.glassBackground
        expanded = []
        rebuild()
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        var origin = NSPoint(x: mouse.x - frame.width / 2, y: mouse.y - frame.height - 12)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - frame.width - 4)
            if origin.y < visible.minY + 4 { origin.y = mouse.y + 12 } // above the cursor if there is no room below
            origin.y = max(min(origin.y, visible.maxY - frame.height - 4), visible.minY + 4)
        }
        setFrameOrigin(origin)
        alphaValue = 1
        makeKeyAndOrderFront(nil)

        removeMonitors()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.hide()
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible, event.window === self else { return event }
            if event.keyCode == 53 || event.keyCode == 51 { // Esc / Backspace: collapse the last group; at the top, Esc closes
                if !self.expanded.isEmpty { self.setExpanded(Array(self.expanded.dropLast())) }
                else if event.keyCode == 53 { self.hide() }
                return nil
            }
            // Keys 1–9 and 0 (= 10) – in the deepest expanded level, otherwise in the main one.
            // By physical key, so it also works on a Czech keyboard (where the digit row types letters).
            let digitKeys: [UInt16: Int] = [18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9, 29: 10,
                                            83: 1, 84: 2, 85: 3, 86: 4, 87: 5, 88: 6, 89: 7, 91: 8, 92: 9, 82: 10]
            if let number = digitKeys[event.keyCode] {
                let path = self.expanded + [number - 1]
                if self.node(at: path) != nil { self.run(path: path); return nil }
            }
            return event
        }
    }

    private func removeMonitors() {
        if let m = outsideClickMonitor { NSEvent.removeMonitor(m); outsideClickMonitor = nil }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m); localKeyMonitor = nil }
    }

    func hide() {
        hoverTimer?.invalidate()
        removeMonitors()
        orderOut(nil)
    }

    override func resignKey() {
        super.resignKey()
        hide()
    }
}
