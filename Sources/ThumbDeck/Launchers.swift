import AppKit

/// Performing a button's action, and its icon.
extension ButtonConfig {
    var appURL: URL? {
        if let appPath, !appPath.isEmpty, FileManager.default.fileExists(atPath: appPath) {
            return URL(fileURLWithPath: appPath)
        }
        if let bundleID, !bundleID.isEmpty {
            return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        }
        return nil
    }

    var openURL: URL? { Self.parseURL(url) }
    var secondOpenURL: URL? { Self.parseURL(secondURL) }

    static func parseURL(_ text: String?) -> URL? {
        guard let t = text?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
        return URL(string: t)
    }

    var parsedShortcut: KeyShortcut? {
        shortcut.flatMap(KeyShortcut.init(string:))
    }

    var parsedSecondShortcut: KeyShortcut? {
        secondShortcut.flatMap(KeyShortcut.init(string:))
    }

    /// Does the button have a second-press action (start/stop toggle)?
    var hasSecondAction: Bool {
        switch kind {
        case .app, .group: return false
        case .shortcut: return parsedSecondShortcut != nil
        case .url: return secondOpenURL != nil
        }
    }

    var icon: NSImage? {
        if let custom = Self.image(forIconSpec: customIcon, tint: tileColor) { return custom }
        return defaultIcon
    }

    /// Tile colour for symbol icons, by kind.
    var tileColor: NSColor {
        switch kind {
        case .app: return .systemGray
        case .shortcut: return .systemGray
        case .url: return .systemIndigo
        case .group: return .systemBlue
        }
    }

    /// Image for a custom icon spec ("sf:…", "emoji:…", "file:…").
    /// Symbols and emoji are drawn on an app-icon-like tile, so that they have the same visual size as app icons.
    static func image(forIconSpec spec: String?, tint: NSColor = .systemBlue) -> NSImage? {
        guard let spec, let colon = spec.firstIndex(of: ":") else { return nil }
        let kind = spec[..<colon], value = String(spec[spec.index(after: colon)...])
        guard !value.isEmpty else { return nil }
        switch kind {
        case "sf":
            guard NSImage(systemSymbolName: value, accessibilityDescription: nil) != nil else { return nil }
            return tile(symbol: value, color: tint)
        case "emoji":
            return tile(emoji: value, color: NSColor(white: 0.93, alpha: 1))
        case "file":
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: value, isDirectory: &isDir) else { return nil }
            if isDir.boolValue || value.hasSuffix(".app") { return NSWorkspace.shared.icon(forFile: value) }
            return NSImage(contentsOfFile: value)
        default:
            return nil
        }
    }

    /// A rounded-square tile like a macOS app icon (same margins), with a white symbol or an emoji.
    static func tile(symbol: String? = nil, emoji: String? = nil, color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
            // macOS app icons leave ~10 % transparent margin around the shape.
            let shape = rect.insetBy(dx: 13, dy: 13)
            let path = NSBezierPath(roundedRect: shape, xRadius: 24, yRadius: 24)
            let top = color.blended(withFraction: 0.3, of: .white) ?? color
            NSGradient(starting: top, ending: color)?.draw(in: path, angle: -90)
            if let symbol,
               let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 46, weight: .semibold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))) {
                let s = img.size
                img.draw(in: NSRect(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2, width: s.width, height: s.height))
            }
            if let emoji {
                let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 62)]
                let text = emoji as NSString
                let size = text.size(withAttributes: attrs)
                text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attrs)
            }
            return true
        }
    }

    var defaultIcon: NSImage? {
        switch kind {
        case .app:
            guard let url = appURL else { return nil }
            return NSWorkspace.shared.icon(forFile: url.path)
        case .shortcut:
            return Self.tile(symbol: "keyboard", color: tileColor)
        case .url:
            // Icon of the app that opens the link (e.g. Wispr Flow), otherwise a link symbol.
            if let target = openURL, let app = NSWorkspace.shared.urlForApplication(toOpen: target) {
                return NSWorkspace.shared.icon(forFile: app.path)
            }
            return Self.tile(symbol: "link", color: tileColor)
        case .group:
            return Self.tile(symbol: "folder.fill", color: tileColor)
        }
    }

    var toolTip: String {
        switch kind {
        case .app: return name
        case .group: return "\(name) › (\(children?.count ?? 0))"
        case .shortcut:
            var tip = "\(name) (\(parsedShortcut?.displayString ?? shortcut ?? "?"))"
            if let s2 = parsedSecondShortcut { tip += " / " + t("button.secondPress", s2.displayString) }
            return tip
        case .url:
            var tip = "\(name) (\(url ?? "?"))"
            if let u2 = secondURL, secondOpenURL != nil { tip += " / " + t("button.secondPress", u2) }
            return tip
        }
    }

    /// Performs the action; `second` = the second-press action.
    func perform(second: Bool = false) {
        switch kind {
        case .group:
            return // the panel opens groups itself
        case .app:
            guard let url = appURL else {
                NSSound.beep()
                NSLog("ThumbDeck: app for “\(name)” not found")
                return
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
                if let error { NSLog("ThumbDeck: launching \(name) failed: \(error)") }
            }
        case .shortcut:
            guard let sc = second ? parsedSecondShortcut : parsedShortcut else {
                NSSound.beep()
                NSLog("ThumbDeck: invalid shortcut “\((second ? secondShortcut : shortcut) ?? "")”")
                return
            }
            // Wait a moment for the panel to disappear and focus to return to the original app.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { sc.post() }
        case .url:
            guard let target = second ? secondOpenURL : openURL else {
                NSSound.beep()
                NSLog("ThumbDeck: invalid link “\((second ? secondURL : url) ?? "")”")
                return
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false // e.g. Wispr Flow must not steal focus from the app being dictated into
            NSWorkspace.shared.open(target, configuration: config) { _, error in
                if let error { NSLog("ThumbDeck: opening \(target) failed: \(error)") }
            }
        }
    }
}
