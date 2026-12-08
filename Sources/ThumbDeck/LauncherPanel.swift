import AppKit

/// A button that reports mouse enter and exit (for expanding groups and the name label).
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

/// Radial launcher that appears centred on the cursor.
///
/// The top-level buttons sit on the corners of a regular polygon around the cursor (4 = square, 5 = pentagon,
/// many = circle). Hovering a group (or clicking it) unfolds its contents on the next, larger concentric ring –
/// an arc centred on the group's angle, or a full ring when there are many buttons. Deeper levels work the same.
/// The window has a fixed size for the whole tree, so it never moves while groups unfold.
final class LauncherPanel: NSPanel {
    private static let buttonSize: CGFloat = 46
    private static let iconSize: CGFloat = 40
    private static let gap: CGFloat = 12
    /// Smallest radius of the first ring (so that a few icons do not crowd the cursor).
    private static let minRadius: CGFloat = 62
    /// Each further ring is at least this much larger than the previous one (and always clears the icons).
    private static let ringGrowth: CGFloat = 1.1
    private static let margin: CGFloat = 34 // room for the name label and the shadow

    /// The whole configuration.
    private var root: [ButtonConfig] = []
    /// Unfolded groups: index in the top level, then the index within each unfolded group, level by level.
    private var expanded: [Int] = []
    private var hoverTimer: Timer?
    /// Radii of the rings (one per level of the tree) for the current configuration.
    private var radii: [CGFloat] = []
    /// Paths that were visible after the last rebuild – new ones are animated in.
    private var visiblePaths = Set<[Int]>()

    /// Buttons with a second-press action that are currently "on" (key = path + action).
    private static var activeToggles = Set<String>()
    /// Where the focus was when each running toggle was started (to put the result back there on stop).
    private static var startFocus: [String: FocusSnapshot] = [:]

    /// Transparent container; with the "glass" background a blurred disc is put underneath the buttons.
    private let background = NSView()
    private let glassView = NSVisualEffectView()
    private let nameLabel = NameLabel()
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
        hasShadow = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        glassView.material = .hudWindow
        glassView.blendingMode = .behindWindow
        glassView.state = .active
        glassView.wantsLayer = true
        glassView.layer?.masksToBounds = true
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

    // MARK: - Geometry

    private static var pitch: CGFloat { iconSize + gap }

    /// Radius at which `count` icons fit around a full circle without overlapping.
    private static func fullRingRadius(_ count: Int) -> CGFloat {
        guard count > 1 else { return 0 }
        return pitch / (2 * sin(.pi / CGFloat(count)))
    }

    /// Radii of the three rings for the current tree: the first by the number of top-level buttons,
    /// each further one ≥ 10 % larger, clear of the previous ring, and big enough for its largest group.
    private func computeRadii() -> [CGFloat] {
        var radii = [max(Self.minRadius, Self.fullRingRadius(root.count))]
        // Groups can be nested without limit: one ring per level of the tree.
        var groups = root.filter { $0.kind == .group }.map { $0.children ?? [] }
        while !groups.isEmpty {
            let prev = radii.last!
            let base = max(prev * Self.ringGrowth, prev + Self.pitch + 8)
            let needed = groups.map { Self.arcFullRadius($0.count) }.max() ?? 0
            radii.append(max(base, needed))
            groups = groups.flatMap { $0 }.filter { $0.kind == .group }.map { $0.children ?? [] }
        }
        return radii
    }

    /// Radius from which an arc of `count` icons would need the full circle (beyond it they fit on an arc).
    private static func arcFullRadius(_ count: Int) -> CGFloat {
        CGFloat(count) * pitch / (2 * .pi)
    }

    /// Angles (radians, 0 = right, counter-clockwise) for `count` icons.
    /// Top level: polygon starting at the top, clockwise. Nested: an arc centred on `around`, or a full ring.
    private static func angles(count: Int, radius: CGFloat, around: CGFloat?) -> [CGFloat] {
        guard count > 0 else { return [] }
        guard let around else {
            let step = 2 * CGFloat.pi / CGFloat(count)
            // An even polygon is turned by half a step so that a square stands on its side, not on a corner.
            let start = CGFloat.pi / 2 - (count % 2 == 0 && count > 2 ? step / 2 : 0)
            return (0..<count).map { start - CGFloat($0) * step }
        }
        var step = pitch / radius
        if step * CGFloat(count) > 2 * .pi { step = 2 * .pi / CGFloat(count) }
        let start = around + step * CGFloat(count - 1) / 2
        return (0..<count).map { start - CGFloat($0) * step }
    }

    // MARK: - Layout

