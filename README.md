<p align="center">
  <img src="inkies/Assets.xcassets/AppIcon.appiconset/mac_512@2x.png" alt="Inkies Icon" width="128" />
</p>

<h1 align="center">Inkies</h1>

<p align="center">
  <strong>English</strong> | <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.1-red.svg" alt="License: MITNC-1.1" /></a>
  <a href="project.yml"><img src="https://img.shields.io/badge/macOS-14.6%2B-blue.svg" alt="macOS 14.6+" /></a>
  <a href="project.yml"><img src="https://img.shields.io/badge/Swift-6.0-orange.svg" alt="Swift 6.0" /></a>
  <a href="https://github.com/SteveShi/inkies/releases"><img src="https://img.shields.io/github/v/release/SteveShi/inkies" alt="GitHub Release" /></a>
</p>

**Inkies** is a native macOS editor and live previewer for the [Ink](https://www.inklestudios.com/ink/) narrative scripting language by [inkle](https://www.inklestudios.com/). Built with SwiftUI, AppKit, and an offline in-process `ink-full.js` compiler (`inkjs@2.4.1`, `inkVersion 21`), it compiles and previews stories out of the box with zero external dependencies.

## Screenshots

<p align="center">
  <img src="docs/screenshots/workspace-light.png" alt="Inkies Light Mode workspace showing the sidebar, syntax-highlighted editor, live story preview, and Outline Inspector" width="100%" />
  <br />
  <sub>Light Mode workspace with sidebar, editor, live preview, floating Liquid Glass controls, and pinned <strong>Outline</strong> Inspector</sub>
</p>

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/workspace-dark.png" alt="Inkies Dark Mode workspace with live Variables Inspector" />
      <br />
      <sub>Dark Mode with live <strong>Variables</strong> watcher &amp; <code>#</code> tag pills</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/goto-anything.png" alt="Go to Anything command sheet (Cmd+P)" />
      <br />
      <sub><strong>Go to Anything</strong> (<code>⌘P</code>) for symbols and stories</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/settings-general.png" alt="Settings General tab with mini-window appearance cards" />
      <br />
      <sub><strong>Settings → General</strong> (<code>⌘,</code>) appearance cards &amp; preview toggles</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/settings-compiler.png" alt="Settings Compiler tab showing built-in ink-full.js and optional local inklecate" />
      <br />
      <sub><strong>Settings → Compiler</strong> (<code>⌘,</code>) engine selection</sub>
    </td>
  </tr>
</table>

## Features

- **In-Process Compiler (Zero Setup)**: Compiles Ink scripts in-process via JavaScriptCore using the bundled `ink-full.js` (`inkjs@2.4.1`, `inkVersion 21`) with zero temp-file disk I/O. Teams that need a specific `inklecate` binary can switch to a local executable in **Settings (`⌘,`) → Compiler**, with auto-detection (Homebrew, `Inky.app`, `~/.local/bin`), Security-Scoped Bookmarks, smoke-test validation, and one-click fallback.
- **Incremental Live Preview**: Loads the WebView shell once and syncs story edits, theme changes, tag visibility, and node jumps over a JS bridge without reloading or losing playback progress. Supports Step Back (`⌥⌘←`), Restart (`⌘R`), starting knot/stitch selection and `# Tags` toggle in the floating preview bar, live-compile pause with manual compile, and official Inky tags (`# CLEAR`, `# TITLE:`, `# CLASS:`).
- **Inky-Grade Inspector & Navigation**: Three-tab right Inspector (`⌥⌘I`) with a top-pinned segmented control covering **Issues** (`ERROR`, `WARNING`, `TODO`, and runtime diagnostics with click-to-jump and `⌘.` Next Issue), **Outline** (knots, stitches, and functions with play-from-node), and **Variables** (live `VAR` / `LIST` watcher), paired with **Go to Anything** (`⌘P`).
- **Ink 1.1+ Editor**: Native `NSTextView` with syntax highlighting for parameterized knots and functions, Unicode identifiers, nested choices and gathers, suppression brackets `[...]`, tunnels, threads, glue, list operators, built-in functions, escapes, and `TODO:` markers. Includes a line-number ruler with issue indicators and tooltips, a floating status bar (`Live` / `Paused`, error/warning/TODO counters, cursor line & column), native Find & Replace (`⌘F` / `⌥⌘F`), an Undo-preserving Ink snippet menu, in-library `INCLUDE` resolution, automatic `EXTERNAL` preview stubs, bundled example stories, and official `GenerateStats()` document statistics (`⇧⌘C`).
- **Native macOS & Liquid Glass UI**: Collapsible `NavigationSplitView` sidebar with search, a clean three-group detail toolbar (`Step Back` + `Restart Story` | `Export` | `Inspector`), macOS 26 Liquid Glass floating capsules and grouped toolbar (with `.regularMaterial` fallback on macOS 14.6 to 15), live System / Light / Dark appearance sync via `AppAppearanceController` (selectable in **Settings (`⌘,`) → General** or **View → Appearance**), WCAG AA+ palettes across editor and preview, and a two-tab native Settings window (`General` and `Compiler`).
- **Multi-Format Export & Finder Integration**: Export raw Ink (`.ink`, `⌘E`), compiled JSON (`.json`, `⌘J`), or a standalone playable web page (`.html`, `⌘B`). Opens `.ink` files directly from Finder, includes a What's New sheet under **Help**, and delivers automatic updates via Sparkle 2.
- **Bilingual Localization**: Full **English** and **Simplified Chinese (`zh-Hans`)** interface backed by `Localizable.xcstrings`.

## Installation

### Requirements

- **macOS 14.6 (Sonoma) or later** (Universal Binary for Apple Silicon and Intel; native Liquid Glass on macOS 26 Tahoe).
- **No external compiler required.** Optional local `inklecate` can be enabled in **Settings (`⌘,`) -> Compiler** (for example after `brew install inkle/inkle/inklecate`).

### Homebrew

```bash
brew tap SteveShi/tap
brew install --cask inkies
```

### Direct Download

Download the latest Universal or Apple Silicon DMG/ZIP from [GitHub Releases](https://github.com/SteveShi/inkies/releases). Inkies checks for updates automatically through **Inkies -> Check for Updates...** (Sparkle 2).

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘N` | New Ink File |
| `⌘S` | Save Project |
| `⌘W` | Close Window |
| `⌘P` | Go to Anything |
| `⌥⌘I` | Toggle Inspector |
| `⌘.` | Next Issue |
| `⌘F` / `⌥⌘F` | Find / Find and Replace |
| `⌥⌘←` | Step Back in Story |
| `⌘R` | Restart Story |
| `⇧⌘C` | Word Count and Statistics |
| `⌘E` / `⌘J` / `⌘B` | Export `.ink` / `.json` / `.html` |
| `⌘,` | Settings |

## Building from Source

`inkies.xcodeproj` is generated from [project.yml](project.yml) and is not committed to git.

### Prerequisites

- macOS 14.6+
- Xcode 16+ (Swift 6.0)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

### Steps

```bash
git clone https://github.com/SteveShi/inkies.git
cd inkies
sh scripts/generate_project.sh
open inkies.xcodeproj
```

Press **⌘R** in Xcode, or build from the command line:

```bash
xcodebuild -project inkies.xcodeproj -scheme inkies -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

## Tech Stack

- **Swift 6.0, SwiftUI & AppKit**: Native macOS layout, settings, and `NSTextView` editor
- **SwiftData**: Local story library persistence
- **JavaScriptCore & InkJS**: Offline in-process `ink-full.js` compiler and runtime
- **WebKit (`WKWebView`)**: Incremental interactive story preview
- **Sparkle 2**: Automated in-app updates
- **XcodeGen**: Declarative project configuration via `project.yml`

## License

Licensed under the **MIT + No Capture License (MITNC-1.1)** (`SPDX-License-Identifier: LicenseRef-MITNC-1.1`, a source-available license). See [LICENSE](LICENSE) for full terms.

## Acknowledgments

- [inkle](https://github.com/inkle) for creating Ink and the Inky rendering specification.
- [inkjs](https://github.com/y-less/inkjs) maintainers for the JavaScript compiler and runtime.
- [Sparkle](https://github.com/sparkle-project/Sparkle) for macOS auto-updates.
