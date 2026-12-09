# Shellbridge: Architectural Specification

**Status:** Draft v0.2 (2026-12-04). v0.2 replaces RoyalVNC, which was archived, with rootshell-vnc, raises the targets to iOS 18 / macOS 15, and applies a no-cost, permissive-license policy to every dependency (§11).
**Scope:** VNC remote desktop, SSH terminal and SFTP file transfer for iOS, iPadOS and macOS

---

## 1. Purpose and scope

Shellbridge is a native remote-access client for Apple platforms. It aims to be fast, secure by default and consistent across iPhone, iPad and Mac. One codebase serves all three, with platform-specific UI where it makes a real difference.

### 1.1 Goals (v1)

- **SSH terminal**: full xterm-256color emulation, multiple sessions, and hardware keyboard support.
- **SFTP**: remote file browsing and resumable transfers, with drag and drop on macOS and iPadOS.
- **VNC**: GPU-rendered remote desktop with touch, trackpad and keyboard input and clipboard sync. Apple Remote Desktop authentication is supported for Macs.
- **Secure credential handling**: SSH keys generated in the Secure Enclave, secrets kept only in the Keychain, and host-key verification that is on by default.
- **Privacy**: no telemetry and no third-party analytics ("Data Not Collected").

### 1.2 Non-goals (v1)

- RDP. The architecture leaves an extension point for it (§4).
- Mosh, telnet and serial connections. Mosh has a viable future path through swift-mosh (§8).
- Server-side components or a cloud relay.
- Team or shared vaults.

---

## 2. Platform baseline and required project changes

The current scaffold (`project.yml`) is a starting point. Several of its settings need to change before feature work begins:

| Item | Current | Required | Reason |
|---|---|---|---|
| iOS deployment target | 17.0 | **18.0** (done in `project.yml`) | rootshell-vnc, the VNC library (§6.1), requires iOS 18. |
| macOS deployment target | 12.0 | **15.0** (done in `project.yml`, including `LSMinimumSystemVersion`) | rootshell-vnc requires macOS 15. This also gives macOS parity with iOS for Observation (`@Observable`), SwiftData and modern SwiftUI windowing. |
| Swift language mode | 5.0 | **6** (strict concurrency) | The design relies on actors and `Sendable` boundaries (§5). Data-race checking catches session-threading bugs at compile time. |
| macOS entitlements (`Config/macOS-AppStore.entitlements`) | `app-sandbox` only | Add `com.apple.security.network.client` and `com.apple.security.files.user-selected.read-write` | Without `network.client`, outbound SSH and VNC sockets fail in the sandboxed build. SFTP uploads and downloads need user-selected file access. |
| Entitlements on Debug builds | none | Apply the same entitlements file to Debug | Sandbox bugs should show up during development, not first in Release. |
| `ITSAppUsesNonExemptEncryption` | `false` | **Re-assess** | The app ships SSH cryptography (AES-GCM, x25519, ECDSA) and, through rootshell-vnc, TLS via SwiftNIO SSL / BoringSSL. This probably qualifies for an exemption, but that is a legal determination, not a default. Settle the export-compliance answer before the first submission. |
| Keychain sharing / access group | none | Add one shared access group | Lets future extensions (File Provider, widgets) read credentials. |
| Test targets | none | Add one test target per package, plus UI test targets | See §12. |

**Naming risk.** Name availability and trademark clearance for "Shellbridge" are a product risk that sits outside this architecture, so they are tracked in §13.

---

## 3. Layered architecture

The code is organized as **local Swift packages** under `Packages/`. They are referenced from `project.yml` through a `packages:` section, and the two app targets stay thin. Each package compiles for both iOS and macOS. Platform differences are isolated in `#if os(...)` blocks inside the UI-facing packages only.

```mermaid
graph TD
    subgraph App["App targets (iOS / macOS)"]
        UI[SwiftUI shell<br/>navigation, windows, settings]
    end
    subgraph Feature["Feature packages"]
        TERM[ShellbridgeTerminal<br/>SwiftTerm bridge]
        VNCUI[ShellbridgeVNC<br/>rootshell-vnc adapter + renderer]
        FILES[ShellbridgeFiles<br/>SFTP browser + transfer queue]
    end
    subgraph Protocol["Protocol packages"]
        SSH[ShellbridgeSSH<br/>SSHTransport protocol<br/>CitadelTransport]
    end
    subgraph Foundation["Foundation packages"]
        SEC[ShellbridgeSecurity<br/>Keychain, Secure Enclave, known hosts]
        NET[ShellbridgeTransport<br/>Network.framework, reachability]
        CORE[ShellbridgeCore<br/>domain model, persistence, logging]
    end

    UI --> TERM & VNCUI & FILES
    TERM --> SSH
    FILES --> SSH
    VNCUI --> NET
    VNCUI --> SEC
    SSH --> SEC
    SSH --> NET
    TERM & VNCUI & FILES & SSH & SEC & NET --> CORE
```

### 3.1 Package responsibilities

