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
        if let custom = Self.image(forIconSpec: customIcon) { return custom }
        return defaultIcon
    }

    /// Image for a custom icon spec ("sf:…", "emoji:…", "file:…").
    static func image(forIconSpec spec: String?) -> NSImage? {
        guard let spec, let colon = spec.firstIndex(of: ":") else { return nil }
        let kind = spec[..<colon], value = String(spec[spec.index(after: colon)...])
        guard !value.isEmpty else { return nil }
        switch kind {
        case "sf":
            return NSImage(systemSymbolName: value, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 32, weight: .regular))
        case "emoji":
            let size = NSSize(width: 64, height: 64)
            return NSImage(size: size, flipped: false) { rect in
                let font = NSFont.systemFont(ofSize: 50)
                let text = value as NSString
                let attrs: [NSAttributedString.Key: Any] = [.font: font]
                let t = text.size(withAttributes: attrs)
                text.draw(at: NSPoint(x: (rect.width - t.width) / 2, y: (rect.height - t.height) / 2), withAttributes: attrs)
                return true
            }
        case "file":
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: value, isDirectory: &isDir) else { return nil }
            if isDir.boolValue || value.hasSuffix(".app") { return NSWorkspace.shared.icon(forFile: value) }
            return NSImage(contentsOfFile: value)
        default:
            return nil
        }
    }

    var defaultIcon: NSImage? {
        switch kind {
        case .app:
            guard let url = appURL else { return nil }
            return NSWorkspace.shared.icon(forFile: url.path)
        case .shortcut:
            return NSImage(systemSymbolName: "keyboard", accessibilityDescription: "Keyboard shortcut")
        case .url:
            // Icon of the app that opens the link (e.g. Wispr Flow), otherwise a link symbol.
            if let target = openURL, let app = NSWorkspace.shared.urlForApplication(toOpen: target) {
                return NSWorkspace.shared.icon(forFile: app.path)
            }
            return NSImage(systemSymbolName: "link", accessibilityDescription: "Link")
        case .group:
            return NSImage(systemSymbolName: "folder.fill", accessibilityDescription: "Group")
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
