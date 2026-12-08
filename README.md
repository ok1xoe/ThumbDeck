# ThumbDeck

**A tiny macOS launcher that pops up a deck of buttons right at your mouse pointer.**
Press a hotkey – or the thumb button of your mouse – and a ring of icons appears around the cursor. Each button launches an app, sends a keyboard shortcut or opens a link. Buttons can be organised into groups that unfold into a further ring when you hover over them.

[Česky](README.cs.md) · [Website](https://ok1xoe.dev/thumbdeck/) · [**Download**](https://github.com/ok1xoe/ThumbDeck/releases/latest)

Free and open source under the [GPL-3.0](LICENSE).

![ThumbDeck: app icons in a ring around the mouse pointer](docs/screenshots/01-panel.png)

---

## Features

- **Panel at the cursor** on **⌃⌥⌘M** (Control + Option + Command + M). Menu bar icon (a mouse).
- **Radial layout around the cursor** – the buttons sit on the corners of a regular polygon (4 = square, 5 = pentagon … many = circle); a group unfolds into the next, larger concentric ring. Any number of buttons.
- **No background** by default – only the icons appear (optionally on glass with adjustable transparency). Hovering an icon shows its name.
- **Four kinds of buttons:**
  - **App** – launches an application (`.app`).
  - **Shortcut** – sends a keyboard shortcut to the active app (e.g. `⌘⇧4`); record it by pressing it, or type it.
  - **Link** – opens a URL: `https://…` or an app URL scheme (`wispr-flow://start-hands-free`).
  - **Group** – a folder of more buttons; groups can be nested to any depth. In the panel it **unfolds into the next ring when you hover over it**.
- **Second press** – a shortcut or link can have a second action; the button then works as a *start / stop* toggle (a red dot = running).
- **Custom icons** – an SF Symbol, an emoji, an image or the icon of any app.
- **Settings** window with the whole tree of buttons, **drag & drop** and nested groups indented.
- **Localised interface** – English (default) and Czech built in; more languages are added with a single JSON file, no rebuild needed (see [Translations](#translations)).
- Configuration in a readable JSON file.

## Requirements

- macOS 13 Ventura or newer, Apple silicon or Intel
- To build from source: Xcode Command Line Tools (Swift 5.9+)

## Installation

### Download (recommended)

1. Download **ThumbDeck.dmg** from the [latest release](https://github.com/ok1xoe/ThumbDeck/releases/latest).
2. Open the DMG and drag **ThumbDeck** onto **Applications**.
3. Start ThumbDeck from Applications. Because the app is not notarized by Apple, macOS says it *cannot be verified*:
   click **Done**, open **System Settings › Privacy & Security**, scroll down and click **Open Anyway** next to the ThumbDeck message, then confirm.
   You only have to do this once. (Alternatively, in Terminal: `xattr -dr com.apple.quarantine /Applications/ThumbDeck.app`.)
4. A mouse icon appears in the menu bar. Press **⌃⌥⌘M** – the panel appears at the pointer. Use **Launch at login** in the menu to start it automatically.

### Build from source

```sh
git clone https://github.com/ok1xoe/ThumbDeck.git
cd ThumbDeck
./build.sh
```

`build.sh`:

1. builds a universal app for Apple silicon and Intel (`swift build -c release --arch arm64 --arch x86_64`),
2. assembles `build/ThumbDeck.app` (including the language files) and signs it – with your **Apple Development** certificate if there is one in your keychain, otherwise ad-hoc,
3. quits a running ThumbDeck and installs it to `/Applications`,
4. creates an installer disk image `build/ThumbDeck.dmg`.

Then start **ThumbDeck** from Applications. A mouse icon appears in the menu bar; its menu item **Launch at login** makes it start automatically.

> **Tip:** with an Apple Development certificate the app has a stable signature, so permissions you grant (Accessibility) survive rebuilds. With an ad-hoc signature macOS treats every build as a new app and the permission has to be granted again.

## Usage

### The panel

| Action | How |
|---|---|
| Open / close the panel | **⌃⌥⌘M**, or menu bar → *Open panel* |
| See what a button does | hover over it – its name appears under it |
| Run a button | click it, or press **1–9**, **0** = 10th button, clockwise from the top (in the most recently unfolded ring) |
| Unfold a group | **hover over it** (1 s by default, adjustable in Settings), or click it – its buttons unfold on the next ring, behind the group |
| Fold a group | hover over another button on the same level, click the group again, **Esc** or **Backspace** |
| Close | **Esc** (when nothing is unfolded) or click outside the panel |
| Force the second action (stop) | **⌥ + click** a button with a second press |

### Button settings

Menu bar → **Button settings…** (⌘,).

- **Add button / Add group** – appends to the top level. A group has **“+ To group”**, which adds a button straight into it.
- **Kind** is chosen from a pop-up menu: App, Shortcut, Link, Group.
- **Icon** – click the icon in the row: a symbol from the grid, an emoji (emoji picker ⌃⌘Space), *Image or app…*, or *Default icon*.
- **Order and groups – drag & drop** using the **≡** handle at the start of a row:
  - onto the top / bottom edge of a row → place it **before / after** (blue line),
  - onto the middle of a **group** → put it **into the group** (blue frame); an app, shortcut or link cannot contain other buttons,
  - onto the empty space **below the list** → move it to the **top level**.
- **↑ ↓** move by one place, the arrow next to a group **folds / unfolds** it, the bin removes a button (or a group including its contents).
- Changes take effect after **Save** (⌘S). *Revert changes* discards them. Closing the window with unsaved changes asks what to do.

- **Panel** (bar above the buttons at the bottom): *Unfold groups after* – how long the pointer has to rest on a group (type any value 0.1–10 s or pick a preset from ▾; default 1 s); *Background* – *None – icons only* or *Glass*; with glass also a *Transparency* slider (left = solid, right = fully transparent).

Neither the number of buttons nor the depth of nested groups is limited.

### Keyboard shortcuts

A shortcut can be **recorded** (*Record* → press the shortcut, Esc = cancel) or **typed**. For example:

```
⌘⇧4      cmd+shift+4      ctrl+alt+F5      opt+←      ⌃fn      ⌃⇧§      #10
```

- Modifiers: `⌘ cmd`, `⌥ opt alt`, `⌃ ctrl`, `⇧ shift`, `fn 🌐`.
- Keys are named after the **US layout** (physical position): letters, digits, `F1–F20`, `Space`, `Return`, `Tab`, `Esc`, `Delete`, arrows, `Home/End/PageUp/PageDown`, punctuation, `§`. A key without a name is written by its code, e.g. `#10`.
- A shortcut may consist of **modifiers only** (e.g. `⌃fn`).

The shortcut is sent like real typing (modifiers down → key → modifiers up), so even apps that track individual keys recognise it.

**Limitation:** system shortcuts (e.g. ⌘⇧4) are caught by macOS before they can be recorded – type those instead.

### Second press (start / stop)

Shortcuts and links have an optional **Second press** field. When it is filled in, the button alternates both actions: first press = start, second = stop. While “running”, the button shows a red dot in the panel. The state is kept until ThumbDeck quits; should it get out of sync, **⌥ + click** always sends the second action.

**The focus returns to where you started.** On the first press ThumbDeck remembers the app, window, text field and caret position; on the second press it puts the focus back there first and only then sends the stop action. So dictated text lands where the dictation was started, even if you clicked elsewhere in the meantime. (Uses the Accessibility permission; without it only the app is brought back.)

### Example: dictation in Wispr Flow

[Wispr Flow](https://wisprflow.ai) does not reliably react to synthetic shortcuts, but it has a URL scheme:

| Field | Value |
|---|---|
| Kind | Link |
| Link | `wispr-flow://start-hands-free` |
| Second press | `wispr-flow://stop-hands-free` |

The first press starts dictation, the second one stops it properly.

### A mouse button (Logitech)

ThumbDeck reacts to **⌃⌥⌘M**, so all you need is to assign that shortcut to a mouse button. E.g. with a Logitech M720 Triathlon and other mice supported by **Logi Options+**:

1. Logi Options+ → select the mouse → the **thumb (gesture) button**.
2. Action **Keyboard shortcut** (Keystroke).
3. Press **⌃⌥⌘M**.

Any tool that can assign a keyboard shortcut to a mouse button works the same way.

## Permissions

| Permission | When | Why |
|---|---|---|
| **Accessibility** (Privacy & Security → Accessibility) | the first time a *Shortcut* button or a start / stop button is used | sending keyboard shortcuts to other apps; returning the focus on the second press |

The ⌃⌥⌘M hotkey, launching apps and opening links need no permission.

If macOS asks for the permission although ThumbDeck is ticked in the list, the app was rebuilt with a different signature: remove ThumbDeck from the list (−) and allow it again next time.

## Translations

The interface language is chosen in the menu bar → **Language**. The default is the system language if ThumbDeck has it, otherwise English.

Texts live in JSON files:

```json
{ "jazyk": { "kod": "de", "nazev": "Deutsch", "autor": "Your Name" },
  "texty": { "menu.settings": "Tasten-Einstellungen…",
             "kind.app":      { "en": "App", "text": "App" } } }
```

- Built-in languages are in [`Languages/`](Languages) (`en.json`, `cs.json`) and are copied into the app by `build.sh`.
- Your own languages go to `~/Library/Application Support/ThumbDeck/Languages/` – via **Language → Import language file…**, or just copy the file there. A file with the code of a built-in language overrides its texts (handy for fixes).
- **Language → Template for a new language…** saves every key with the English original and an empty `text` to fill in; **Export translation of “…”** saves the current language the same way.
- A missing or empty text is shown in English. A text whose format placeholders (`%@`, `%d`) differ from English is ignored (and reported on import), so a typo cannot crash the app.
- For testing, the environment variable `THUMBDECK_LANG=cs` overrides the choice.

Details for translators: [docs/translations.md](docs/translations.md). Pull requests with new languages are welcome.

## Configuration

File: `~/Library/Application Support/ThumbDeck/config.json` (in Settings, the *Config file* button). A default one is created on first launch. Manual edits take effect the next time the panel opens.

```json
{
  "buttons" : [
    { "name" : "Screenshot area", "kind" : "shortcut", "shortcut" : "⇧⌘4" },
    { "name" : "Dictation", "kind" : "url",
      "url" : "wispr-flow://start-hands-free", "secondURL" : "wispr-flow://stop-hands-free" },
    { "name" : "AI", "kind" : "group", "icon" : "sf:sparkles",
      "children" : [
        { "name" : "Claude", "kind" : "app", "appPath" : "/Applications/Claude.app" }
      ] }
  ]
}
```

| Key | Meaning |
|---|---|
| `name` | name (tooltip) |
| `kind` | `app`, `shortcut`, `url`, `group` |
| `appPath` / `bundleID` | app – path to the `.app` (preferred) or its bundle ID |
| `shortcut`, `secondShortcut` | shortcut and optional shortcut for the second press |
| `url`, `secondURL` | link and optional link for the second press |
| `children` | contents of a group |
| `icon` | custom icon: `sf:symbol-name`, `emoji:🤖`, `file:/path/to/image-or.app` |
| `hoverDelay` *(top level)* | seconds before a hovered group unfolds (default `1`) |
| `background` *(top level)* | `none` (icons only, default) or `glass` |
| `glassTransparency` *(top level)* | glass transparency 0–100 % (default `25`) |

## Project structure

| File | Contents |
|---|---|
| `Sources/ThumbDeck/main.swift` | app start, menu bar icon and menus, global hotkey |
| `Sources/ThumbDeck/HotKey.swift` | global keyboard shortcut (Carbon) |
| `Sources/ThumbDeck/LauncherPanel.swift` | the radial panel: rings of buttons, unfolding groups, name labels |
| `Sources/ThumbDeck/Config.swift` | configuration model, loading and saving JSON |
| `Sources/ThumbDeck/Launchers.swift` | performing button actions, icons |
| `Sources/ThumbDeck/KeyShortcut.swift` | parsing, displaying and sending keyboard shortcuts |
| `Sources/ThumbDeck/SettingsWindow.swift` | the Settings window (SwiftUI): tree, drag & drop, icon picker |
| `Sources/ThumbDeck/Languages.swift` | interface languages: loading, import, templates |
| `Languages/*.json` | built-in translations |
| `build.sh` | build, sign, install and DMG |
| `Resources/AppIcon-1024.png`, `scripts/make-icon.swift` | app icon and the script that draws it |
| `appstore/` | Mac App Store materials: texts (`manifest.json`), screenshots, XcodeGen project (`project.yml`), entitlements, privacy manifest |
| `docs/screenshots/` | screenshots |

The global hotkey is set in `main.swift` (`HotKey(keyCode:modifiers:)`).

## License

ThumbDeck is free software: you can redistribute it and/or modify it under the terms of the
[GNU General Public License v3.0](LICENSE) (GPL-3.0). © 2026 Tomáš Kaplan, OK1XOE.