    /// Places the visible buttons on their rings.
    private func rebuild(animated: Bool) {
        background.subviews.forEach { $0.removeFromSuperview() }
        let size = Self.buttonSize
        let maxR = radii.last ?? Self.minRadius
        let side = 2 * (maxR + size / 2 + Self.margin)
        setContentSize(NSSize(width: side, height: side))
        background.frame = NSRect(x: 0, y: 0, width: side, height: side)
        let center = CGPoint(x: side / 2, y: side / 2)

        // Visible items: the top ring plus the rings of unfolded groups.
        var items: [(config: ButtonConfig, path: [Int], point: CGPoint, from: CGPoint)] = []
        var outer: CGFloat = 0
        func place(_ list: [ButtonConfig], prefix: [Int], level: Int, around: CGFloat?, from: CGPoint) {
            guard level < radii.count, !list.isEmpty else { return }
            let r = radii[level]
            outer = max(outer, r)
            let angs = Self.angles(count: list.count, radius: r, around: around)
            for (i, b) in list.enumerated() {
                let p = CGPoint(x: center.x + r * cos(angs[i]), y: center.y + r * sin(angs[i]))
                items.append((b, prefix + [i], p, from))
                if expanded.count > level, expanded[level] == i, b.kind == .group {
                    place(b.children ?? [], prefix: prefix + [i], level: level + 1, around: angs[i], from: p)
                }
            }
        }
        place(root, prefix: [], level: 0, around: nil, from: center)

        // Glass (optional): a disc just big enough for the visible rings.
        let showGlass = glassMode || root.isEmpty
        if showGlass {
            let r = root.isEmpty ? 90 : outer + size / 2 + 10
            glassView.frame = NSRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
            glassView.layer?.cornerRadius = r
            background.addSubview(glassView)
        }

        if root.isEmpty {
            let label = NSTextField(labelWithString: t("panel.empty"))
            label.alignment = .center
            label.frame = NSRect(x: center.x - 80, y: center.y - 20, width: 160, height: 40)
            label.maximumNumberOfLines = 2
            background.addSubview(label)
            return
        }

        var nowVisible = Set<[Int]>()
        for item in items {
            nowVisible.insert(item.path)
            let button = makeButton(for: item.config, path: item.path)
            let target = NSRect(x: item.point.x - size / 2, y: item.point.y - size / 2, width: size, height: size)
            background.addSubview(button)
            if animated, !visiblePaths.contains(item.path) {
                // New buttons slide out from the centre (or from their group).
                button.frame = NSRect(x: item.from.x - size / 2, y: item.from.y - size / 2, width: size, height: size)
                button.alphaValue = 0
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.18
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    button.animator().frame = target
                    button.animator().alphaValue = 1
                }
            } else {
                button.frame = target
            }
        }
        visiblePaths = nowVisible
        nameLabel.removeFromSuperview()
    }

    private func makeButton(for config: ButtonConfig, path: [Int]) -> NSButton {
        let button = HoverButton(title: "", target: self, action: #selector(buttonClicked(_:)))
        button.path = path
        button.onHover = { [weak self] path, entered in self?.hoverChanged(path: path, entered: entered) }
        button.bezelStyle = .regularSquare
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyUpOrDown
        button.image = config.icon.map { icon in
            let copy = icon.copy() as! NSImage
            copy.size = NSSize(width: Self.iconSize, height: Self.iconSize)
            return copy
        }
        // Soft shadow under the icon so it stands out without any panel around it.
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowBlurRadius = 6
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        button.shadow = shadow

        let s = Self.buttonSize
        if config.kind == .group {
            let isOpen = expanded.count >= path.count && Array(expanded.prefix(path.count)) == path
            if isOpen {
                // Unfolded group – a soft glow behind it.
                button.wantsLayer = true
                button.layer?.cornerRadius = s / 2
                button.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.35).cgColor
            }
            let badge = NSImageView(image: NSImage(systemSymbolName: isOpen ? "smallcircle.filled.circle.fill" : "ellipsis.circle.fill",
                                                   accessibilityDescription: nil)!)
            badge.contentTintColor = isOpen ? .controlAccentColor : .white
            badge.frame = NSRect(x: s - 15, y: s - 15, width: 13, height: 13)
            button.addSubview(badge)
        }
        if config.hasSecondAction, Self.activeToggles.contains(toggleKey(config, path: path)) {
            // Running (e.g. recording) – red dot, the next press stops the action.
            let dot = NSView(frame: NSRect(x: s - 14, y: s - 14, width: 10, height: 10))
            dot.wantsLayer = true
            dot.layer?.backgroundColor = NSColor.systemRed.cgColor
            dot.layer?.cornerRadius = 5
            button.addSubview(dot)
        }
        button.setAccessibilityLabel(config.name)
        return button
    }

    // MARK: - Name label

    /// Shows the button's name right under (or above) the hovered icon.
    private func showName(for path: [Int]) {
        guard let config = node(at: path),
              let button = background.subviews.compactMap({ $0 as? HoverButton }).first(where: { $0.path == path })
        else { return }
        var text = config.name.isEmpty ? config.toolTip : config.name
        if config.hasSecondAction, Self.activeToggles.contains(toggleKey(config, path: path)) {
            text += " – " + t("panel.running")
        }
        nameLabel.text = text
        let size = nameLabel.fittingSize
        let f = button.frame
        let below = f.midY >= background.bounds.midY || f.minY - size.height - 2 < 0
        var origin = NSPoint(x: f.midX - size.width / 2, y: below ? f.minY - size.height - 2 : f.maxY + 2)
        origin.x = min(max(origin.x, 2), background.bounds.width - size.width - 2)
        nameLabel.frame = NSRect(origin: origin, size: size)
        background.addSubview(nameLabel) // on top of everything
    }

    // MARK: - Unfolding groups

    private func hoverChanged(path: [Int], entered: Bool) {
        hoverTimer?.invalidate()
        guard entered else {
            nameLabel.removeFromSuperview()
            return
        }
        showName(for: path)
        hoverTimer = Timer.scheduledTimer(withTimeInterval: hoverDelay, repeats: false) { [weak self] _ in
            self?.applyHover(path)
        }
    }

    /// Hovering a button on level L keeps the unfolded groups above it; a group unfolds, another button folds levels ≥ L.
    private func applyHover(_ path: [Int]) {
        guard isVisible, let config = node(at: path) else { return }
        var newExpanded = Array(expanded.prefix(path.count - 1))
        if config.kind == .group, !(config.children ?? []).isEmpty {
            newExpanded.append(path.last!)
        }
        setExpanded(newExpanded, keepLabelFor: path)
    }

    private func setExpanded(_ value: [Int], keepLabelFor path: [Int]? = nil) {
        guard value != expanded else { return }
        expanded = value
        rebuild(animated: true)
        if let path { showName(for: path) }
    }

    // MARK: - Running

    @objc private func buttonClicked(_ sender: NSButton) {
        guard let path = (sender as? HoverButton)?.path else { return }
        run(path: path)
    }

    private func run(path: [Int]) {
        guard let config = node(at: path) else { return }
        if config.kind == .group {
            // A click on a group unfolds / folds it right away.
            hoverTimer?.invalidate()
            let isOpen = expanded.count >= path.count && Array(expanded.prefix(path.count)) == path
            setExpanded(isOpen ? Array(path.dropLast()) : path, keepLabelFor: path)
            return
        }
        hide()
        guard config.hasSecondAction else { config.perform(); return }
        // Toggle: first press = start, second = stop. ⌥ while clicking forces stop (when the state gets out of sync).
        let key = toggleKey(config, path: path)
        let forceStop = NSEvent.modifierFlags.contains(.option)
        if Self.activeToggles.contains(key) || forceStop {
            Self.activeToggles.remove(key)
            // Stop: first return the focus to where the action was started (e.g. dictation pastes its text
            // into the focused field), then send the second action.
            if let focus = Self.startFocus.removeValue(forKey: key) {
                focus.restore()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { config.perform(second: true) }
            } else {
                config.perform(second: true)
            }
        } else {
            Self.activeToggles.insert(key)
            // Remember the focus (needs Accessibility for the window, field and caret; asks once).
            KeyShortcut.ensureAccessibility(prompt: true)
            Self.startFocus[key] = FocusSnapshot.capture()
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
        glassView.alphaValue = 1 - CGFloat(config.effectiveGlassTransparency) / 100
        expanded = []
        visiblePaths = []
        radii = computeRadii()
        rebuild(animated: true)

        // Centre the panel on the cursor (shifted only as much as needed to stay on screen).
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        var origin = NSPoint(x: mouse.x - frame.width / 2, y: mouse.y - frame.height / 2)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX), visible.maxX - frame.width)
            origin.y = min(max(origin.y, visible.minY), visible.maxY - frame.height)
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
            if event.keyCode == 53 || event.keyCode == 51 { // Esc / Backspace: fold the last group, Esc closes at the top
                if !self.expanded.isEmpty { self.setExpanded(Array(self.expanded.dropLast())) }
                else if event.keyCode == 53 { self.hide() }
                return nil
            }
            // Keys 1–9 and 0 (= 10) – clockwise from the top, in the most recently unfolded ring.
            // By physical key, so that it also works on layouts where the digit row types letters.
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
        nameLabel.removeFromSuperview()
        orderOut(nil)
    }

    override func resignKey() {
        super.resignKey()
        hide()
    }
}

/// Small dark rounded label with the name of the hovered button.
private final class NameLabel: NSView {
    private let field = NSTextField(labelWithString: "")

    var text: String {
        get { field.stringValue }
        set { field.stringValue = newValue }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.78).cgColor
        field.font = .systemFont(ofSize: 11, weight: .medium)
        field.textColor = .white
        field.lineBreakMode = .byTruncatingTail
        field.translatesAutoresizingMaskIntoConstraints = false
        addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            field.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            field.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
            field.widthAnchor.constraint(lessThanOrEqualToConstant: 220),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Clicks go through the label to the icons underneath.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
