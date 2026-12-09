# Shellbridge: design handoff v0.1

Screen designs for iOS 18 and macOS 15, in light and dark mode, using the native Apple look with one accent color, Bridge Teal. They are based on the [PRD](../product/shellbridge-prd.md) v0.1 and the [architecture spec](../architecture/shellbridge-spec.md) v0.2.

- **Live canvas** (comments, zoom): https://claude.ai/artifact/AHpAqn4QkxpdiUuYmgFzf4. The files in `canvas/` match the version published on 2026-12-05.
- **iPad** isn't drawn. It follows the Mac layout as a split view: a sidebar of hosts, then the session.

![Foundations](screens/Main.png)

## What's here

| Path | Contents | Who it's for |
|---|---|---|
| `screens/` | PNG of every board, rendered at 2x | Everyone: reviewing designs and comparing builds against them |
| `html/` | The same boards as standalone HTML. Open them in any browser to select text and inspect sizes and colors. | Developers |
| `design-tokens.json` | Colors (light and dark), type scale, spacing, radii, hit targets and SF Symbol names | Developers and design tools |
| `canvas/` | Editable design-canvas source (`*.dc.html` plus `canvas.json`) | Editing the design. These need the canvas runtime, so edit them through the live canvas, not from disk. |
| [`../../Sources/Resources/Assets.xcassets`](../../Sources/Resources/Assets.xcassets) | The color tokens as named colors with Any and Dark appearances, plus `AccentColor` | Already wired into both app targets |
| [`../../Scripts/design/`](../../Scripts/design) | The scripts that rebuild everything above from `canvas/` | Whoever updates the design |

## Boards

| Board | Screens | PRD requirements |
|---|---|---|
| [`Main`](screens/Main.png): Foundations | Principles, color tokens, type, spacing and icons, and components in both modes | — |
| [`iPhone-Hosts-Terminal`](screens/iPhone-Hosts-Terminal.png) | Hosts list; SSH terminal with the accessory key row and an inline reconnect marker | H-1–H-6, S-1, S-7, S-9 |
| [`iPhone-Files-VNC`](screens/iPhone-Files-VNC.png) | SFTP browser with a transfer tray; VNC session with floating controls and trackpad / direct mode | F-1–F-6, F-9, V-1–V-6 |
| [`iPhone-Security`](screens/iPhone-Security.png) | First-connect host-key trust sheet; new Secure Enclave key | S-4, C-1–C-3 |
| [`Mac-Terminal`](screens/Mac-Terminal.png) | Host sidebar, tabbed sessions, status bar with negotiated algorithms and forwards | S-1, S-2, S-5, S-6, X-1 |
| [`Mac-Files`](screens/Mac-Files.png) | Finder-style SFTP list, docked transfer queue, inline conflict prompt | F-1–F-8 |
| [`Mac-VNC`](screens/Mac-VNC.png) | VNC session window: scaling, clipboard, Send Keys, Disconnect | V-2–V-7, X-1 |
| [`Mac-HostKey`](screens/Mac-HostKey.png) | Host key changed: connection blocked, no "connect anyway" | S-4, C-5; spec §6.2.4 |

Each board shows every screen in light and dark side by side.

## Colors

The 12 foundation tokens are on the Foundations board. The 10 supporting tokens are the values the screen boards use for text on fills, tints and selection. Every color is in the asset catalog as `sb<Name>`.

| Token | Light | Dark | Use |
|---|---|---|---|
| `accent` | `#007C89` | `#40C8E0` | Bridge Teal: tint, primary buttons, progress (also `AccentColor`) |
| `background` | `#F2F2F7` | `#000000` | Grouped screen background |
| `surface` | `#FFFFFF` | `#1C1C1E` | Cards and rows |
| `surfaceRaised` | `#F9F9FB` | `#2C2C2E` | Toolbars, accessory row, sheets |
| `separator` | `#D1D1D6` | `#38383A` | Hairlines between rows |
| `textPrimary` | `#1D1D1F` | `#F5F5F7` | Primary text |
| `textSecondary` | `#5E5E63` | `#AEAEB2` | Secondary text |
| `success` | `#1E7B34` | `#30D158` | Connected, verified key |
| `warning` | `#9A5B00` | `#FFB340` | Reconnecting, legacy algorithms |
| `danger` | `#C9001A` | `#FF6961` | Host key changed, delete, disconnect |
| `terminalBackground` | `#FBFBFD` | `#0E1116` | Terminal canvas (default theme) |
| `terminalText` | `#1D1D1F` | `#E6EDF3` | Terminal foreground (default theme) |
| `accentText` | `#006672` | `#5AD4EA` | Accent-colored text and links |
| `onAccent` | `#FFFFFF` | `#00262D` | Text on an accent fill |
| `accentTint` | `#DDF0F2` | `#0F3439` | Tinted buttons and icon tiles |
| `selection` | `#007C89` | `#0B6A76` | Selected row in a Mac sidebar or list |
| `onSelection` | `#FFFFFF` | `#FFFFFF` | Text on a selected row |
| `successText` / `successTint` | `#16632A` / `#DFF3E4` | `#5BE37C` / `#123A1E` | Verified-key badge |
| `warningTint` / `warningBorder` | `#FFF4E0` / `#E8B866` | `#3A2A10` / `#7A5418` | Inline decision (transfer conflict) |
| `dangerTint` | `#FBE3E5` | `#3B1416` | Destructive buttons, danger icon tile |

