# CLAUDE.md

The workflow (roles, flow, comments, pings, merge methods, messages to the user) comes from the `tsouquet-workflow` plugin, enabled in `.claude/settings.json`, with its version pinned in the user's settings. This file holds only what is specific to floating-term.

## 1. Project

**GlassTerm**: a floating terminal for macOS on real Liquid Glass, with rounded corners, toggled by a global shortcut (Cmd+`).

- Swift + AppKit. No SwiftUI for the window.
- Swift Package Manager. The package lives at the repository root: `Package.swift`, `Sources/GlassTerm/`, `Resources/`, `scripts/`.
- macOS 26 minimum.
- Terminal emulation: SwiftTerm, class `LocalProcessTerminalView`.
- Background: `NSGlassEffectView`.
- Plan issues (`[Plan] …`) are the source of truth.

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
- The tag check reads the version from `Resources/Info.plist` (`.github/tsouquet-kit.json`), so `CFBundleShortVersionString` must stay the first `x.y.z` string in that file, as a test guards.
- Visual QA, on top of the shared rules:
  - **Device and size**: the MacBook Pro's built-in display (1512 × 993 pt), with the Dock hidden (the user's setting) and shown. The panel is 40% wide, at an 8 pt margin.
  - **App left running**: the dev leaves the app built from the PR branch running, for the user's User checks.
  - **Project override** (approved by the user on 2026-12-05): Liquid Glass and the corner masks only exist when the window server composites the real window. So the dev may show the GlassTerm panel on screen and capture only that window (`screencapture -x -o -l <id>`), never clicking, typing or bringing another app forward. Before every on-screen capture, the dev asks the planner (SendMessage). The planner answers only when the user isn't doing their checks.
  - **Region captures** (extends the override above, approved by the user on 2026-12-11): a capture of a screen rectangle (`screencapture -x -R`, never `-C`) is allowed when the rectangle is entirely covered by a GlassTerm window that draws an opaque test pattern, with GlassTerm's glass above it, because a window-only capture shows the glass as a flat grey. Three safeguards apply, and each session is cleared by the planner like a window-only capture:
    - **No foreign window in front of the pattern over the rectangle**, checked on the on-screen window list before every capture, except the transparent macOS menu-bar overlay that covers the whole display. No rectangle (and no pattern) reaches into the menu-bar band.
    - **A baseline capture of the pattern alone**, in the same rectangle and under the same check, is verified over its whole rectangle against the drawn stripes (colours the check finds exact: every pixel of each stripe, except within 1 px of its edges, within 6/255 per channel of that stripe's median, in the drawn order and widths). Each capture is then compared with it on a band of pattern beyond the shadow, within 4/255 per channel. A file that fails either check is deleted unseen and the session stops.
    - **The files stay private** until they have passed. The report gives, for each capture, the window-list result, the largest difference and whether the file was kept or deleted.

## 4. Quality rules

- Check the real APIs (installed SDK, pinned SwiftTerm version) instead of assuming. Report any deviation from the plan.
- Small, clear commits.
- Short, readable code.
- **Every setting lives in `Config.swift`**, commented.
- When blocked (permission, toolchain, unexpected macOS behaviour), stop and explain instead of working around it.

## 5. Product invariants

- Never a Dock icon, a Cmd+Tab entry or a menu-bar icon. No `NSStatusItem`, even "to help".
- A borderless `NSPanel` overrides `canBecomeKey` to return `true`, otherwise it never receives the keyboard.
- **Who holds the keyboard while the panel opens**: the opening shape window may be key while it plays, so that its glass matches the key panel's (a key window's glass is drawn lighter, with a wider shadow). It never takes a click, never activates the app, and forwards every key event to the terminal, through the panel's `sendEvent` and `performKeyEquivalent`. The panel takes the keyboard from it at the hand-off. The closing shape window is never key, so that hiding gives the keyboard back at once.
- An `LSUIElement` app has no main menu by default, so Cmd+C / Cmd+V do not work unless a main menu is created or the shortcuts are handled another way.
- SwiftTerm: shell events go through `processDelegate`. `terminalDelegate` may be replaced **only** by the clipboard guard, which forwards every `TerminalViewDelegate` requirement to the `LocalProcessTerminalView` except OSC 52 clipboard reads (denied). Re-check the protocol and the guard at every SwiftTerm version bump: a new requirement with a default implementation would otherwise skip the view's own one.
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
- OSC 52: clipboard reads are denied, so no program, local or remote, can read the clipboard. Clipboard writes are allowed (user's decision, 2026-12-05).
- The login item goes only through `SMAppService.mainApp`, and only from the app installed in `~/Applications` or `/Applications` (never `swift run`, the test runner or `.build/GlassTerm.app`). Tests never touch the real service or the real `local.glassterm` defaults domain.
