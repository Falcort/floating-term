# GlassTerm

GlassTerm is a floating terminal for macOS. One shortcut, Cmd+`, brings it up as a panel of real
Liquid Glass with rounded corners, on the display where your mouse is, and sends it away again.
Your shell keeps running while the panel is hidden. It has no Dock icon, no Cmd+Tab entry and no
menu-bar icon.

## Requirements

- macOS 26 or later.
- A Swift 6 toolchain (Xcode 26 or later, or the Swift 6.2 command-line tools) to build it.
- The JetBrains Mono font, if you want it (optional). Without it, GlassTerm uses the system
  monospaced font.

## Build and install

```bash
scripts/build-app.sh
open ~/Applications/GlassTerm.app
```

`scripts/build-app.sh` builds the app, signs it ad hoc (`codesign -s -`: no Developer ID, not
notarized), and installs it into `~/Applications`. It stops a running GlassTerm first, which ends
the shell in it. Because the app is not notarized, you build it yourself; there is no download.

**The first launch adds GlassTerm to your login items**, once, so that it starts at login (see
[Settings](#settings) to turn that off). It starts hidden: press Cmd+` to bring it up. If macOS asks
for approval, the first panel shows a line saying so: turn GlassTerm on under System Settings ›
General › Login Items & Extensions › Open at Login. If registering fails, the first panel shows one
line instead, with an error code or the status that macOS gave.

## Use

- **Cmd+`** shows and hides the panel. Hiding never ends the shell.
- **Hiding on focus loss**: when another window takes the keyboard (you click another app, or press
  Cmd+Tab), the panel hides, unless you turn `hidesOnFocusLoss` off. Clicking inside the panel,
  selecting text, Escape and the shortcuts below never hide it.
- **Shortcuts** in the panel: Cmd+C copies the selection (nothing happens without one), Cmd+V pastes,
  Cmd+A selects everything, Cmd+K clears the screen and the scrollback, Cmd++ and Cmd+- change the
  font size (until the next launch), and Cmd+Q quits.
- **Escape** goes to the terminal (vim needs it). Control+C and the other Control keys reach the
  shell as usual.
- **Option is not Meta**: Option+key still types the characters of your layout, such as `|`, `{`,
  `}`, `[`, `]`, `~` and `\`.

## Displays

The panel opens on the display where the mouse is, left side, full height, 40 % of the width, with a
margin of 8 points. On a display with a camera housing, a shape of Liquid Glass grows out of the
camera into the panel, and goes back into it when you hide the panel; elsewhere the glass slides in
from the left edge. The glass is never see-through while it moves (macOS switches Liquid Glass off
below full opacity), so only the text fades in. With Reduce Motion on, nothing moves: the glass
appears and disappears at once, and only the text fades in. While the panel is open it follows
the displays: when the Dock shows or hides, or a display is plugged in or out, it fits itself again
(on the Mac's display if the one it was on is gone).

## Settings

Every setting is a constant in `Sources/GlassTerm/Config.swift`, with its comment. **Edit the file,
then run `scripts/build-app.sh`** to apply it.

| Setting | Default | What it does |
|---|---|---|
| `panelWidthRatio` | `0.40` | Share of the display's usable width that the panel takes. |
| `panelMargin` | `8` | Gap in points between the panel and the screen edges. |
| `cornerRadiusOverride` | `nil` | A fixed corner radius for the panel; `nil` lets macOS shape the corners. |
| `fallbackCornerRadius` | `16` | The radius before macOS 27, and the minimum on macOS 27. |
| `glassStyle` | `.regular` | The Liquid Glass style: `.regular` or `.clear`. |
| `glassTint` | `nil` | An optional tint of the glass. |
| `fontName` | `JetBrainsMono-Regular` | PostScript name of the terminal font. |
| `fontSize` | `13` | Terminal font size in points. |
| `fontSizeStep` | `1` | Points that Cmd++ and Cmd+- add or take off. |
| `minFontSize` | `9` | Smallest font size that Cmd+- reaches. |
| `maxFontSize` | `28` | Largest font size that Cmd++ reaches. |
| `animationDuration` | `0.35` | Seconds of the camera animation; `0` means no animation. |
| `fallbackAnimationDuration` | `0.15` | Seconds of the slide, and of the text's fade-in after the morph, the slide and Reduce Motion's appearing. |
| `animationWatchdogMargin` | `0.5` | Seconds an animation may overrun before it is finished by hand. |
| `cameraAnimationEnabled` | `true` | `false` always uses the slide. |
| `hidesOnFocusLoss` | `true` | Hide the panel when another window takes the keyboard. |
| `launchAtLogin` | `true` | Add GlassTerm to the login items at its first launch, once. |
| `terminalPadding` | `10` | Inner margin between the glass edge and the text. |
| `shellPath` | `nil` | The shell to start; `nil` means `$SHELL`, else `/bin/zsh`. |
| `translucentCellBackgrounds` | `false` | `true` makes cells with their own background as translucent as the rest. |
| `hotKeyKeyCode` | `kVK_ANSI_Grave` | Key code of the global shortcut. Change it for another keyboard layout. |
| `hotKeyModifiers` | `cmdKey` | Modifiers of the global shortcut. |
| `fallbackLang` | `en_US.UTF-8` | `LANG` for the shell when it is missing and the locale has no region. |

## Quit

GlassTerm has no Dock icon, no Cmd+Tab entry and no menu-bar icon. To quit it, press Cmd+Q while the
panel is up, or run `pkill -x GlassTerm` from any terminal. Quitting ends the shell running in the
panel; hiding the panel with Cmd+` does not.

## Uninstall

1. Quit GlassTerm (see above).
2. Remove the login item: in System Settings › General › Login Items & Extensions › Open at Login,
   remove GlassTerm. Or set `launchAtLogin = false` in `Config.swift`, run `scripts/build-app.sh`
   and launch the app once: it removes the item, then quit it again.
3. Delete `~/Applications/GlassTerm.app`.
4. Delete the app's saved settings: `defaults delete local.glassterm`.

## Security

- GlassTerm is **not sandboxed**: the shell it runs sees the whole disk, as in any terminal.
- It adds **no network access**, and writes nothing about your shell or its environment to any log.
- Programs in the terminal can **write** to the clipboard (OSC 52), but never **read** it: reads are
  denied.
- The app is signed ad hoc only, not notarized. Build it from this repository.
