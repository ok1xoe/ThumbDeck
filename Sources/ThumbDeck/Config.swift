import AppKit

/// What a button does.
enum ActionKind: String, Codable, CaseIterable {
    case app        // launches an app
    case shortcut   // sends a keyboard shortcut
    case url        // opens a link (e.g. wispr-flow://start-hands-free)
    case group      // group – opens another level of buttons
}

/// A single button in the panel.
struct ButtonConfig: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var kind: ActionKind
    /// Path to the .app (preferred) …
    var appPath: String?
    /// … or a bundle ID (used by the default configuration).
    var bundleID: String?
    /// Shortcut in text form, e.g. "⌘⇧4" or "cmd+shift+4".
    var shortcut: String?
    /// Link for the .url kind.
    var url: String?
    /// Optional action for the second press (the button then toggles start/stop), e.g. wispr-flow://stop-hands-free.
    var secondURL: String?
    var secondShortcut: String?
    /// Group contents (.group kind).
    var children: [ButtonConfig]?
    /// Custom icon: "sf:symbol-name", "emoji:🤖" or "file:/path/to/image-or.app". nil = default.
    var customIcon: String?

    enum CodingKeys: String, CodingKey {
        case name, kind, appPath, bundleID, shortcut, url, secondURL, secondShortcut, children
        case customIcon = "icon"
    }

    init(name: String, kind: ActionKind, appPath: String? = nil, bundleID: String? = nil, shortcut: String? = nil, url: String? = nil) {
        self.url = url
        self.name = name
        self.kind = kind
        self.appPath = appPath
        self.bundleID = bundleID
        self.shortcut = shortcut
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        kind = try c.decodeIfPresent(ActionKind.self, forKey: .kind) ?? .app
        appPath = try c.decodeIfPresent(String.self, forKey: .appPath)
        bundleID = try c.decodeIfPresent(String.self, forKey: .bundleID)
        shortcut = try c.decodeIfPresent(String.self, forKey: .shortcut)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        secondURL = try c.decodeIfPresent(String.self, forKey: .secondURL)
        secondShortcut = try c.decodeIfPresent(String.self, forKey: .secondShortcut)
        children = try c.decodeIfPresent([ButtonConfig].self, forKey: .children)
        customIcon = try c.decodeIfPresent(String.self, forKey: .customIcon)
    }
}

extension ButtonConfig {
    /// Subtree height: plain button = 1, group = 1 + deepest contents.
    var height: Int {
        guard kind == .group else { return 1 }
        // Even an empty group needs room for contents one level down.
        return 1 + ((children ?? []).map(\.height).max() ?? 1)
    }

    /// Runs `body` on the button and its whole subtree.
    mutating func forEachDeep(_ body: (inout ButtonConfig) -> Void) {
        body(&self)
        if var kids = children {
            for i in kids.indices { kids[i].forEachDeep(body) }
            children = kids
        }
    }
}

struct AppConfig: Codable, Equatable {
    /// Maximum number of hierarchy levels (main + nested groups).
    static let maxDepth = 3
    var buttons: [ButtonConfig]
    /// Seconds of hovering before a group unfolds (nil = default).
    var hoverDelay: Double?
    /// Panel background: "none" (icons only, default) or "glass".
    var background: String?
    /// Transparency of the glass in per cent: 0 = solid glass, 100 = fully transparent (nil = default).
    var glassTransparency: Int?

    static let defaultHoverDelay = 1.0
    static let hoverDelayChoices: [Double] = [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 5]

    var effectiveHoverDelay: Double { Self.clampHoverDelay(hoverDelay ?? Self.defaultHoverDelay) }
    static let hoverDelayRange: ClosedRange<Double> = 0.1...10
    static func clampHoverDelay(_ v: Double) -> Double { min(hoverDelayRange.upperBound, max(hoverDelayRange.lowerBound, v)) }
    var glassBackground: Bool { background == "glass" }
    static let defaultGlassTransparency = 25
    /// Glass transparency clamped to 0…100.
    var effectiveGlassTransparency: Int { min(100, max(0, glassTransparency ?? Self.defaultGlassTransparency)) }

    static var `default`: AppConfig { AppConfig(buttons: [
        ButtonConfig(name: t("defaults.screenshot"), kind: .shortcut, shortcut: "⌘⇧4"),
        ButtonConfig(name: "WhatsApp", kind: .app, bundleID: "net.whatsapp.WhatsApp"),
        ButtonConfig(name: "Claude", kind: .app, bundleID: "com.anthropic.claudefordesktop"),
        ButtonConfig(name: t("defaults.passwords"), kind: .app, bundleID: "com.apple.Passwords"),
        ButtonConfig(name: "GitHub Desktop", kind: .app, bundleID: "com.github.GitHubClient"),
    ]) }
}

/// Loading and saving ~/Library/Application Support/ThumbDeck/config.json.
enum ConfigStore {
    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ThumbDeck", isDirectory: true)
        return dir.appendingPathComponent("config.json")
    }

    /// Configuration from when the app was called MouseApp.
    private static var legacyFileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MouseApp/config.json")
    }

    /// Loads the configuration; if the file is missing, migrates the old (MouseApp) one or creates the default.
    static func load() -> AppConfig {
        if !FileManager.default.fileExists(atPath: fileURL.path),
           FileManager.default.fileExists(atPath: legacyFileURL.path) {
            try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.copyItem(at: legacyFileURL, to: fileURL)
        }
        guard let data = try? Data(contentsOf: fileURL) else {
            save(.default)
            return .default
        }
        do {
            return try JSONDecoder().decode(AppConfig.self, from: data)
        } catch {
            NSLog("ThumbDeck: invalid config \(fileURL.path): \(error)")
            return .default
        }
    }

    static func save(_ config: AppConfig) {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
            try encoder.encode(config).write(to: fileURL, options: .atomic)
        } catch {
            NSLog("ThumbDeck: saving config failed: \(error)")
        }
    }
}
