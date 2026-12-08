import AppKit
import Combine
import UniformTypeIdentifiers

// Interface language – the same mechanism as in MacAntenaAnalyzer.
//
// Texts are not in the code but in JSON files:
//   • built-in ones in the app bundle (Contents/Resources/Languages/*.json, in the repo `Languages/`),
//   • user ones in ~/Library/Application Support/ThumbDeck/Languages/ (import, or just copy a file there).
// A new language is therefore added with a file, without rebuilding the app. The default is English.
//
//     { "jazyk": { "kod": "pl", "nazev": "Polski", "autor": "…" },
//       "texty": { "menu.settings": "Ustawienia przycisków…",
//                  "kind.app": { "en": "App", "text": "Aplikacja" } } }
//
// A value is either a text or an object with the English original and the translation (that is what the
// template for translators looks like). An empty text is skipped and English is shown instead.

/// One language file.
struct LanguageFile: Equatable {
    var code: String
    var name: String
    var author: String?
    var texts: [String: String]

    enum Failure: Error, LocalizedError, Equatable {
        case notJSON(String)
        case missingCode
        case badCode(String)
        case missingName

        var errorDescription: String? {
            switch self {
            case .notJSON(let d): return t("languages.errorNotJson", d)
            case .missingCode: return t("languages.errorMissingCode")
            case .badCode(let c): return t("languages.errorBadCode", c)
            case .missingName: return t("languages.errorMissingName")
            }
        }
    }

    static func read(_ data: Data) throws -> LanguageFile {
        let root: [String: Any]
        do {
            guard let r = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.notJSON("{…}") }
            root = r
        } catch let f as Failure {
            throw f
        } catch {
            throw Failure.notJSON(error.localizedDescription)
        }
        let header = root["jazyk"] as? [String: Any] ?? [:]
        let code = (header["kod"] as? String ?? "").lowercased()
        let name = header["nazev"] as? String ?? ""
        guard !code.isEmpty else { throw Failure.missingCode }
        guard code.range(of: #"^[a-z]{2,3}(-[a-z0-9]{2,4})?$"#, options: .regularExpression) != nil else {
            throw Failure.badCode(code)
        }
        guard !name.isEmpty else { throw Failure.missingName }
        var texts: [String: String] = [:]
        for (k, v) in root["texty"] as? [String: Any] ?? [:] {
            let text = (v as? String) ?? ((v as? [String: Any])?["text"] as? String)
            if let text, !text.isEmpty { texts[k] = text }
        }
        return LanguageFile(code: code, name: name, author: header["autor"] as? String, texts: texts)
    }

    static func read(_ url: URL) throws -> LanguageFile { try read(try Data(contentsOf: url)) }
}

/// A language in the menu.
struct LanguageInfo: Identifiable, Equatable {
    var code: String
    var name: String
    var author: String?
    var builtIn: Bool
    var id: String { code }
}

/// Texts of one language: user file > built-in file > English > the key itself.
/// A text whose format placeholders do not match English is not used (String(format:) would crash on it).
struct Catalog {
    let code: String
    private let texts: [String: String]
    private let english: [String: String]
    let rejected: [String]

    init(code: String) {
        self.code = code
        let enBuiltIn = Languages.builtInFile("en")?.texts ?? [:]
        func user(_ c: String) -> [String: String] {
            guard let u = Languages.userFolder?.appendingPathComponent("\(c).json"),
                  let f = try? LanguageFile.read(u), f.code == c else { return [:] }
            return f.texts
        }
        var rejected: [String] = []
        func matching(_ texts: [String: String], against base: [String: String]) -> [String: String] {
            texts.filter { k, v in
                guard let e = base[k] else { return true }
                if Languages.placeholders(v) == Languages.placeholders(e) { return true }
                rejected.append(k)
                return false
            }
        }
        let en = enBuiltIn.merging(matching(user("en"), against: enBuiltIn)) { $1 }
        english = en
        if code == "en" {
            texts = en
        } else {
            let builtIn = Languages.builtInFile(code)?.texts ?? [:]
            texts = matching(builtIn, against: en).merging(matching(user(code), against: en)) { $1 }
        }
        self.rejected = rejected.sorted()
    }

