# CLAUDE.md

Rules for every session working in this repository (planner, dev, reviewer).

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

## 3. Workflow

- **Roles**: the planner writes the plan issues and never writes code; the dev implements; the reviewer checks the PR against the plan and never fixes anything. Only the user merges: no auto-merge, no admin bypass.
- **Flow**: plan issue → branch `<type>/<n>-<slug>` from a freshly fetched `origin/develop` (type = feat | fix | refactor | chore | docs | ci) → PR to `develop` → reviewer verdict → the user merges.
- **Branch type ↔ label**: the branch type maps to the issue's type label: `feat` ↔ `feature`, `fix` ↔ `bug` or `security`, `refactor` / `chore` / `docs` ↔ the same name, `ci` ↔ `chore`.
- **Comments**: everyone shares one GitHub account, so every comment starts with its role: `[planner]`, `[dev]` or `[reviewer]`.
- **Questions**: a dev question goes on the issue, as a `[dev]` comment with the `question` label; the planner answers with `[planner]` and removes the label. A problem with the plan found while implementing goes on the PR, with the `question` label.
- **Pings**: GitHub does not wake the sessions. After each GitHub action, send the session concerned the link only.
- **Merge methods**: squash into `develop`, merge commit into `master` (enforced by rulesets).
- **Branches**: `master` is production only. Never base a branch on it, and never build or run it locally.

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

- No secret, token, internal URL or personal e-mail address in code, issues, PRs, releases or messages.
- The app adds no network access.
- Never log the shell environment.
- Dependencies are pinned to an exact released version, and `Package.resolved` is committed.
- The `.app` gets ad hoc code signing only (`codesign --force -s -`), with no Developer ID and no notarization.
- Git tags are signed with the user's SSH signing key (from their global git config), and tag signing is never disabled.
- Repository settings change only with the user's direct OK.
- Fail closed: an error is never read as "fine" or "up to date".

## 7. Messages to the user

Every message to the user ends, always last, with:

```
## 👉 À toi
- [ ] <action, with link> — <what the user must decide + the facts or options needed to choose>
```

It lists every pending action. If nothing is pending, it reads `## 👉 À toi`, then `Rien à faire pour toi.`
