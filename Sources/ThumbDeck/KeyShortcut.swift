import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Keyboard shortcut = physical key (virtual key code) + modifiers.
/// The text form uses key names from the US layout, e.g. "⌃⌥⇧⌘K", "⌘⇧4", "⌥F5".
struct KeyShortcut: Equatable {
    /// nil = modifier-only shortcut (e.g. ⌃fn).
    var keyCode: UInt16?
    var modifiers: NSEvent.ModifierFlags

    static let relevantModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command, .function]

    init(keyCode: UInt16?, modifiers: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(Self.relevantModifiers)
    }

    init?(event: NSEvent) {
        guard event.type == .keyDown else { return nil }
        // The system adds Fn by itself for arrows, F‑keys etc. – ignore it when recording.
        self.init(keyCode: event.keyCode, modifiers: event.modifierFlags.subtracting(.function))
    }

    // MARK: Text

    var displayString: String {
        var s = ""
        if modifiers.contains(.control) { s += "⌃" }
        if modifiers.contains(.option) { s += "⌥" }
        if modifiers.contains(.shift) { s += "⇧" }
        if modifiers.contains(.command) { s += "⌘" }
        if modifiers.contains(.function) { s += "fn" }
        guard let keyCode else { return s }
        return s + (modifiers.contains(.function) ? "+" : "") + Self.keyName(keyCode)
    }

    static func keyName(_ code: UInt16) -> String {
        keyTable.first { $0.code == code }?.names.first ?? "#\(code)"
    }

    /// Parses text such as "⌘⇧4", "cmd+shift+4", "Ctrl + Alt + Delete", "F5".
    init?(string: String) {
        let text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var mods: NSEvent.ModifierFlags = []
        var key: UInt16?

        // A lone "+" or a shortcut ending in "+" (e.g. "⌘+") is unsupported – on US layout "+" is "=" with shift.
        let tokens = text.split(whereSeparator: { $0 == "+" || $0 == " " }).map(String.init)
        for token in tokens {
            var t = Substring(token)
            while let c = t.first, let m = Self.symbolModifiers[c] {
                mods.insert(m)
                t = t.dropFirst()
            }
            guard !t.isEmpty else { continue }
            let word = String(t)
            if let m = Self.wordModifiers[word.lowercased()] {
                mods.insert(m)
                continue
            }
            guard key == nil, let code = Self.keyCode(for: word) else { return nil }
            key = code
        }
        guard key != nil || !mods.isEmpty else { return nil }
        self.init(keyCode: key, modifiers: mods)
    }

    private static let symbolModifiers: [Character: NSEvent.ModifierFlags] = [
        "⌘": .command, "⌥": .option, "⌃": .control, "⇧": .shift, "^": .control, "🌐": .function,
    ]
    private static let wordModifiers: [String: NSEvent.ModifierFlags] = [
        "cmd": .command, "command": .command, "⌘": .command,
        "opt": .option, "option": .option, "alt": .option,
        "ctrl": .control, "control": .control, "ctl": .control,
        "shift": .shift,
        "fn": .function, "globe": .function, "🌐": .function,
    ]

    private static func keyCode(for word: String) -> UInt16? {
        // "#10" = raw key code (for keys without a name).
        if word.hasPrefix("#"), let code = UInt16(word.dropFirst()), code < 128 { return code }
        let lower = word.lowercased()
        if let entry = keyTable.first(where: { $0.names.contains { $0.lowercased() == lower } }) {
            return entry.code
        }
        // A character from the current keyboard layout (e.g. a Czech letter on a Czech keyboard).
        if word.count == 1 { return layoutKeyCode(for: lower) }
        return nil
    }

    /// Finds the key that types the given character in the current layout (without modifiers).
    private static func layoutKeyCode(for char: String) -> UInt16? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        return data.withUnsafeBytes { raw -> UInt16? in
            guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            for code in UInt16(0)..<128 {
                var dead: UInt32 = 0
                var chars = [UniChar](repeating: 0, count: 4)
                var len = 0
                let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
                if status == noErr, len > 0, String(utf16CodeUnits: chars, count: len).lowercased() == char {
                    return code
                }
            }
            return nil
        }
    }

    // MARK: Sending

    /// Modifiers in press order: (NSEvent flag, CGEvent flag, left key code).
    private static let modifierKeys: [(NSEvent.ModifierFlags, CGEventFlags, CGKeyCode)] = [
        // Besides the generic flag, also the "left key" bit (NX_DEVICEL*KEYMASK), as a real keyboard sends.
        (.control, [.maskControl, CGEventFlags(rawValue: 0x01)], CGKeyCode(kVK_Control)),
        (.option, [.maskAlternate, CGEventFlags(rawValue: 0x20)], CGKeyCode(kVK_Option)),
        (.shift, [.maskShift, CGEventFlags(rawValue: 0x02)], CGKeyCode(kVK_Shift)),
        (.command, [.maskCommand, CGEventFlags(rawValue: 0x08)], CGKeyCode(kVK_Command)),
        (.function, .maskSecondaryFn, CGKeyCode(kVK_Function)),
    ]

    private static let postQueue = DispatchQueue(label: "ThumbDeck.keyPost")

    /// Sends the shortcut to the currently active app as if a person typed it:
    /// press modifiers (flagsChanged events) → key down/up → release modifiers.
    /// Apps like Wispr Flow track the state of individual keys, so a modifier flag
    /// on the key event alone is not enough for them. Requires the Accessibility permission.
    func post() {
        guard Self.ensureAccessibility(prompt: true) else {
            NSSound.beep()
            NSLog("ThumbDeck: Accessibility permission missing, cannot send the shortcut")
            return
        }
        let mods = Self.modifierKeys.filter { modifiers.contains($0.0) }
        let keyCode = self.keyCode
        Self.postQueue.async {
            let source = CGEventSource(stateID: .hidSystemState)
            let step: useconds_t = 12_000
            var flags: CGEventFlags = []

            func postModifier(_ code: CGKeyCode) {
                let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true)
                e?.type = .flagsChanged
                e?.flags = flags
                e?.post(tap: .cghidEventTap)
                usleep(step)
            }

            for (_, flag, code) in mods {
                flags.insert(flag)
                postModifier(code)
            }
            if let keyCode {
                for down in [true, false] {
                    let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: down)
                    e?.flags = flags
                    e?.post(tap: .cghidEventTap)
                    usleep(down ? 40_000 : step)
                }
            } else {
                usleep(60_000) // modifier-only shortcut – hold them for a moment
            }
            for (_, flag, code) in mods.reversed() {
                flags.remove(flag)
                postModifier(code)
            }
        }
    }

    @discardableResult
    static func ensureAccessibility(prompt: Bool) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    // MARK: Key table (US ANSI names; the first name is the displayed one)

    private static let keyTable: [(code: UInt16, names: [String])] = {
        var t: [(UInt16, [String])] = [
            (UInt16(kVK_ANSI_A), ["A"]), (UInt16(kVK_ANSI_B), ["B"]), (UInt16(kVK_ANSI_C), ["C"]),
            (UInt16(kVK_ANSI_D), ["D"]), (UInt16(kVK_ANSI_E), ["E"]), (UInt16(kVK_ANSI_F), ["F"]),
            (UInt16(kVK_ANSI_G), ["G"]), (UInt16(kVK_ANSI_H), ["H"]), (UInt16(kVK_ANSI_I), ["I"]),
            (UInt16(kVK_ANSI_J), ["J"]), (UInt16(kVK_ANSI_K), ["K"]), (UInt16(kVK_ANSI_L), ["L"]),
            (UInt16(kVK_ANSI_M), ["M"]), (UInt16(kVK_ANSI_N), ["N"]), (UInt16(kVK_ANSI_O), ["O"]),
            (UInt16(kVK_ANSI_P), ["P"]), (UInt16(kVK_ANSI_Q), ["Q"]), (UInt16(kVK_ANSI_R), ["R"]),
            (UInt16(kVK_ANSI_S), ["S"]), (UInt16(kVK_ANSI_T), ["T"]), (UInt16(kVK_ANSI_U), ["U"]),
            (UInt16(kVK_ANSI_V), ["V"]), (UInt16(kVK_ANSI_W), ["W"]), (UInt16(kVK_ANSI_X), ["X"]),
            (UInt16(kVK_ANSI_Y), ["Y"]), (UInt16(kVK_ANSI_Z), ["Z"]),
            (UInt16(kVK_ANSI_0), ["0"]), (UInt16(kVK_ANSI_1), ["1"]), (UInt16(kVK_ANSI_2), ["2"]),
            (UInt16(kVK_ANSI_3), ["3"]), (UInt16(kVK_ANSI_4), ["4"]), (UInt16(kVK_ANSI_5), ["5"]),
            (UInt16(kVK_ANSI_6), ["6"]), (UInt16(kVK_ANSI_7), ["7"]), (UInt16(kVK_ANSI_8), ["8"]),
            (UInt16(kVK_ANSI_9), ["9"]),
            (UInt16(kVK_ANSI_Minus), ["-", "minus"]), (UInt16(kVK_ANSI_Equal), ["=", "equal"]),
            (UInt16(kVK_ANSI_LeftBracket), ["["]), (UInt16(kVK_ANSI_RightBracket), ["]"]),
            (UInt16(kVK_ANSI_Semicolon), [";"]), (UInt16(kVK_ANSI_Quote), ["'"]),
            (UInt16(kVK_ANSI_Comma), [",", "comma"]), (UInt16(kVK_ANSI_Period), [".", "period"]),
            (UInt16(kVK_ANSI_Slash), ["/", "slash"]), (UInt16(kVK_ANSI_Backslash), ["\\", "backslash"]),
            (UInt16(kVK_ANSI_Grave), ["`", "grave"]),
            (UInt16(kVK_ISO_Section), ["§", "section"]),
            (UInt16(kVK_Return), ["↩", "Return", "Enter"]), (UInt16(kVK_Tab), ["⇥", "Tab"]),
            (UInt16(kVK_Space), ["Space", "Mezerník", "Mezera", "␣"]),
            (UInt16(kVK_Delete), ["⌫", "Backspace", "Delete"]),
            (UInt16(kVK_ForwardDelete), ["⌦", "ForwardDelete", "Del"]),
            (UInt16(kVK_Escape), ["⎋", "Esc", "Escape"]),
            (UInt16(kVK_LeftArrow), ["←", "Left"]), (UInt16(kVK_RightArrow), ["→", "Right"]),
            (UInt16(kVK_UpArrow), ["↑", "Up"]), (UInt16(kVK_DownArrow), ["↓", "Down"]),
            (UInt16(kVK_Home), ["↖", "Home"]), (UInt16(kVK_End), ["↘", "End"]),
            (UInt16(kVK_PageUp), ["⇞", "PageUp", "PgUp"]), (UInt16(kVK_PageDown), ["⇟", "PageDown", "PgDn"]),
        ]
        let fKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                     kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        for (i, code) in fKeys.enumerated() { t.append((UInt16(code), ["F\(i + 1)"])) }
        return t
    }()
}