    func text(_ key: String) -> String { texts[key] ?? english[key] ?? key }
    var keys: Set<String> { Set(texts.keys) }
}

/// Result of checking a file on import.
struct LanguageCheck: Equatable {
    var name: String
    var translated: Int
    var total: Int
    var unknown: [String]
    var badPlaceholders: [String]

    var summary: String {
        var s = t("languages.importSummary", name, translated, total, total - translated)
        if !badPlaceholders.isEmpty {
            s += "\n" + t("languages.importBadFormat", badPlaceholders.count, badPlaceholders.prefix(5).joined(separator: ", "))
        }
        if !unknown.isEmpty {
            s += "\n" + t("languages.importUnknownKeys", unknown.count, unknown.prefix(5).joined(separator: ", "))
        }
        return s
    }
}

enum Languages {
    /// Where imported languages are stored.
    static let userFolder: URL? = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appendingPathComponent("ThumbDeck/Languages", isDirectory: true)

    /// Built-in languages: in the app bundle, or in the repository when run with `swift run`.
    static let builtInFolder: URL? = {
        if let u = Bundle.main.resourceURL?.appendingPathComponent("Languages"),
           FileManager.default.fileExists(atPath: u.path) { return u }
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Languages")
        return FileManager.default.fileExists(atPath: repo.path) ? repo : nil
    }()

    static func builtInFile(_ code: String) -> LanguageFile? {
        guard let u = builtInFolder?.appendingPathComponent("\(code).json") else { return nil }
        return try? LanguageFile.read(u)
    }

    static var currentCode: String = "en" {
        didSet { catalog = Catalog(code: currentCode) }
    }
    private static var catalog = Catalog(code: "en")

    static func reload() { catalog = Catalog(code: currentCode) }
    static func text(_ key: String) -> String { catalog.text(key) }

    /// Available languages (built-in and user), English first, the rest by name.
    static func available() -> [LanguageInfo] {
        var byCode: [String: LanguageInfo] = [:]
        func scan(_ folder: URL?, builtIn: Bool) {
            guard let folder, let content = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            else { return }
            for u in content where u.pathExtension == "json" {
                guard let f = try? LanguageFile.read(u) else { continue }
                if let existing = byCode[f.code], existing.builtIn { continue } // a user fix stays "built-in"
                byCode[f.code] = LanguageInfo(code: f.code, name: f.name, author: f.author, builtIn: builtIn)
            }
        }
        scan(builtInFolder, builtIn: true)
        scan(userFolder, builtIn: false)
        return byCode.values.sorted { ($0.code == "en" ? 0 : 1, $0.name) < ($1.code == "en" ? 0 : 1, $1.name) }
    }

    /// First system language we have; `THUMBDECK_LANG` overrides it (for testing).
    static func fromSystem() -> String {
        let known = Set(available().map(\.code))
        if let env = ProcessInfo.processInfo.environment["THUMBDECK_LANG"]?.lowercased(), known.contains(env) { return env }
        for p in Locale.preferredLanguages {
            let base = String(p.prefix(2)).lowercased()
            if known.contains(base) { return base }
        }
        return "en"
    }