**Contrast.** These pairs were checked against WCAG 2.x and all meet 4.5:1 in both modes:
- text: both text tokens on `background`, `surface` and `surfaceRaised`;
- accent: `accentText` on those fills and on `accentTint`, and `accent` on `surface`;
- status: `success`, `warning` and `danger` on `surface`, `successText` on `successTint`, and `danger` on `dangerTint`;
- fills: `onAccent` on `accent`, and `onSelection` on `selection`;
- terminal: `terminalText` on `terminalBackground`.

**Don't** put `onAccent` on `selection`: in dark mode the pair falls to 2.5:1. That is why `onSelection` exists.

**Use system colors, not tokens,** for chrome the boards draw flat: sidebar and toolbar materials, sheet backgrounds, segmented-control and bordered-button fills, the Toggle tint and the keyboard. `design-tokens.json` lists these under `systemColor`. The boards' greys for those surfaces vary slightly between screens and aren't a spec.

In SwiftUI, Xcode generates a symbol for each color:

```swift
Text("prod-bastion").foregroundStyle(Color.sbTextPrimary)
Label("Secure Enclave", systemImage: "key.viewfinder")
    .foregroundStyle(Color.sbSuccessText)
    .background(Color.sbSuccessTint, in: .rect(cornerRadius: 6))
```

`AccentColor` carries the accent values, so system controls pick up Bridge Teal without any code.

## Type, spacing and icons

- **Type:** use SwiftUI text styles (`.largeTitle`, `.title2`, `.headline`, `.body`, `.subheadline`, `.footnote`) so Dynamic Type works. The terminal and fingerprints use SF Mono: 12 pt on iPhone, 13 pt on Mac.
- **Spacing:** a 4-pt grid (4, 8, 12, 16, 20, 24, 32).
- **Corner radii:** continuous corners; 10 for iPhone cards, 8 for Mac panels, 6 for Mac controls.
- **Hit targets:** at least 44 pt on iOS and 24 pt on Mac.
- **SF Symbols:**

  | Use | Symbol |
  |---|---|
  | Host | `server.rack` |
  | Terminal | `terminal` |
  | Files | `folder` |
  | Desktop | `display` |
  | Secure key | `key.viewfinder` |
  | Trusted host | `checkmark.shield` |
  | Key changed | `exclamationmark.shield` |
  | Transfers | `arrow.up.arrow.down` |

## Rules a build has to keep

1. **Use system components first.** `List`, `NavigationSplitView`, `.sheet`, `Toolbar` and SF Symbols. Build custom chrome only where Apple has no pattern.
2. **Never show status by color alone.** Every status pill pairs a dot with a word: Connected, Reconnecting…, Offline.
3. **Use text styles, not point sizes.** Dynamic Type applies to everything except the terminal, which follows its own font-size setting (PRD X-4).
4. **Make a changed host key block the connection.** Disconnect is the default button. "Replace Saved Key…" opens a second confirmation where the user types the host name. There is no bypass, including for a key change that arrives through iCloud sync (PRD S-4, C-5).
5. **Make first-connect trust neutral, not alarming.** It uses a teal shield and shows the fingerprint grouped in fours, and there is no "don't ask again".
6. **Show reconnects and transfer conflicts inline.** Alerts are only for decisions that block. A conflict waits in the queue and doesn't stop other transfers.
7. **Make Secure Enclave the default for new keys,** not an advanced option.
8. **Keep the remote desktop out of appearance mode.** Only the VNC window chrome follows light and dark.

## What's placeholder

- **Sample data:** host names, addresses, user names, file names, fingerprints and terminal output.
- **Icons:** the boards draw approximations; the build uses the SF Symbols listed above.
- **iPhone status bar:** the mockups leave out the status bar and Dynamic Island but reserve the space at the top.
- **Terminal colors:** the ANSI colors in the terminal samples (green prompt, blue path) show a default theme. Terminal themes are user-selectable (PRD S-8) and aren't tokens.

## Updating the handoff

1. Edit the design on the live canvas.
2. Copy its `project/` files into `canvas/`.
3. Run `Scripts/design/build_handoff.sh`. It regenerates `html/`, `screens/`, `design-tokens.json` and the color sets in the asset catalog. Add `--zip` to also write a shareable archive.

The script needs Node.js, Python 3 and Google Chrome.
