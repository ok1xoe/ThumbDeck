import AppKit
import ApplicationServices

/// Where the keyboard focus was when a toggle button was started: the app, its window, the focused element
/// and the text selection (caret) in it.
///
/// Used for start / stop buttons such as dictation: the second press first puts the focus back here and only
/// then sends the stop action, so the result lands where the action was started – even if the user clicked
/// somewhere else in the meantime. Without the Accessibility permission only the app is re-activated.
struct FocusSnapshot {
    let app: NSRunningApplication
    let window: AXUIElement?
    let element: AXUIElement?
    let selection: CFTypeRef?

    /// The current focus. ThumbDeck's panel never activates ThumbDeck, so the frontmost app is the user's one.
    static func capture() -> FocusSnapshot? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        guard AXIsProcessTrusted() else { return FocusSnapshot(app: app, window: nil, element: nil, selection: nil) }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        let window: AXUIElement? = copy(axApp, kAXFocusedWindowAttribute)
        let element: AXUIElement? = copy(axApp, kAXFocusedUIElementAttribute)
        var selection: CFTypeRef?
        if let element {
            AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &selection)
        }
        return FocusSnapshot(app: app, window: window, element: element, selection: selection)
    }

    /// Puts the focus back: activates the app, raises the window, focuses the element and restores the caret.
    func restore() {
        guard !app.isTerminated else { return }
        app.activate(options: [.activateIgnoringOtherApps])
        guard AXIsProcessTrusted() else { return }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(axApp, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        if let window {
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
        if let element {
            AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            if let selection {
                AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, selection)
            }
        }
    }

    private static func copy(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}
