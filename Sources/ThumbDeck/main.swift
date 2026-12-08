import AppKit
import Carbon.HIToolbox
import Combine
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: LauncherPanel!
    private var hotKey: HotKey?
    private lazy var settings = SettingsWindowController()
    private var languageObserver: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = Lang.shared // choose the interface language before building any UI
        _ = ConfigStore.load() // creates the default config.json when missing
        panel = LauncherPanel()

        // ⌃⌥⌘M – map a mouse button to this shortcut (e.g. the gesture button in Logi Options+).
        hotKey = HotKey(keyCode: UInt32(kVK_ANSI_M),
                        modifiers: UInt32(controlKey | optionKey | cmdKey)) { [weak self] in
            self?.panel.toggleAtMouse()
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "computermouse", accessibilityDescription: "ThumbDeck")

        buildMenus()
        // After switching the language rebuild the menus (SwiftUI views redraw themselves).
        languageObserver = Lang.shared.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.buildMenus() }
        }
    }

    private func buildMenus() {
        installMainMenu()

        let menu = NSMenu()
        menu.addItem(withTitle: t("menu.openPanel"), action: #selector(openPanel), keyEquivalent: "").target = self
        menu.addItem(withTitle: t("menu.settings"), action: #selector(openSettings), keyEquivalent: ",").target = self
        let login = menu.addItem(withTitle: t("menu.launchAtLogin"), action: #selector(toggleLogin(_:)), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off

        let languageItem = menu.addItem(withTitle: t("menu.language"), action: nil, keyEquivalent: "")
        languageItem.submenu = languageMenu()

        menu.addItem(.separator())
        menu.addItem(withTitle: t("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    private func languageMenu() -> NSMenu {
        let lang = Lang.shared
        let menu = NSMenu()
        for info in lang.menu {
            let item = menu.addItem(withTitle: info.name, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = info.code
            item.state = info.code == lang.code ? .on : .off
            if let author = info.author, !author.isEmpty { item.toolTip = author }
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: t("menu.importLanguage"), action: #selector(importLanguage), keyEquivalent: "").target = self
        let current = lang.menu.first { $0.code == lang.code }?.name ?? lang.code
        menu.addItem(withTitle: t("menu.exportTemplate", current), action: #selector(exportTemplate), keyEquivalent: "").target = self
        menu.addItem(withTitle: t("menu.newLanguageTemplate"), action: #selector(exportNewTemplate), keyEquivalent: "").target = self
        menu.addItem(withTitle: t("menu.openLanguagesFolder"), action: #selector(openLanguagesFolder), keyEquivalent: "").target = self
        return menu
    }

    @objc private func openPanel() { panel.showAtMouse() }
    @objc private func openSettings() { settings.show() }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String else { return }
        Lang.shared.switchTo(code)
    }

    @objc private func importLanguage() { Lang.shared.importLanguage() }
    @objc private func exportTemplate() { Lang.shared.exportTemplate(code: Lang.shared.code) }
    @objc private func exportNewTemplate() { Lang.shared.exportTemplate(code: nil) }
    @objc private func openLanguagesFolder() { Lang.shared.openFolder() }

    /// Main menu (invisible for an accessory app) so that ⌘C/⌘V/⌘X/⌘A/⌘Z and ⌘W work in the Settings window.
    private func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: t("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: t("menu.edit"))
        edit.addItem(withTitle: t("menu.undo"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: t("menu.redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: t("menu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: t("menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: t("menu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: t("menu.selectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: t("menu.window"))
        window.addItem(withTitle: t("menu.close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = window
        main.addItem(windowItem)
        NSApp.mainMenu = main
    }

    @objc private func toggleLogin(_ sender: NSMenuItem) {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("ThumbDeck: login item failed: \(error)")
        }
        sender.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
