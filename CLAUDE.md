# CLAUDE.md

The workflow (roles, flow, comments, pings, merge methods, messages to the user) comes from the `tsouquet-workflow` plugin, pinned in `.claude/settings.json`. This file holds only what is specific to floating-term.

## 1. Project

**GlassTerm**: a floating terminal for macOS on real Liquid Glass, with rounded corners, toggled by a global shortcut (Cmd+`).

- Swift + AppKit. No SwiftUI for the window.
- Swift Package Manager. The package lives at the repository root: `Package.swift`, `Sources/GlassTerm/`, `Resources/`, `scripts/`.
- macOS 26 minimum.
- Terminal emulation: SwiftTerm, class `LocalProcessTerminalView`.
- Background: `NSGlassEffectView`.
- Plan issues (`[Plan] …`) are the source of truth. The dev implements the plan, no more and no less.

## 2. Checks

These are the checks that "every project check" refers to in the issue and PR templates.

| Check | Command |
|---|---|
| Build | `swift build -c release` |
| Format (lint) | `swift format lint --strict --recursive Package.swift Sources Tests` |
| Format (fix) | `swift format --in-place --recursive Package.swift Sources Tests` |
| Tests | `swift test`, once a test target exists |
| App bundle | `scripts/build-app.sh`: builds, signs ad hoc, installs into `~/Applications` |

- Format uses the swift-format bundled with the toolchain, with its default configuration.
- These checks apply from GlassTerm Step 1, when `Package.swift` exists. Before that, a PR states "not verifiable" for them.
- A check with no Swift file to work on is not a pass: `swift format lint` exits 0 on empty or missing paths. Until `Sources/` holds Swift files, the checks are "not verifiable".
- UI behaviour is not covered by commands: the user verifies it visually, following the list in each plan's acceptance criteria.

## 4. Quality rules

- One step at a time. Never start the next plan on your own.
- Check the real APIs (installed SDK, pinned SwiftTerm version) instead of assuming. Report any deviation from the plan.
- Small, clear commits.
- Short, readable code.
- **Every setting lives in `Config.swift`**, commented.
- When blocked (permission, toolchain, unexpected macOS behaviour), stop and explain instead of working around it.

## 5. Product invariants

- Never a Dock icon, a Cmd+Tab entry or a menu-bar icon. No `NSStatusItem`, even "to help".
- A borderless `NSPanel` overrides `canBecomeKey` to return `true`, otherwise it never receives the keyboard.
- An `LSUIElement` app has no main menu by default, so Cmd+C / Cmd+V do not work unless a main menu is created or the shortcuts are handled another way.
- SwiftTerm: use `processDelegate` and never replace `terminalDelegate`, which `LocalProcessTerminalView` sets to itself (checked in v1.99.5; its doc comment still says `delegate`).
- The app is **not** sandboxed: the shell must reach the whole file system.
- Option is not Meta: `optionAsMetaKey = false`, so Option still types `|`, `{`, `}`, `[`, `]`, `~`, `\`.
- The shell is never killed when the panel is hidden.
- Escape never hides the panel (vim needs it).
- The background is a real `NSGlassEffectView`, never `NSVisualEffectView`, never "transparency + blur".
- The hotkey keycode depends on the keyboard layout and stays adjustable in `Config.swift`.

## 6. Security

- The app adds no network access.
- Never log the shell environment.
- Dependencies are pinned to an exact released version, and `Package.resolved` is committed.
- The `.app` gets ad hoc code signing only (`codesign --force -s -`), with no Developer ID and no notarization.
