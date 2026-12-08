# ThumbDeck

Malý spouštěč pro macOS: na klávesovou zkratku (nebo tlačítko myši) se **kolem kurzoru objeví kruh ikon**. Klik na ikonu spustí aplikaci, pošle klávesovou zkratku nebo otevře odkaz. Tlačítka jde seskupovat do skupin, které se po najetí myší rozvinou do dalšího kruhu, a každé může mít vlastní ikonu.

[English](README.md) · [Web](https://ok1xoe.dev/thumbdeck/) · [**Stáhnout**](https://github.com/ok1xoe/ThumbDeck/releases/latest)

Zdarma a open source pod licencí [GPL-3.0](LICENSE).

![ThumbDeck: ikony aplikací v kruhu kolem kurzoru](docs/screenshots/01-panel.png)

---

## Funkce

- **Okénko u kurzoru** na zkratku **⌃⌥⌘M** (Control + Option + Command + M). Ikona myši v liště menu.
- **Kruhové rozložení kolem kurzoru** – tlačítka jsou v rozích pravidelného mnohoúhelníku (4 = čtverec, 5 = pětiúhelník … mnoho = kruh); skupina se rozvine do dalšího, většího soustředného prstence. Počet tlačítek není omezený.
- **Bez pozadí** – ve výchozím stavu se objeví jen samotné ikony (volitelně na skle s nastavitelnou průhledností). Po najetí na ikonu se ukáže její název.
- **Čtyři typy tlačítek:**
  - **Aplikace** – spustí vybranou aplikaci (`.app`).
  - **Zkratka** – pošle klávesovou zkratku do aktivní aplikace (např. `⌘⇧4`). Zkratka jde nahrát stiskem nebo napsat.
  - **Odkaz** – otevře URL, např. `https://…` nebo URL schéma aplikace (`wispr-flow://start-hands-free`).
  - **Skupina** – složka s dalšími tlačítky; skupiny jde vnořovat libovolně hluboko. V okénku se po najetí myší rozvine do dalšího prstence.
- **Druhý stisk** – zkratka nebo odkaz může mít druhou akci; tlačítko pak funguje jako vypínač *start / stop* (červená tečka = běží).
- **Vlastní ikony** – symbol, emoji, obrázek nebo ikona libovolné aplikace.
- **Nastavení** s celým stromem tlačítek, **drag & drop** a odsazenými vnořenými skupinami.
- **Rozhraní ve více jazycích** – vestavěná angličtina (výchozí) a čeština, další jazyk se přidá jedním souborem JSON bez nového sestavení (viz [Překlady](#překlady)).
- Konfigurace v čitelném JSON souboru.

## Požadavky

- macOS 13 Ventura nebo novější, Apple silicon i Intel
- Pro sestavení ze zdrojáků: Xcode Command Line Tools (Swift 5.9+)

## Instalace

### Stažení (doporučeno)

1. Stáhni **ThumbDeck.dmg** z [posledního vydání](https://github.com/ok1xoe/ThumbDeck/releases/latest).
2. Otevři DMG a přetáhni **ThumbDeck** do **Aplikací**.
3. Spusť ThumbDeck z Aplikací. Aplikace není notarizovaná Applem, takže macOS hlásí, že ji *nelze ověřit*:
   klikni na **Hotovo**, otevři **Nastavení systému › Soukromí a zabezpečení**, sjeď dolů a u hlášky o ThumbDecku klikni na **Přesto otevřít**, pak potvrď.
   Stačí to udělat jednou. (Případně v Terminálu: `xattr -dr com.apple.quarantine /Applications/ThumbDeck.app`.)
4. V liště menu se objeví ikona myši. Stiskni **⌃⌥⌘M** – u kurzoru se objeví okénko. Volbou **Spouštět po přihlášení** v menu se bude spouštět automaticky.

### Sestavení ze zdrojáků

```sh
git clone https://github.com/ok1xoe/ThumbDeck.git
cd ThumbDeck
./build.sh
```

Skript `build.sh`:

1. sestaví univerzální aplikaci pro Apple silicon i Intel (`swift build -c release --arch arm64 --arch x86_64`),
2. vytvoří `build/ThumbDeck.app` a podepíše ji – certifikátem **Apple Development**, pokud ho máš v klíčence, jinak dočasně (ad-hoc),
3. ukončí běžící ThumbDeck a nainstaluje ji do `/Applications`,
4. vytvoří instalační obraz `build/ThumbDeck.dmg`.

Pak spusť **ThumbDeck** z Aplikací. V liště menu se objeví ikona myši. Volbou **Spouštět po přihlášení** v jejím menu se bude spouštět automaticky.

> **Tip:** s certifikátem Apple Development má aplikace stálý podpis a udělená oprávnění (Zpřístupnění) vydrží i nové sestavení. S dočasným podpisem je macOS bere jako novou aplikaci a oprávnění je potřeba po každém sestavení obnovit.

## Použití

### Okénko

| Akce | Jak |
|---|---|
| Otevřít / zavřít okénko | **⌃⌥⌘M**, nebo menu v liště → *Otevřít okénko* |
| Zjistit, co tlačítko dělá | najeď na něj – pod ním se ukáže název |
| Spustit tlačítko | klik, nebo klávesa **1–9**, **0** = 10. tlačítko, po směru hodin od horního (v naposledy rozvinutém prstenci) |
| Rozvinout skupinu | **najeď na ni myší** (výchozí 1 s, nastavitelné v Nastavení), nebo na ni klikni – obsah se rozvine do dalšího prstence za skupinou |
| Sbalit skupinu | najeď na jiné tlačítko ve stejné úrovni, klikni znovu na skupinu, **Esc** nebo **Backspace** |
| Zavřít | **Esc** (když není nic rozvinuté) nebo klik mimo okénko |
| Vynutit druhou akci (stop) | **⌥ + klik** na tlačítko s druhým stiskem |

### Nastavení tlačítek

Menu v liště → **Nastavení tlačítek…** (⌘,).

- **Přidat tlačítko / Přidat skupinu** – přidá na konec hlavní úrovně. U skupiny přidá **„+ Do skupiny“** tlačítko rovnou dovnitř.
- **Typ** se volí v rozbalovací nabídce: Aplikace, Zkratka, Odkaz, Skupina.
- **Ikona** – klik na ikonu v řádku: symbol z nabídky, emoji (výběr emoji ⌃⌘Mezerník), *Obrázek nebo aplikace…*, nebo *Výchozí ikona*.
- **Pořadí a skupiny – drag & drop** za úchyt **≡** na začátku řádku:
  - na horní / dolní okraj řádku → zařadit **před / za** (modrá čára),
  - doprostřed **skupiny** → vložit **do skupiny** (modrý rámeček); do aplikace, zkratky ani odkazu vkládat nejde,
  - na volné místo **pod seznamem** → přesunout do **hlavní úrovně**.
- Šipky **↑ ↓** posouvají o jedno místo, šipka u skupiny ji **sbalí / rozbalí**, koš tlačítko (nebo skupinu i s obsahem) smaže.
- Změny se projeví po **Uložit** (⌘S). *Vrátit změny* je zahodí. Při zavření okna s neuloženými změnami se aplikace zeptá.

- **Okénko** (lišta nad tlačítky dole): *Rozbalit skupinu po* – jak dlouho musí kurzor stát na skupině (napiš libovolnou hodnotu 0,1–10 s nebo vyber předvolbu z ▾; výchozí 1 s); *Pozadí* – *Žádné – jen ikony* nebo *Sklo*; u skla i posuvník *Průhlednost* (vlevo plné, vpravo úplně průhledné).

Počet tlačítek ani hloubka vnoření skupin omezené nejsou.

### Klávesové zkratky

Zkratku lze **nahrát** (tlačítko *Nahrát* → stiskni zkratku, Esc = zrušit) nebo **napsat**. Rozumí např. těmto zápisům:

```
⌘⇧4      cmd+shift+4      ctrl+alt+F5      opt+←      ⌃fn      ⌃⇧§      #10
```

- Modifikátory: `⌘ cmd`, `⌥ opt alt`, `⌃ ctrl`, `⇧ shift`, `fn 🌐`.
- Klávesy podle **US rozložení** (fyzická poloha): písmena, číslice, `F1–F20`, `Space`, `Return`, `Tab`, `Esc`, `Delete`, šipky, `Home/End/PageUp/PageDown`, interpunkce, `§`. Klávesa bez názvu se zapíše kódem, např. `#10`.
- Zkratka může být i **jen z modifikátorů** (např. `⌃fn`).

Zkratka se odešle jako skutečné psaní (stisk modifikátorů → klávesa → puštění), takže ji poznají i aplikace, které sledují jednotlivé klávesy.

**Omezení:** systémové zkratky (např. ⌘⇧4) zachytí macOS dřív, než je jde nahrát – ty je potřeba napsat.

### Druhý stisk (start / stop)

U zkratky a odkazu je volitelné pole **Druhý stisk**. Když ho vyplníš, tlačítko střídá obě akce: první stisk = start, druhý = stop. Během „běhu“ má tlačítko v okénku červenou tečku. Stav se pamatuje jen do ukončení ThumbDeck; kdyby se rozešel, **⌥ + klik** vždy pošle druhou akci.

**Fokus se vrátí tam, kde akce začala.** Při prvním stisku si ThumbDeck zapamatuje aplikaci, okno, textové pole a pozici kurzoru; při druhém stisku tam fokus nejdřív vrátí a teprve pak pošle stop. Nadiktovaný text tak skončí tam, odkud se diktování spustilo, i když jsi mezitím klikal jinam. (Používá oprávnění Zpřístupnění; bez něj se vrátí jen aplikace.)

### Příklad: diktování ve Wispr Flow

[Wispr Flow](https://wisprflow.ai) nereaguje spolehlivě na uměle poslané zkratky, ale má URL schéma:

| Pole | Hodnota |
|---|---|
| Typ | Odkaz |
| Odkaz | `wispr-flow://start-hands-free` |
| Druhý stisk | `wispr-flow://stop-hands-free` |

První stisk spustí diktování, druhý ho korektně ukončí.

### Tlačítko myši (Logitech)

ThumbDeck reaguje na **⌃⌥⌘M**, takže stačí tuto zkratku přiřadit tlačítku myši. Např. u Logitech M720 Triathlon a dalších myší s **Logi Options+**:

1. Logi Options+ → vyber myš → **palcové tlačítko** (gesture button).
2. Akce **Klávesová zkratka** (Keyboard shortcut).
3. Stiskni **⌃⌥⌘M**.

Stejně to funguje s jakýmkoli nástrojem, který umí tlačítku přiřadit klávesovou zkratku.

## Oprávnění

| Oprávnění | Kdy | Proč |
|---|---|---|
| **Zpřístupnění** (Soukromí a zabezpečení → Zpřístupnění) | při prvním použití tlačítka typu *Zkratka* nebo tlačítka start / stop | odesílání klávesových zkratek do jiných aplikací; návrat fokusu při druhém stisku |

Globální zkratka ⌃⌥⌘M ani spouštění aplikací a odkazů žádné oprávnění nepotřebují.

Když macOS žádá o oprávnění, i když je ThumbDeck v seznamu zaškrtnutá: aplikace byla znovu sestavena s jiným podpisem. ThumbDeck ze seznamu odeber (−) a při dalším použití povol znovu.

## Překlady

Jazyk rozhraní se volí v liště menu → **Language / Jazyk**. Výchozí je jazyk systému, pokud ho ThumbDeck má, jinak angličtina.

Texty jsou v souborech JSON (stejný formát jako v MacAntenaAnalyzer):

```json
{ "jazyk": { "kod": "de", "nazev": "Deutsch", "autor": "Jméno" },
  "texty": { "menu.settings": "Tasten-Einstellungen…",
             "kind.app":      { "en": "App", "text": "App" } } }
```

- Vestavěné jazyky jsou v [`Languages/`](Languages) (`en.json`, `cs.json`), `build.sh` je kopíruje do aplikace.
- Vlastní jazyky patří do `~/Library/Application Support/ThumbDeck/Languages/` – přes **Jazyk → Importovat soubor jazyka…**, nebo soubor stačí nakopírovat. Soubor s kódem vestavěného jazyka přepíše jeho texty (oprava překladu).
- **Jazyk → Šablona pro nový jazyk…** uloží všechny klíče s anglickým originálem a prázdným `text` k vyplnění; **Exportovat překlad „…“** uloží stejně aktuální jazyk.
- Chybějící nebo prázdný text se ukáže anglicky. Text, jehož značky (`%@`, `%d`) nesedí s angličtinou, se nepoužije (import to ohlásí), takže překlep aplikaci neshodí.
- Pro zkoušení přebije volbu proměnná prostředí `THUMBDECK_LANG=en`.

Podrobnosti pro překladatele: [docs/translations.md](docs/translations.md) (anglicky).

## Konfigurace

Soubor: `~/Library/Application Support/ThumbDeck/config.json` (v Nastavení tlačítko *Konfigurační soubor*). Při prvním spuštění se vytvoří výchozí. Ruční úpravy se projeví při dalším otevření okénka.

```json
{
  "buttons" : [
    { "name" : "Snímek výběru", "kind" : "shortcut", "shortcut" : "⇧⌘4" },
    { "name" : "Diktování", "kind" : "url",
      "url" : "wispr-flow://start-hands-free", "secondURL" : "wispr-flow://stop-hands-free" },
    { "name" : "AI", "kind" : "group", "icon" : "sf:sparkles",
      "children" : [
        { "name" : "Claude", "kind" : "app", "appPath" : "/Applications/Claude.app" }
      ] }
  ]
}
```

| Klíč | Význam |
|---|---|
| `name` | název (tooltip) |
| `kind` | `app`, `shortcut`, `url`, `group` |
| `appPath` / `bundleID` | aplikace – cesta k `.app` (přednost), nebo bundle ID |
| `shortcut`, `secondShortcut` | zkratka a volitelná zkratka pro druhý stisk |
| `url`, `secondURL` | odkaz a volitelný odkaz pro druhý stisk |
| `children` | obsah skupiny |
| `icon` | vlastní ikona: `sf:název-symbolu`, `emoji:🤖`, `file:/cesta/k/obrázku-nebo.app` |
| `hoverDelay` *(nejvyšší úroveň)* | za kolik sekund se rozbalí skupina pod kurzorem (výchozí `1`) |
| `background` *(nejvyšší úroveň)* | `none` (jen ikony, výchozí) nebo `glass` (sklo) |
| `glassTransparency` *(nejvyšší úroveň)* | průhlednost skla 0–100 % (výchozí `25`) |

## Struktura projektu

| Soubor | Obsah |
|---|---|
| `Sources/ThumbDeck/main.swift` | start aplikace, ikona v liště, globální zkratka, menu |
| `Sources/ThumbDeck/HotKey.swift` | globální klávesová zkratka (Carbon) |
| `Sources/ThumbDeck/LauncherPanel.swift` | kruhové okénko: prstence tlačítek, rozbalování skupin, popisky |
| `Sources/ThumbDeck/Config.swift` | model konfigurace, načítání a ukládání JSON |
| `Sources/ThumbDeck/Launchers.swift` | provedení akcí tlačítek, ikony |
| `Sources/ThumbDeck/KeyShortcut.swift` | parsování, zobrazení a odesílání klávesových zkratek |
| `Sources/ThumbDeck/SettingsWindow.swift` | okno Nastavení (SwiftUI): strom, drag & drop, výběr ikon |
| `Sources/ThumbDeck/Languages.swift` | jazyky rozhraní: načítání, import, šablony |
| `Languages/*.json` | vestavěné překlady |
| `build.sh` | sestavení, podpis, instalace a DMG |
| `Resources/AppIcon-1024.png`, `scripts/make-icon.swift` | ikona aplikace a skript, který ji kreslí |
| `appstore/` | podklady pro Mac App Store: texty (`manifest.json`), snímky, projekt XcodeGen (`project.yml`), entitlements, privacy manifest |
| `docs/screenshots/` | snímky obrazovky |

Globální zkratku změníš v `main.swift` (`HotKey(keyCode:modifiers:)`).

## Licence

ThumbDeck je svobodný software: můžeš ho šířit a upravovat za podmínek licence
[GNU General Public License v3.0](LICENSE) (GPL-3.0). © 2026 Tomáš Kaplan, OK1XOE.
