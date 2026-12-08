# Translating ThumbDeck

ThumbDeck shows every text of its interface through a key, e.g. `t("menu.settings")`. The texts for each language are in a JSON file named after the language code:

```json
{
  "jazyk": { "kod": "de", "nazev": "Deutsch", "autor": "Your Name" },
  "texty": {
    "menu.settings": "Tasten-Einstellungen…",
    "kind.app": { "en": "App", "text": "App" }
  }
}
```

- `jazyk.kod` – language code (`de`, `pl`, `pt-br` …), `jazyk.nazev` – the language's own name as shown in the menu, `jazyk.autor` – optional, shown as a tooltip.
- `texty` – a value is either the translated text, or an object `{ "en": original, "text": translation }` (that is what templates look like; only `text` is used).

## Making a new translation

1. Menu bar → **Language → Template for a new language…** and save the file, e.g. `de.json`.
2. Fill in `kod`, `nazev`, `autor` and every `"text": ""` (the `en` value is the English original for reference).
3. Menu bar → **Language → Import language file…**. ThumbDeck checks the file, copies it to `~/Library/Application Support/ThumbDeck/Languages/` and reports how many texts are translated.
4. Pick the language in **Language**.

To fix an existing language, use **Export translation of “…”**, edit, and import it again – a user file overrides the built-in texts of the same language.

## Rules

- **Keep the placeholders.** `%@` is a text, `%d` a number. The translation must contain the same placeholders in the same order; to reorder them use numbered ones (`%2$@ … %1$d`). A text whose placeholders do not match English is ignored and English is shown instead (the import reports such keys), so a mistake cannot crash the app.
- **Plurals:** `settings.groupOne` is used for 1, `settings.groupFew` for 2–4 and `settings.groupMany` for 5 and more (this is what Czech needs; in English the last two are the same).
- Keep `…` at the end of menu items that open a dialog, and keep the key symbols (⌘ ⌥ ⌃ ⇧).
- An empty or missing text is shown in English.

## Adding a built-in language (pull request)

Put the finished file into [`Languages/`](../Languages) as `<code>.json`. `build.sh` copies the folder into the app, and the language appears in the menu automatically – no code changes are needed.

## For developers: adding a new text

1. Use `t("area.key")` (or `t("area.key", value)` with `%@` / `%d`) in the code – never a literal string in the UI.
2. Add the key to `Languages/en.json` and `Languages/cs.json`.

To try another language without switching the menu: `THUMBDECK_LANG=cs .build/release/ThumbDeck`.