| Package | Responsibilities | Third-party dependencies |
|---|---|---|
| **ShellbridgeCore** | Domain model: `HostProfile`, `CredentialRef`, `SessionDescriptor`, `ProtocolKind`. SwiftData schema and migrations. Error taxonomy. `os.Logger` categories. The `RemoteSession` / `SessionFactory` protocols (§4). | None |
| **ShellbridgeSecurity** | Keychain CRUD for passwords and imported keys. Secure Enclave key generation. Biometric gating. OpenSSH key import and export (PEM / OpenSSH format, passphrase decryption). Known-hosts store and the TOFU policy. Storage for VNC and ARD passwords. | swift-crypto / CryptoKit |
| **ShellbridgeTransport** | Network.framework (`NWConnection`) helpers for VNC sockets. Reachability (`NWPathMonitor`). Keepalive and reconnect policy. Proxy support (SOCKS5, HTTP CONNECT) as a later phase. | None |
| **ShellbridgeSSH** | The `SSHTransport` protocol and the `CitadelTransport` implementation. Covers connect, auth, PTY shell, exec, local and remote port forwarding, jump-host chaining and SFTP subsystem access. Maps errors into ShellbridgeCore types. | Citadel, swift-nio-ssh, SwiftNIO |
| **ShellbridgeTerminal** | Wraps SwiftTerm `TerminalView`: UIKit on iOS, AppKit on macOS. Bridges `TerminalViewDelegate` to an SSH shell channel. Themes, fonts, keyboard accessory bar, and session recording to asciinema `.cast`. | SwiftTerm |
| **ShellbridgeVNC** | The `VNCEngine` protocol and the `RootshellVNCEngine` implementation, which adapts rootshell-vnc into an async framebuffer/state stream. `FramebufferRenderer` protocol (Metal). Input translation for touch, pointer and keyboard. Clipboard bridge. | rootshell-vnc (pulls in SwiftNIO, SwiftNIO SSL, SwiftNIO Transport Services and attaswift/BigInt) |
| **ShellbridgeFiles** | SFTP directory model, transfer queue (concurrency, progress, resume, retry), conflict policy, and remote↔local path mapping. File Provider integration is a later phase. | (through ShellbridgeSSH) |
| **App** | SwiftUI navigation (sidebar of hosts → session view). Multi-window on macOS and iPadOS. Settings. Acknowledgements screen. `UIViewRepresentable` / `NSViewRepresentable` hosts for the terminal and framebuffer views. | None |

**Dependency rule:** arrows point downward only. Protocol packages never import UI frameworks. Feature packages never import each other. Only `ShellbridgeSSH` imports Citadel or NIOSSH, and only `ShellbridgeVNC` imports rootshell-vnc. Everything above them sees just the `SSHTransport` and `VNCEngine` protocols, which keeps both libraries swappable (§6.1, §6.2.1).

**Shared networking stack.** Citadel and rootshell-vnc both build on SwiftNIO, so the app ships a single networking runtime. Pin compatible SwiftNIO versions across both.

---

## 4. Protocol plug-in model

Every connection type implements one shared abstraction, so the UI shell stays protocol-agnostic and RDP can be added later without restructuring:

```swift
public enum ProtocolKind: String, Codable, Sendable { case ssh, sftp, vnc /* , rdp */ }

public protocol RemoteSession: AnyObject, Sendable {
    var id: UUID { get }
    var kind: ProtocolKind { get }
    var state: AsyncStream<SessionState> { get }   // connecting, authenticating, connected, reconnecting, closed(Error?)
    func connect() async throws
    func disconnect() async
}

public protocol SessionFactory: Sendable {
    var kind: ProtocolKind { get }
    func makeSession(for profile: HostProfile, context: SessionContext) throws -> any RemoteSession
}
```

- The App owns a `SessionRegistry` that maps each `ProtocolKind` to its `SessionFactory` and to a SwiftUI view builder for that kind of session.
- **RDP (future):** add a `ShellbridgeRDP` package that wraps FreeRDP's C API behind a Swift module map. The FreeRDP core is Apache-2.0; its iOS port files are MPL-2.0, which is file-level copyleft, so keep any modified MPL files segregated. The package would reuse ShellbridgeVNC's `FramebufferRenderer` for the framebuffer and register an `rdp` factory. Nothing in ShellbridgeCore, ShellbridgeSecurity or the UI shell should need to change beyond adding the enum case.

---

## 5. Concurrency model