    /// Format placeholders in argument order: "%.2f (%@)" → ["f", "@"]. Numbered ones (%2$@) sorted by number.
    static func placeholders(_ s: String) -> [String] {
        let pattern = #"%(?:(\d+)\$)?[-+ #0']*(?:\d+|\*)?(?:\.(?:\d+|\*))?(?:hh|h|ll|l|q|L|z|t|j)?([@dDiuUxXoOfFeEgGaAcCsSp%])"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = s as NSString
        var order = 0
        var out: [(Int, String)] = []
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            let kind = ns.substring(with: m.range(at: 2))
            if kind == "%" { continue }
            order += 1
            let pos = m.range(at: 1).location == NSNotFound ? order : Int(ns.substring(with: m.range(at: 1))) ?? order
            out.append((pos, typeClass(kind)))
        }
        return out.sorted { $0.0 < $1.0 }.map(\.1)
    }

    private static func typeClass(_ k: String) -> String {
        switch k {
        case "d", "D", "i", "u", "U", "x", "X", "o", "O", "c": return "d"
        case "f", "F", "e", "E", "g", "G", "a", "A": return "f"
        case "s", "S", "p": return "s"
        default: return k
        }
    }

    static func check(_ f: LanguageFile) -> LanguageCheck {
        let en = builtInFile("en")?.texts ?? [:]
        var unknown: [String] = [], bad: [String] = []
        var translated = 0
        for (k, v) in f.texts {
            guard let e = en[k] else { unknown.append(k); continue }
            if placeholders(v) == placeholders(e) { translated += 1 } else { bad.append(k) }
        }
        return LanguageCheck(name: f.name, translated: translated, total: en.count,
                             unknown: unknown.sorted(), badPlaceholders: bad.sorted())
    }

    /// Checks the file and copies it to the user folder under its language code.
    @discardableResult
    static func importFile(_ url: URL) throws -> LanguageCheck {
        let data = try Data(contentsOf: url)
        let f = try LanguageFile.read(data)
        guard let folder = userFolder else { throw LanguageFile.Failure.notJSON("Application Support") }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appendingPathComponent("\(f.code).json"), options: .atomic)
        return check(f)
    }

    /// Template for translators: every key with the English original; for an existing language with its
    /// current translation, for a new one (`code: nil`) with empty texts and an empty header.
    static func template(code: String?) throws -> Data {
        let en = builtInFile("en")?.texts ?? [:]
        var header: [String: String] = ["kod": "", "nazev": "", "autor": ""]
        var translation: [String: String] = [:]
        if let code {
            let c = Catalog(code: code)
            let info = available().first { $0.code == code }
            header = ["kod": code, "nazev": info?.name ?? code, "autor": info?.author ?? ""]
            for key in en.keys where c.keys.contains(key) { translation[key] = c.text(key) }
        }
        var texts: [String: [String: String]] = [:]
        for (key, e) in en { texts[key] = ["en": e, "text": translation[key] ?? ""] }
        return try JSONSerialization.data(withJSONObject: ["jazyk": header, "texty": texts],
                                          options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }
}

/// The selected interface language; remembers the choice and lets the UI redraw after switching.
final class Lang: ObservableObject {
    static let shared = Lang()
    private static let defaultsKey = "interfaceLanguage"

    @Published private(set) var code: String
    @Published private(set) var menu: [LanguageInfo]

    private init() {
        let menu = Languages.available()
        self.menu = menu
        let known = Set(menu.map(\.code))
        let env = ProcessInfo.processInfo.environment["THUMBDECK_LANG"]?.lowercased()
        let saved = UserDefaults.standard.string(forKey: Lang.defaultsKey)
        code = [env, saved].compactMap { $0 }.first { known.contains($0) } ?? Languages.fromSystem()
        Languages.currentCode = code
    }

    func switchTo(_ code: String) {
        guard code != self.code, menu.contains(where: { $0.code == code }) else { return }
        UserDefaults.standard.set(code, forKey: Lang.defaultsKey)
        Languages.currentCode = code
        self.code = code
    }

    func importLanguage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let alert = NSAlert()
        do {
            let result = try Languages.importFile(url)
            Languages.reload()
            menu = Languages.available()
            objectWillChange.send()
            alert.messageText = t("languages.imported")
            alert.informativeText = result.summary
        } catch {
            alert.messageText = t("languages.importFailed")
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
        }
        alert.runModal()
    }

    /// Saves a translator template: for `code` with its texts, for a new language (nil) empty.
    func exportTemplate(code: String?) {
        guard let data = try? Languages.template(code: code) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(code ?? "new-language").json"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? data.write(to: url, options: .atomic)
    }

    func openFolder() {
        guard let u = Languages.userFolder else { return }
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        NSWorkspace.shared.open(u)
    }
}

/// Text by key: `t("menu.settings")`.
func t(_ key: String) -> String { Languages.text(key) }

/// Text with values; the format is part of the translation, so every language can reorder them.
func t(_ key: String, _ values: CVarArg...) -> String {
    String(format: Languages.text(key), arguments: values)
}