- **Swift 6 strict concurrency** throughout.
- **One actor per live session** (`SSHSessionActor`, `VNCSessionActor`). The actor owns protocol state and serializes commands such as resize, send-key and open-channel.
- **Streams, not delegates, at package boundaries.** Callback- or delegate-based libraries (rootshell-vnc, SwiftTerm's `TerminalViewDelegate`) are adapted inside their package into `AsyncStream` / `AsyncThrowingStream` values:
  - SSH stdout/stderr → `AsyncStream<[UInt8]>` → the terminal feeds them on the main actor. NIO `ByteBuffer` never crosses the `ShellbridgeSSH` boundary.
  - VNC framebuffer dirty rects → `AsyncStream<FramebufferUpdate>` → the renderer.
  - Session state → `AsyncStream<SessionState>` → the UI.
- **The UI is `@MainActor`.** View models are `@Observable` classes isolated to the main actor.
- **NIO event loops** stay inside `ShellbridgeSSH`. Citadel already exposes `async` APIs, so no `EventLoopFuture` crosses the package boundary.
- **Cancellation.** Closing a tab or window cancels the session's root `Task`. That tears down channels in order (shell → SFTP → forwards → connection) and finishes every stream.
- **Backpressure.**
  - Terminal output is coalesced per display frame before `feed(byteArray:)`.
  - VNC requests the next framebuffer update only after the current frame is committed, unless ContinuousUpdates is negotiated.
  - SFTP transfers cap the number of in-flight read/write requests per file.

---

## 6. Feature design

### 6.1 VNC

**Primary library:** rootshell-vnc (`kitknox/rootshell-vnc`, MIT). It is the VNC package behind the rootshell terminal app and is also used by OpenScreens.

**Why not RoyalVNC:** RoyalVNC, the choice in v0.1, was **archived by its owner on 2026-10-05** and is now read-only. Its iOS view was never finished. It stays the documented fallback (a pinned fork) only.

**Protocol coverage**, as stated in the rootshell-vnc README:
- Security types:
  - classic VNC authentication
  - Apple Remote Desktop, including the Apple DH and Mac/SRP flows used by current macOS Screen Sharing
  - VeNCrypt 0.2 with X.509 TLS
- Encodings: Raw, CopyRect, Zlib, ZRLE, Tight, plus Apple Adaptive DCT and Apple HEVC (decoded by VideoToolbox) for macOS Screen Sharing hosts.
- It ships its own rendering target (`RFBRendering`) and SwiftUI components (`RemoteDesktopView`, `ConnectionView`).
- Requirements: Swift 6, **iOS 18 / macOS 15**.

**Gaps to confirm in the M3 spike** (R3):
- "No authentication" is not listed as a security type.
- Hextile, RRE and CoRRE are not listed. Hextile matters for some older servers.
- Package maturity: tags around 0.1.3, and tags up to 0.1.2 carried unsafe build flags, so pin a version of 0.1.3 or later.
- The public API surface for headless use, meaning a connection plus framebuffer callbacks without its SwiftUI views.

**Engine abstraction.** No ShellbridgeVNC type exposes rootshell-vnc types. The engine can therefore be replaced by a RoyalVNC fork, or extended upstream, without UI changes:

```swift
public protocol VNCEngine: Sendable {
    func connect(_ target: VNCTarget, credentials: VNCCredentialProvider) async throws
    var state: AsyncStream<SessionState> { get }
    var framebuffer: AsyncStream<FramebufferEvent> { get }   // created(size) / resized(size) / updated(dirtyRect, pixels) / cursor(image, hotspot)
    func send(_ input: VNCInputEvent) async                   // pointer, key (keysym), scroll
    func setClipboard(_ text: String) async
    var remoteClipboard: AsyncStream<String> { get }
    func disconnect() async
}
```

**Rendering.** ShellbridgeVNC owns a `FramebufferRenderer` protocol so that the same pipeline can serve RDP later.
- **M3 decision point:** either adopt rootshell-vnc's `RFBRendering` behind that protocol, or use our own Metal renderer. Prefer the library's renderer if it handles partial updates and the HEVC/DCT paths well, because it already handles Apple's video encodings.
- **Our own Metal renderer**, if built:
  1. One `MTLTexture` the size of the remote desktop. Dirty-region uploads with `replace(region:)`, coalesced per display-link tick.
  2. A scale/pan transform on the GPU (fit, fill or 1:1).
  3. The cursor drawn as a separate overlay quad.
  4. Shared by the iOS (`UIView`) and macOS (`NSView`) hosts.

**Input mapping:**

| Platform | Input | Mapping |
|---|---|---|
| iOS / iPadOS | One-finger tap / drag | Choice of **trackpad mode** (relative cursor) or **direct mode** (absolute position). |
| | Two-finger tap | Right click. |
| | Two-finger pan | Scroll wheel. |
| | Pinch | Local zoom (not sent to the server). |
| | Pointer (Magic Keyboard / trackpad) | `UIPointerInteraction`, hover, and native scroll. |
| | Hardware keyboard | `UIKey` → X11 keysym. Includes a modifier and function-key accessory bar. |
| macOS | Mouse / trackpad / keyboard | Native `NSEvent` → RFB pointer and key events. Optional "send ⌘ as Super/Win" mapping. |

**Clipboard:** two-way sync with `UIPasteboard` / `NSPasteboard`, which the user can switch off per host. Text only in v1.

**Display management:** honor `DesktopSize` and `ExtendedDesktopSize`. Offer "resize remote to fit window" where the server supports it.

### 6.2 SSH

#### 6.2.1 Transport abstraction

```swift
public protocol SSHTransport: Sendable {
    func connect(_ target: SSHTarget, auth: SSHAuthProvider, hostKeys: HostKeyVerifier) async throws -> any SSHConnection
}
public protocol SSHConnection: Sendable {
    func openShell(pty: PTYRequest) async throws -> any SSHShellChannel   // bytes in/out + resize
    func exec(_ command: String) async throws -> SSHExecResult
    func openSFTP() async throws -> any SFTPSession
    func forwardLocal(_ spec: LocalForward) async throws -> any ForwardHandle
    func forwardRemote(_ spec: RemoteForward) async throws -> any ForwardHandle
    func jump(to target: SSHTarget, auth: SSHAuthProvider, hostKeys: HostKeyVerifier) async throws -> any SSHConnection
    func close() async
}
```

- **Primary implementation: `CitadelTransport`.** It uses Citadel (MIT) on swift-nio-ssh (Apache-2.0). Both are pure Swift with no C dependencies. Citadel provides (verified in its current docs):
  - `SSHClient.connect`
  - `jump(to:)`, chainable for multi-hop connections
  - `openSFTP()`
  - pluggable `SSHHostKeyValidator.custom(...)`
  - `SSHAuthenticationMethod.custom(...)` for arbitrary NIOSSH auth delegates
- **Fallbacks** (documented, built only if R1 materializes; all free, permissive licenses):
  1. **Custom swift-nio-ssh transport-protection types** (our own code, under Apache-2.0-licensed APIs). Adds `chacha20-poly1305@openssh.com` and `aes-ctr` + HMAC-SHA2 to the Citadel stack through `transportProtectionSchemes`.
  2. **`LibSSH2Transport`**: libssh2 (BSD-3-Clause) with OpenSSL 3.x (Apache-2.0), or a maintained Swift wrapper such as SwiftSFTP (Apache-2.0) for the SFTP side. This gives the broadest legacy-server coverage, but we carry its CVE patch stream (§10.3).
- **SwiftSFTP** (Apache-2.0; libssh2 + OpenSSL; SFTP only) is also an option as a dedicated SFTP engine behind `SFTPSession` if transfer speed becomes a problem. Its README claims 2.8–5.3× Citadel's throughput; we have not verified that.
- **Considered and rejected:**
  - **Traversio**: AGPL, or a paid commercial license. That fails the no-cost permissive policy (§11.1).
  - **A russh bridge** (Apache-2.0): permissive, but the Rust FFI cost isn't justified while the options above exist.

  Because the protocol surface above is the whole contract, swapping the transport is a single-package change.

#### 6.2.2 Algorithm coverage

| Category | swift-nio-ssh (bundled) | Citadel 0.12.x additions | libssh2 (fallback) |
|---|---|---|---|
| Key exchange | x25519 (curve25519-sha256) | DH group14 (SHA-1/SHA-256), opt-in | curve25519, ECDH, DH groups *(per libssh2 docs; confirm in spike)* |
| Ciphers | `aes128-gcm@openssh.com`, `aes256-gcm@openssh.com` | AES-128-CTR, opt-in (`SSHAlgorithms.all`) | AES-CTR, AES-GCM, chacha20-poly1305 *(confirm against the pinned version)* |
| Host keys | Ed25519, ECDSA P-256/384/521 | RSA host keys not documented | Ed25519, ECDSA, RSA (SHA-2 and legacy) |
| User keys | Ed25519, ECDSA, Secure Enclave P-256 (`NIOSSHPrivateKey(secureEnclaveP256Key:)`) | RSA user auth (`Insecure.RSA.PrivateKey`, via Citadel's NIOSSH fork) | Public keys, keyboard-interactive, agent |

swift-nio-ssh's 2025–2026 releases, up to 0.15.3, added no new algorithms.

**Consequences:**
- Modern OpenSSH servers negotiate fine with Citadel's defaults.
- Enabling Citadel's opt-in algorithms (AES-CTR, DH group14) covers many older servers. Offer this as a per-host "legacy compatibility" toggle, off by default.
- Servers that require chacha20-poly1305 only, CBC ciphers, or RSA-only host keys may still fail with Citadel.
- **Mitigation order:**
  1. Citadel's opt-in algorithms.
  2. Our own `NIOSSHTransportProtection` types (chacha20-poly1305, aes-ctr).
  3. `LibSSH2Transport` as a last resort.
- The UI must report negotiation failures precisely ("server offers only: aes128-cbc, …") rather than with a generic error.

#### 6.2.3 Authentication

The order follows what the server advertises:
1. **Public key**:
   - Secure Enclave P-256 (default for new keys; non-exportable; optionally gated by `biometryCurrentSet`)
   - imported Ed25519 / ECDSA / RSA keys stored in the Keychain
2. **Keyboard-interactive** (for 2FA and OTP prompts), through `SSHAuthenticationMethod.custom` and a UI prompt bridge. Citadel doesn't document keyboard-interactive directly, so it is implemented as a NIOSSH auth delegate.
3. **Password** (stored in the Keychain only when the user opts in)

The `SSHAuthProvider` protocol supplies credentials lazily, so biometric prompts show only when the server actually asks for the key.

Agent forwarding and FIDO/`sk-` keys are deferred (§13).

#### 6.2.4 Host-key verification

- A known-hosts store in ShellbridgeSecurity keyed by `host:port` holds the algorithm, the public key and the first-seen date.
- **First use:** show the SHA-256 fingerprint and randomart, and require an explicit "Trust" (TOFU).
- **Key mismatch:** block hard and show old and new fingerprints. Replacing the key takes a deliberate action. There is no "connect anyway" button.
- Import from `~/.ssh/known_hosts` is available on macOS when the user selects the file.
- Implemented as an `SSHHostKeyValidator.custom` delegate. `.acceptAnything()` is banned outside tests by a lint rule.

#### 6.2.5 Terminal (ShellbridgeTerminal)

**Library:** SwiftTerm (MIT, v1.15.0 as of July 2026). It ships a UIKit `TerminalView` on iOS and an AppKit `TerminalView` on macOS. It also has an **optional Metal (GPU) renderer** on macOS, iOS and visionOS, which should be enabled and evaluated for throughput in M1.

**Wiring** follows SwiftTerm's documented SSH pattern:
- `TerminalViewDelegate.send(source:data:)` → shell channel write.
- Channel data → `terminalView.feed(byteArray:)` on the main actor.
- `sizeChanged(source:newCols:newRows:)` → PTY window-change request.
- `setTerminalTitle`, `hostCurrentDirectoryUpdate` (OSC 7) and `requestOpenLink` are wired to tab title, SFTP "open here" and link handling.

**Features:**
- Themes and fonts.
- Scrollback size limit.
- iOS keyboard accessory row (Esc, Ctrl, Alt, Tab, arrows, function keys).
- Option-as-Meta on macOS.
- Bracketed paste with a multi-line paste confirmation.
- Optional `.cast` session recording, stored locally only.

**libghostty** (MIT) is the main alternative engine.
- `Lakr233/libghostty-spm` packages it as a prebuilt XCFramework for iOS 16+ and macOS 13+. It includes SwiftUI views and a host-managed I/O backend suited to SSH.
- rootshell, VVTerm and Glassdeck ship on it.
- **License:** MIT, but Ghostty's own bundled libraries and fonts are "not covered" by the package notices. Upstream Ghostty's bash/zsh shell integration is **GPLv3** and is deliberately not shipped by libghostty-spm. A license audit of the built XCFramework is required before adoption (§11.1).
- It stays out of v1 because the upstream API is still changing and has no tagged releases; consumers pin exact Ghostty revisions.

The ShellbridgeTerminal boundary (bytes in, bytes out, size events) keeps a later swap contained.

#### 6.2.6 Port forwarding

- Local (`-L`) and remote (`-R`) forwards defined per profile and started with the session.
- Dynamic (`-D`, SOCKS) is deferred.
- On iOS, forwards work only while the app is in the foreground. The UI says this explicitly (§8).

### 6.3 SFTP (ShellbridgeFiles)

- **Browser model:**
  - Directory listings cached per session, with invalidation on mutation and an explicit refresh.
  - Sorting and filtering, plus hidden-file toggles.
  - Symlinks resolved through `realpath`.
- **Operations:** list, stat, mkdir, rename, delete (recursive with confirmation), chmod, upload, download, and open in a local editor followed by re-upload with a conflict check.
- **Transfer queue:**
  - A `TransferQueue` actor with a configurable number of concurrent files (default 3).
  - Each file is chunked into pipelined read/write requests (default 64 KiB × 8 in flight).
  - Progress is reported as an `AsyncStream<TransferProgress>`.
  - **Resume:** a partial download resumes from the local file length. A partial upload resumes after `stat`ing the remote size. Both are verified by size, plus an optional hash through `exec` (`sha256sum`) when the server allows it.
  - **Conflict policy:** each conflict is resolved by ask, overwrite, skip, keep both or newer-wins.
- **Local side:**
  - On iOS, `UIDocumentPickerViewController` / `fileImporter` / `fileExporter` and the app container.
  - On macOS, user-selected and security-scoped bookmarks.
  - Drag and drop with `Transferable` on both platforms.
- **Background execution:** SFTP is not HTTP, so background `URLSession` cannot carry it. On iOS, a transfer started in the foreground asks for extra time when the app is backgrounded (`beginBackgroundTask`) and, on iOS 26 and later, continues as a **`BGContinuedProcessingTask`** with system progress UI where available [verify API availability during M2]. If it is still interrupted, it is checkpointed and resumes on return.
- **Later phase:** a File Provider extension exposes saved SFTP hosts in Files.app and Finder. That needs its own SSH connection management inside the extension process, and the shared Keychain access group from §2.

---

## 7. Persistence and sync

| Data | Store | Sync |
|---|---|---|
| Host profiles, groups, tags, terminal and VNC preferences | SwiftData (ShellbridgeCore schema, versioned migrations) | Optional, through CloudKit (SwiftData's CloudKit integration, private database) |
| Passwords, imported private keys, key passphrases | Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` by default) | Only if the user opts into iCloud Keychain sync per item. Opting in re-saves the item as a separate synchronizable item (`kSecAttrSynchronizable = true` with `kSecAttrAccessibleAfterFirstUnlock`), because a `ThisDeviceOnly` item can't be synchronizable. |
| Secure Enclave keys | Secure Enclave (Keychain reference) | **Never.** Bound to the device. Each device has its own key, and the app helps the user deploy its public key. |
| Known hosts | SwiftData | Synced only if the user opts in. A host-key entry that arrives by sync and is **new or changed** for a host already trusted on this device does not take effect until the user confirms it on that device. This keeps the §6.2.4 hard block from being bypassed by another device or by a compromised iCloud account. |
| Transfer checkpoints, recordings, logs | App container | Not synced |

Profiles refer to secrets only through `CredentialRef`, which holds a Keychain persistent reference. No secret material is ever written to SwiftData or CloudKit.

---

## 8. iOS lifecycle and backgrounding

iOS suspends apps shortly after they are backgrounded. TCP connections, including SSH, VNC and forwards, will drop. The design accepts this and does not try to fight it:

- **On backgrounding:**
  - Call `beginBackgroundTask` to finish in-flight writes and checkpoint SFTP transfers.
  - Send a final keepalive.
  - Snapshot the terminal scrollback and VNC last frame for the app switcher.
- **On foregrounding:**
  - Detect dead connections (keepalive timeout or `NWPathMonitor` change).
  - **Reconnect automatically**: re-authenticate silently when the credential allows it without a prompt, and reopen the shell.
  - Show a clear "session reconnected; remote state may have changed" marker in the terminal.
- **Recommendation to users:** run `tmux` or `screen` on the server. The app can attach automatically through an optional per-profile "startup command".
- **Future option: Mosh** (UDP, roaming-tolerant). **swift-mosh** (`wiedymi/swift-mosh`, MIT, iOS 16+ / macOS 13+) is a pure-Swift implementation of the Mosh protocol, transport and crypto. It would sit in a `ShellbridgeMosh` package that registers a `mosh` session factory (§4). **License gate:** the original Mosh is GPLv3, and swift-mosh's README doesn't say whether it is an independent implementation. Confirm its provenance before adopting it; if that can't be confirmed, a clean-room implementation from the protocol description is the alternative. Mosh bootstraps over SSH, so it would reuse `ShellbridgeSSH`. Out of scope for v1.
- **No background-audio or location tricks** to keep sockets alive. These are App Review risks and are not allowed.

---

## 9. macOS specifics

- **Window structure:** a `WindowGroup` per session, with native window tabs for terminals. The main window has a sidebar of hosts. Sessions can be opened in a new window or a new tab.
- **Menu bar commands** (`.commands`): New Connection, Duplicate Session, Reconnect, Send Ctrl-Alt-Del (VNC), Toggle Clipboard Sync, and font size.
- **App Sandbox:** network-client plus user-selected file access only. There is no Full Disk Access requirement.
- **Finder integration:** drag files onto an SFTP browser window to upload them, and drag out to download.
- **iPadOS:** gets the same multi-window model through `WindowGroup` scenes, pointer and keyboard shortcuts.

---

## 10. Security and privacy

### 10.1 Threat model (summary)

| Threat | Control |
|---|---|
| MITM on first connect | Mandatory TOFU confirmation with fingerprint display. Hard block when a key changes. |
| Device theft | Secure Enclave keys. Optional biometric gate per key and an app-wide lock. Keychain items marked `ThisDeviceOnly` by default. |
| Credential leakage through backups or sync | Secrets never stored in SwiftData or CloudKit. Synchronizable Keychain items only when the user opts in. |
| Malicious server (terminal escape abuse, oversized frames) | SwiftTerm is fuzzed upstream. Paste confirmation. OSC 52 clipboard writes ignored by default. VNC framebuffer dimensions bounded and validated before texture allocation. |
| Supply chain | Pinned SPM versions (`Package.resolved` committed). Dependency review on every bump. Advisories monitored (§10.3). |

### 10.2 Privacy

- No analytics, crash-reporting SDKs or network calls other than to hosts the user configured. This matches "Data Not Collected".
- Logs use `os.Logger` with `privacy: .private` for hostnames, usernames and paths.

### 10.3 Dependency vulnerability process

- Watch the GitHub security advisories for every dependency.
- Check the pinned versions quarterly and whenever a CVE is published.
- **If the libssh2 fallback is ever adopted**, the app takes on its patch stream itself. The research notes record a high-severity batch of SFTP and transport fixes in 2026, backported by distributions to 1.11.1. Plan for that cost before choosing it.

---

## 11. Dependencies and licenses

### 11.1 License policy (commercial, closed-source App Store distribution)

Every shipped dependency, **including transitive ones**, must meet all of these rules:
1. **No cost**: no paid or per-seat license is required.
2. **Permissive license**: MIT, BSD, Apache-2.0, ISC, zlib, OpenSSL-style, or public domain. MPL-2.0 (file-level copyleft) is acceptable only for unmodified files kept separate.
3. **No copyleft**: no GPL, LGPL or AGPL. LGPL is excluded too, because static linking on iOS conflicts with its relinking obligations.
4. Attribution obligations are met through the in-app **Acknowledgements** screen, which is generated from each package's LICENSE and NOTICE files, Apache-2.0 NOTICE files included.

**Enforcement:** CI runs a license check over `Package.resolved` (every resolved package's LICENSE file). It fails the build on any license outside the allow-list or on an unknown license. Any new or bumped dependency is reviewed against this policy.

### 11.2 v1 dependencies (all pass §11.1)

| Library | Role | License | Transitive dependencies (license) |
|---|---|---|---|
| rootshell-vnc (`kitknox/rootshell-vnc`) | VNC/RFB protocol and rendering | MIT | swift-nio (Apache-2.0), swift-nio-ssl (Apache-2.0; vendors BoringSSL under a combined ISC + OpenSSL license), swift-nio-transport-services (Apache-2.0), attaswift/BigInt (MIT) |
| SwiftTerm (`migueldeicaza/SwiftTerm`) | Terminal emulation | MIT | No runtime dependencies on Apple platforms. swift-argument-parser and swift-docc-plugin are tooling only. |
| Citadel (`orlandos-nl/citadel`) | High-level SSH/SFTP | MIT | swift-nio-ssh **fork** `Wellz26/swift-nio-ssh` (Apache-2.0), swift-nio (Apache-2.0), swift-crypto (Apache-2.0), swift-log (Apache-2.0), attaswift/BigInt (MIT) |
| swift-nio-ssh (via the Citadel fork) | SSH protocol | Apache-2.0 | |
| Apple system frameworks | Network, Metal, CryptoKit, Security, VideoToolbox, SwiftData | Apple SDK | |

**Supply-chain note:** Citadel resolves swift-nio-ssh from a third-party fork (`Wellz26/swift-nio-ssh`, forked from `Joannis/swift-nio-ssh`) rather than from `apple/swift-nio-ssh`. The license is unchanged (Apache-2.0), but pin exact revisions and review that fork's diffs on every bump.

### 11.3 Fallback and future dependencies (all permissive, subject to the gates noted)

| Library | Role | License | Gate |
|---|---|---|---|
| RoyalVNC fork | VNC fallback | MIT (CryptoSwift, zlib, D3DES: permissive or public domain) | Archived upstream (2026-10-05) |
| libssh2 + OpenSSL 3.x, or SwiftSFTP | SSH/SFTP fallback | BSD-3-Clause / Apache-2.0 | CVE patch burden (§10.3) |
| libghostty / libghostty-spm | Terminal engine (future) | MIT | Audit the bundled third-party libraries and fonts. Never ship Ghostty's GPLv3 shell-integration scripts. |
| swift-mosh | Mosh (future) | MIT | Confirm it isn't derived from GPLv3 Mosh. |
| FreeRDP | RDP (future) | Apache-2.0 core; MPL-2.0 iOS port files | Keep MPL files unmodified or segregated. |

### 11.4 Excluded

| Library | License | Reason |
|---|---|---|
| Traversio | AGPL or a paid commercial license ($1,000) | Not free for closed-source use. |
| LibVNCServer / libvncclient | GPL-2.0 | Its FAQ states that linking makes the program a derivative work. |
| libssh | LGPL-2.1 | Static linking on iOS conflicts with LGPL relinking obligations. |
| Upstream Ghostty shell integration | GPLv3 | Copyleft. |

---

## 12. Testing strategy

| Layer | Approach |
|---|---|
| Unit tests (per package, Swift Testing) | Known-hosts policy, key import/export round-trips, keysym mapping, transfer-queue resume math, framebuffer dirty-rect coalescing, and SwiftData migrations. |
| Protocol contract tests | An in-memory `SSHTransport` fake drives ShellbridgeTerminal and ShellbridgeFiles without a network. |
| Integration matrix (Docker, run on CI and locally) | OpenSSH current and oldest supported; Dropbear; a server limited to CTR/CBC/RSA (to confirm the legacy toggle, the clear failure message and the §6.2.2 mitigation order); a jump-host topology; SFTP with large files and interrupted transfers; TigerVNC, x11vnc and a tight-encoding server; a password-protected VNC server; a no-auth VNC server and a Hextile-only server (rootshell-vnc gap check); a VeNCrypt/TLS server. |
| Manual / device matrix | macOS Screen Sharing (ARD auth, including SRP and the HEVC/DCT encodings) from iPhone, iPad and Mac. Background/foreground reconnect on a real device. Hardware keyboard layouts (US, DE, JIS). |
| Fuzzing | VNC server-message parsing via rootshell-vnc entry points with malformed rectangles and encodings. Terminal feed with random byte streams (in addition to SwiftTerm's own fuzzing). |
| UI tests | Connect flow, TOFU prompt, transfer queue UI, multi-window on macOS and iPad. |
| Performance | Signposts for frame latency (VNC update → present) and terminal throughput (`cat` of a large file). Budgets: 60 fps at 1080p on LAN for VNC; no dropped input during heavy output. |

---

## 13. Risks and open questions

| # | Risk / question | Impact | Mitigation / next step |
|---|---|---|---|
| R1 | **SSH algorithm coverage.** NIOSSH bundles only AES-GCM and Ed25519/ECDSA. Citadel adds opt-in AES-CTR, DH group14 and RSA user auth. ChaCha20 and RSA host keys are undocumented. | Can't connect to some legacy servers or appliances. | M1 spike: run the integration matrix with Citadel's `SSHAlgorithms.all`. If it falls short, implement our own chacha20-poly1305 / aes-ctr transport-protection types. `LibSSH2Transport` (BSD-3-Clause) is the last resort. |
| R2 | **Citadel maintenance.** Releases are active (0.12.0, 0.12.1), but RSA depends on a NIOSSH fork and the project has a small maintainer base. | We might have to fork or maintain it. | Pin a release. Only `ShellbridgeSSH` imports it, so a fork or a switch to libssh2 stays contained. Citadel also depends on a third-party swift-nio-ssh fork (§11.2), so review it on every bump. |
| R3 | **rootshell-vnc maturity and coverage.** The package is young (0.1.x) and built for one app. No-auth, Hextile, RRE and CoRRE are not listed. Its headless API is unverified. | VNC gaps with some servers, or API churn. | M3 spike against the full VNC matrix. Pin 0.1.3 or later. Contribute missing encodings upstream (MIT), or fall back to a RoyalVNC fork behind `VNCEngine`. |
| R3a | **RoyalVNC archived** (2026-10-05). | No upstream fixes if we fall back to it. | Fallback only. Any fork would be maintained in-house. |
| R4 | **iOS backgrounding.** Sessions drop in the background. | User frustration. | Fast reconnect, tmux guidance, clear UI (§8). Mosh is a later option. |
| R5 | **`BGContinuedProcessingTask` availability and behavior** for SFTP. | Long transfers interrupted on iOS. | Verify in M2. Fall back to checkpoint and resume. |
| R6 | **Export compliance.** `ITSAppUsesNonExemptEncryption` is currently `false`. | Submission or legal issue. | Get a determination before the first TestFlight build (§2). |
| R7 | **Trademark.** "Shellbridge" is not yet cleared. | Rejection or forced rename. | Run a trademark search and confirm App Store name availability before any public release. Keep the bundle ID and module names (`Shellbridge*`) independent of the brand. |
| R8 | **License compliance.** A transitive dependency could introduce a non-permissive license. | Forced removal or legal exposure. | CI license gate (§11.1). Audit libghostty and swift-mosh before adoption. |
| Q1 | Agent forwarding, FIDO2 / `sk-ecdsa` keys, certificates (`*-cert-v01`). | Feature gaps for advanced users. | Post-v1. Check NIOSSH and Citadel support for each. |
| Q2 | Monetization model (one-time vs subscription). | Affects whether CloudKit sync is gated. | Product decision; no architectural impact. |
| Q3 | Raising the targets to iOS 18 / macOS 15 drops older devices. | Smaller addressable base. | Accepted for v1. iOS 18 / macOS 15 already have broad adoption, and rootshell-vnc requires them. |

---

## 14. Phased roadmap

| Milestone | Scope | Exit criteria |
|---|---|---|
| **M0: Baseline** | The §2 project changes. `Packages/` skeleton with empty packages wired into `project.yml`. SwiftData schema v1. Host list UI. Test targets. CI build for both platforms. | Both schemes build and test green. The sandboxed macOS build can open an outbound socket. |
| **M1: SSH terminal** | ShellbridgeSecurity (Keychain, Secure Enclave, known hosts), ShellbridgeSSH (`CitadelTransport`), ShellbridgeTerminal (with the SwiftTerm Metal renderer evaluated). Jump hosts. Local and remote forwards. Reconnect. Legacy-algorithm toggle. **R1 spike** (Citadel opt-in algorithms, then the custom-cipher decision). CI license gate in place. | Connects to the full OpenSSH matrix. TOFU flow complete. Secure Enclave key deploy and login works end to end. |
| **M2: SFTP** | ShellbridgeFiles browser, transfer queue, resume, drag and drop, background transfer strategy. | A 5 GB transfer survives interruption and resumes, verified by hash. |
| **M3: VNC** | The `VNCEngine` protocol plus `RootshellVNCEngine`, the renderer decision (§6.1), input mapping, clipboard, ARD/SRP auth. **R3 spike first.** | Meets the 60 fps LAN budget. Works against macOS Screen Sharing, TigerVNC and x11vnc. |
| **M4: Polish and sync** | CloudKit profile sync, themes, recordings, acknowledgements screen, accessibility pass, File Provider extension (stretch). | App Store submission ready. |
| **Future** | RDP (`ShellbridgeRDP` on FreeRDP), Mosh (`ShellbridgeMosh` on swift-mosh), SOCKS dynamic forwarding, agent forwarding, libghostty terminal engine. | — |

---

## Appendix A: Verification notes

Library claims were checked on 2026-12-04 against current library documentation (Context7) and the projects' GitHub and web pages, unless marked otherwise:

- **swift-nio-ssh:**
  - AES-GCM-only bundled transport protection, pluggable `transportProtectionSchemes`
  - Ed25519/ECDSA keys, Secure Enclave P-256 initializer
  - direct and reverse TCP forwarding
  - 0.15.3 release notes (no new algorithms)
- **Citadel:**
  - `jump(to:)`, `openSFTP()`, `SSHHostKeyValidator.custom`, `SSHAuthenticationMethod.custom` / `.rsa` / `.ed25519` / `.p256`
  - opt-in AES-CTR and DH group14 (`SSHAlgorithms.all`)
  - releases 0.12.0 and 0.12.1 (the release page shows dates without a year)
  - RSA via a NIOSSH fork
- **RoyalVNC:** archived 2026-10-05 (repository banner); MIT.
- **rootshell-vnc:** MIT; iOS 18 / macOS 15; security types, encodings, dependencies and rendering targets as listed in its README; tags 0.1.2–0.1.3.
- **Traversio:** AGPL / $1,000 commercial license (traversio.org). Excluded.
- **Licenses (2026-12-04):**
  - rootshell-vnc `Package.swift` dependencies and attaswift/BigInt (MIT)
  - Citadel `Package.swift` (the Wellz26 swift-nio-ssh fork, Apache-2.0)
  - SwiftTerm `Package.swift`
  - the swift-nio-ssl NOTICE (BoringSSL, ISC + OpenSSL)
  - libghostty-spm notices (MIT; GPLv3 shell integration not shipped)
  - swift-mosh (MIT)
- **LibVNCServer:** GPL-2.0 and its linking FAQ.
- **SwiftTerm:**
  - `TerminalViewDelegate` and the swift-nio-ssh wiring pattern (docs)
  - v1.15.0 (Swift Package Index build, July 2026)
  - optional Metal renderer (README)
- **libghostty-spm, swift-mosh:** platform minimums and licenses from their package pages.

**Not verified:**
- rootshell-vnc's headless API and commit activity
- the swift-mosh provenance relative to GPLv3 Mosh
- the licenses of Ghostty's bundled libraries and fonts
- the full BoringSSL LICENSE text
- the licenses of swift-log and swift-crypto, which are Apache-2.0 per Apple's published repositories but weren't re-read here
- libssh2's exact algorithm list for the pinned version
- SwiftSFTP's benchmark claims, which are its own
- the libssh2 2026 CVE batch, carried over from the research notes
- `BGContinuedProcessingTask` details
