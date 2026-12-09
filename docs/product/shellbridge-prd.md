# Shellbridge: Product Requirements Document

| | |
|---|---|
| **Status** | Draft v0.1, for review |
| **Date** | 2026-12-05 |
| **Owner** | Product |
| **Engineering reference** | [Architectural specification](../architecture/shellbridge-spec.md) (v0.2) |
| **Platforms** | iPhone and iPad (iOS/iPadOS 18+), Mac (macOS 15+) |

---

## 1. Summary

Shellbridge is one native app for reaching remote machines from iPhone, iPad and Mac. It combines three tools that people usually buy and configure separately:

- an **SSH terminal**
- an **SFTP file manager**
- a **VNC remote desktop**

Saved hosts and preferences sync across the user's devices. Secrets stay in the Keychain, and SSH keys are generated in the Secure Enclave.

The product promise is: **"Every machine you manage, one tap away, on every Apple device you own. Secure by default, and nothing collected."**

---

## 2. Problem

People who look after servers, home labs and Macs from Apple devices today:

1. **Juggle several apps.** They typically use one app for SSH, another for files and a third for screen sharing. Each has its own host list, credentials and settings, and none of them talk to each other.
2. **Make weak security trade-offs.** Many clients encourage pasting private keys or saving passwords in plain app storage. Many make it easy to click through a changed host key, which is exactly what a man-in-the-middle attack looks like.
3. **Get a poor experience on iPhone and iPad.** Sessions drop when the app is backgrounded. Hardware keyboards and trackpads are half-supported. Remote desktops are sluggish.
4. **Pay with their data.** Many clients carry analytics or account requirements that this audience distrusts.

---

## 3. Target users

| Persona | Description | Primary jobs | Key needs |
|---|---|---|---|
| **P1: Ops engineer / SRE** (primary) | Manages Linux fleets and is on call. Uses a Mac at work and an iPhone or iPad away from the desk. | Respond to an incident from a phone; run commands through a bastion; pull logs. | Fast connect, jump hosts, keys they trust, reliable reconnect, tmux. |
| **P2: Developer** | Works on remote dev boxes, cloud VMs and Raspberry Pis. | Edit and run code remotely, move files, forward a port to test a web app. | Good terminal rendering, port forwarding, drag-and-drop files. |
| **P3: Home-lab / prosumer** | Runs a NAS, a home server and a family Mac. | Check the NAS, fix a parent's Mac via Screen Sharing, copy media. | Easy setup, VNC/Screen Sharing that "just works", file transfer. |
| **P4: Mac IT admin / helpdesk** (secondary) | Supports a small fleet of Macs. | Remote into Macs, run scripts, push files. | Apple Remote Desktop authentication, VNC quality, multiple windows. |

**Not targeted in v1:** Windows-desktop-centric admins who need RDP, enterprises that need centrally managed vaults or SSO, and serial or console users.

---

## 4. Goals and non-goals

### 4.1 Product goals (v1)

| # | Goal | How we'll know |
|---|---|---|
| G1 | Replace a separate SSH, SFTP and VNC app for our personas | ≥40% of weekly active users use 2+ of the three protocols within 30 days of install. |
| G2 | Be **secure by default** without friction | ≥60% of new SSH hosts use a Secure Enclave or imported key rather than a password. Zero "connect anyway" paths on host-key mismatch. |
| G3 | Be **reliable on iPhone and iPad** | ≥95% of foreground returns to a dropped SSH session reconnect automatically within 5 s, on a measured test matrix. |
| G4 | Feel **native and fast** | Cold launch to connected shell in ≤3 s on LAN. VNC at 60 fps at 1080p on LAN. No dropped keystrokes under heavy output. |
| G5 | Earn trust | "Data Not Collected" privacy label. App Store rating ≥4.6. |

> **Measurement note.** The app collects no analytics (§8.3), so G1–G3 cannot be measured from telemetry. They will be measured through:
> - **opt-in TestFlight feedback and surveys**
> - **App Store Connect's aggregate, privacy-preserving metrics**: installs, retention and crashes from users who share with developers
> - **our own lab test matrix**
>
> Any proposal to add in-app analytics is out of scope and would need a separate privacy review.

### 4.2 Non-goals (v1)

- RDP. It is planned as a post-v1 extension, and the architecture already allows for it.
- Mosh, telnet, serial and X11 forwarding.
- Team sharing, shared vaults, SSO, or an account/login system.
- Cloud relay, NAT traversal or a hosted service of any kind.
- Android, Windows, Linux or web clients.
- Running a local shell on iOS.

---

## 5. Scope and requirements

Priorities: **P0** = must ship in v1. **P1** = should ship in v1 and can slip to v1.x if it's at risk. **P2** = later.

### 5.1 Hosts and organization

| ID | Requirement | Priority |
|---|---|---|
| H-1 | Create, edit, duplicate and delete a **host profile**: name, address, port, username, protocol(s), credential, and notes. | P0 |
| H-2 | One profile can enable **SSH, SFTP and VNC together**. The user opens any of them from the host. | P0 |
| H-3 | Groups/folders, tags, search and favorites in a sidebar host list. | P0 |
| H-4 | Import hosts from `~/.ssh/config` (Mac; the user selects the file). Support `Host`, `HostName`, `User`, `Port`, `IdentityFile` and `ProxyJump`. | P1 |
| H-5 | **iCloud sync** of profiles across the user's devices. Opt-in, and secrets are never included (see §5.5). | P1 |
| H-6 | Recently used hosts, and a quick-connect bar ("user@host:port"). | P0 |
| H-7 | Export and import profiles as a file, without secrets. | P2 |

### 5.2 SSH terminal

| ID | Requirement | Priority |
|---|---|---|
| S-1 | Interactive shell with full xterm-256color emulation, Unicode/emoji, mouse reporting and bracketed paste. | P0 |
| S-2 | Multiple concurrent sessions: tabs on Mac, multiple windows on iPad, and a session switcher on iPhone. | P0 |
| S-3 | Authentication by public key (Secure Enclave, Ed25519, ECDSA or RSA), keyboard-interactive (2FA/OTP prompts) and password. | P0 |
| S-4 | **Host-key verification**. First connect shows the fingerprint and needs explicit trust. A changed key **blocks** the connection, and the user must deliberately replace the key. | P0 |
| S-5 | **Jump hosts** (ProxyJump), including chains. | P0 |
| S-6 | Local (`-L`) and remote (`-R`) port forwarding per profile, with a visible list of active forwards. | P1 |
| S-7 | iOS keyboard accessory row with Esc, Ctrl, Alt, Tab, arrows and function keys. Full hardware-keyboard support, including modifiers. On Mac, Option-as-Meta. | P0 |
| S-8 | Themes, font choice, font size and scrollback size. | P0 |
| S-9 | **Auto-reconnect** on return to the app or after a network change, with a visible "reconnected" marker. An optional startup command per host, for example `tmux new -A -s main`. | P0 |
| S-10 | A "legacy compatibility" switch per host that enables older algorithms. Negotiation failures name what the server offered. | P1 |
| S-11 | A confirmation before pasting multiple lines. | P0 |
| S-12 | Snippets: saved commands sent to the session with one tap. | P1 |
| S-13 | Session recording in asciinema `.cast` format, stored on the device only. | P2 |
| S-14 | Dynamic (SOCKS) forwarding, agent forwarding, FIDO2 security keys and SSH certificates. | P2 |

### 5.3 SFTP file manager

| ID | Requirement | Priority |
|---|---|---|
| F-1 | Browse remote directories: list, sort, filter, show/hide dotfiles, follow symlinks. | P0 |
| F-2 | Upload and download files and folders, with a **transfer queue** that shows progress, speed and ETA. | P0 |
| F-3 | **Resume** interrupted transfers and verify by size, with an optional hash check. | P0 |
| F-4 | Create folders, rename, delete (with confirmation), and change permissions. | P0 |
| F-5 | **Drag and drop** between Finder or the Files app and the remote browser (Mac and iPad). | P0 |
| F-6 | A conflict prompt: overwrite, skip, keep both, or newer wins, with an "apply to all" option. | P0 |
| F-7 | Open a remote file in a local app, then re-upload it on save with a conflict check. | P1 |
| F-8 | "Open terminal here" and "Browse files here" links between the SSH session and SFTP. | P1 |
| F-9 | iOS: transfers continue briefly when the app is backgrounded, then pause and resume when the user returns. Where the OS allows it, long transfers run as a system-visible background task. | P1 |
| F-10 | Saved hosts appear in Files.app and Finder (File Provider). | P2 |

### 5.4 VNC remote desktop

| ID | Requirement | Priority |
|---|---|---|
| V-1 | Connect to standard VNC servers (TigerVNC, x11vnc and similar) with VNC password authentication. | P0 |
| V-2 | Connect to **macOS Screen Sharing** with Apple Remote Desktop authentication, using a Mac username and password. | P0 |
| V-3 | Smooth, GPU-rendered display with fit, fill and 1:1 scaling, pinch-to-zoom and pan. | P0 |
| V-4 | Touch input with a **trackpad mode** (relative cursor) and a **direct mode** (tap where you want). Two-finger tap right-clicks; two-finger pan scrolls. | P0 |
| V-5 | Full pointer, trackpad and hardware-keyboard support on iPad and Mac, plus special keys (Ctrl-Alt-Del, ⌘ mapping). | P0 |
| V-6 | Two-way text clipboard sync, which can be turned off per host. | P0 |
| V-7 | Follow remote resolution changes, and offer "resize remote to fit window" where the server supports it. | P1 |
| V-8 | Encrypted VNC (VeNCrypt/TLS) servers. | P1 |
| V-9 | VNC tunnelled through SSH, using a profile's SSH settings for an "over SSH" connection. *(Not yet designed in the architecture spec. It needs an SSH local forward feeding the VNC engine; see Q-5.)* | P1 |
| V-10 | Multi-monitor selection, and file transfer over VNC. | P2 |

### 5.5 Security, credentials and privacy

| ID | Requirement | Priority |
|---|---|---|
| C-1 | **Generate SSH keys in the Secure Enclave** (non-exportable). Make that the default for new keys, and help the user install the public key: copy it, share it, or append it to `authorized_keys` on a connected host. | P0 |
| C-2 | Import existing private keys (OpenSSH/PEM, passphrase-protected). They are stored only in the Keychain. | P0 |
| C-3 | An optional Face ID / Touch ID requirement per key, plus an optional app lock. | P0 |
| C-4 | Passwords are saved only when the user opts in, and only in the Keychain. Per-item iCloud Keychain sync is opt-in. | P0 |
| C-5 | Known hosts sync across devices only by opt-in. A synced key that is new or changed must be confirmed on each device. | P1 |
| C-6 | **No analytics, ads, tracking or third-party SDKs that phone home.** The only network traffic goes to hosts the user configured, plus Apple services the user turns on (iCloud). | P0 |
| C-7 | An in-app Acknowledgements screen covering every open-source license. | P0 |

### 5.6 Platform experience

| ID | Requirement | Priority |
|---|---|---|
| X-1 | **Mac:** multiple windows and tabs, menu bar commands with keyboard shortcuts, sandboxed Mac App Store build. | P0 |
| X-2 | **iPad:** multiple windows, Stage Manager, pointer and keyboard shortcuts, split view with the Files app. | P0 |
| X-3 | **iPhone:** one-handed host list, fast session switching, landscape terminal. | P0 |
| X-4 | **Accessibility:** VoiceOver labels on every control, Dynamic Type in all non-terminal UI, the terminal honors the font-size setting, and Reduce Motion is respected. | P0 |
| X-5 | Localization infrastructure (string catalogs). v1 ships in English. | P0 |
| X-6 | Shortcuts / App Intents: "Connect to host" and "Run snippet on host". | P2 |

---

## 6. Key user flows

### 6.1 First run to first SSH session (P1/P2 persona), target ≤2 minutes
1. Open the app. A brief welcome screen states the no-data-collected promise and has no sign-up.
2. Tap **Add Host**. Enter the address and username. The protocol defaults to SSH.
3. Choose **Create a secure key**. The app generates a Secure Enclave key, and the user picks one of three ways to install the public key:
   - copy it
   - share it
   - sign in once with a password so the app adds the key automatically
4. On first connect, the app shows the host fingerprint. The user taps **Trust**.
5. The shell opens. Next time, the session opens with one tap and Face ID.

### 6.2 Incident response from iPhone (P1)
1. Get paged, open the app, and tap the favorite host.
2. The app connects through a bastion jump host.
3. The startup command attaches to tmux.
4. The user runs commands using the accessory row and snippets.
5. If the user switches to Slack and comes back, the session reconnects and reattaches automatically.

### 6.3 Fix a family member's Mac (P3)
1. Add the host with VNC enabled, using the Mac's address (Screen Sharing must be on in System Settings → General → Sharing).
2. Connect. ARD authentication uses the Mac's username and password.
3. Use trackpad mode to navigate, with pinch-to-zoom for detail.
4. Copy a fix from the local clipboard into the remote Mac.

### 6.4 Move files (P2/P3)
1. Open the host and switch to the **Files** tab.
2. Drag a folder in from Finder or the Files app. The queue shows progress.
3. If Wi-Fi drops mid-transfer, the transfer resumes where it left off when the network comes back.

---

## 7. Competitive landscape (qualitative)

| Category | Examples | Where Shellbridge differs |
|---|---|---|
| SSH-focused clients | Termius, Blink Shell, Prompt, Secure ShellFish, La Terminal | Adds VNC and Screen Sharing in the same app and host list; no account required; no data collected. |
| VNC / remote-desktop clients | Screens, Jump Desktop, RealVNC Viewer | Adds a first-class terminal and SFTP. |
| All-in-one admin suites | Royal TSX / Royal TSi | Native SwiftUI on every Apple platform, a security-first default flow, and a lighter, focused feature set. |

Feature-by-feature comparisons and pricing research are a follow-up item (Q-3). This table is positioning only.

---

## 8. Non-functional requirements

### 8.1 Performance
- Cold launch to host list: ≤1 s on a supported device.
- Connect to an interactive shell: ≤3 s on LAN with key auth. Reconnect after foregrounding: ≤5 s.
- Terminal: no dropped input during heavy output (`cat` of a 100 MB file). Scrolling at 60 fps or more.
- VNC: 60 fps at 1080p on LAN. Input-to-pixel latency comparable to Apple's own Screen Sharing (benchmarked in M3).
- SFTP: throughput within 80% of macOS `sftp` command-line throughput on the same network (benchmarked in M2).

### 8.2 Reliability
- Crash-free sessions ≥99.5%, measured through App Store Connect.
- No credential loss across app updates or iCloud sync.

### 8.3 Security and privacy
- Requirements C-1 to C-7.
- Threat model and controls as described in architecture spec §10.
- Every dependency is free and permissively licensed (architecture spec §11), and a CI check enforces this.
- Privacy label: **Data Not Collected**.

### 8.4 Compatibility
- **Minimum OS:** iOS/iPadOS 18, macOS 15. This floor is forced by the VNC engine; see spec §2.
- **SSH:** OpenSSH from modern versions down to the oldest version in our test matrix (to be set in M1), plus Dropbear. Legacy servers are reachable through the legacy-compatibility switch (S-10).
- **VNC:** macOS Screen Sharing, TigerVNC, x11vnc, and VeNCrypt servers (P1).

---

## 9. Release plan

The plan follows the architecture milestones.

| Release | Contents | Gate to ship |
|---|---|---|
| **Internal alpha (M0–M1)** | Hosts (H-1–3, H-6), SSH terminal P0s, Secure Enclave keys, TOFU. | Engineering exit criteria met; dogfooded daily by the team for 2 weeks. |
| **TestFlight beta 1 (M2)** | Adds SFTP P0s and the remaining SSH features (jump hosts, reconnect). | ≤1 known P0 bug; transfer-resume test passes. |
| **TestFlight beta 2 (M3)** | Adds VNC P0s, including macOS Screen Sharing. | 60 fps LAN budget met; works against the VNC matrix. |
| **v1.0 App Store (M4)** | All P0s, plus every P1 that is ready: iCloud sync, forwards, snippets, VNC over SSH. | Accessibility audit passed; export compliance answered; product name cleared (R-1). |
| **v1.x** | P1s that slipped, File Provider, Shortcuts. | — |
| **v2 candidates** | RDP, Mosh, agent forwarding, FIDO2 keys, team features. | Driven by beta feedback. |

---

## 10. Business model (open)

The pricing decision is open (Q-1). The options are:

- a one-time purchase
- a subscription
- a free tier with a one-time or subscription "Pro" unlock

Pro could cover, for example, iCloud sync, VNC, or unlimited hosts.

**Constraints that apply to every option:**
- No account system.
- No ads.
- No data collection.
- Purchases go through StoreKit.

If sync is put behind payment, it changes only the UI; the architecture is unaffected.

---

## 11. Risks

| # | Risk | Impact | Mitigation | Owner |
|---|---|---|---|---|
| R-1 | **Product name.** The name "Shellbridge" has not been cleared for trademark or App Store availability, and a forced rename may follow later. | High: launch blocker. | Clear the name before public beta. Code and bundle IDs are already name-neutral. | Product / Legal |
| R-2 | **Older servers fail to connect.** The SSH stack is modern-first. | Medium: support load and bad reviews. | Legacy switch (S-10), clear error messages, test matrix, fallback transport plan (spec §6.2). | Eng |
| R-3 | **VNC engine maturity.** The library is young; gaps include no-auth and Hextile. | Medium: some VNC servers won't work. | M3 spike first, contribute fixes upstream, fallback engine (spec §6.1). | Eng |
| R-4 | **iOS backgrounding** drops sessions. | Medium: perceived unreliability. | Fast auto-reconnect, a tmux startup command, honest UI copy. Mosh in v2. | Eng / Design |
| R-5 | **Export compliance** for the encryption in the app. | Medium: submission delay. | Get the determination before the first TestFlight build. | Legal |
| R-6 | **No analytics** makes the goals hard to measure. | Low: slower learning. | TestFlight surveys, App Store Connect metrics, lab benchmarks (§4.1). | Product |
| R-7 | **Raising the minimum OS to 18/15** shrinks the addressable base. | Low. | Accepted for v1; revisit if beta feedback shows demand. | Product |

---

## 12. Open questions

| # | Question | Needed by |
|---|---|---|
| Q-1 | What pricing model, and which features (if any) are Pro? | TestFlight beta 2 |
| Q-2 | Final product name and App Store positioning. | Public beta |
| Q-3 | A detailed competitive feature and pricing analysis. | Before Q-1 is decided |
| Q-4 | Which is the oldest SSH server version we commit to supporting? | M1 spike |
| Q-5 | Do we ship VNC over SSH (V-9) in v1.0 or v1.x? | M3 |
| Q-6 | Support channel (email, GitHub issues, forum), given that there are no accounts. | v1.0 |

---

## 13. Appendix: traceability to the architecture spec

| PRD area | Spec sections |
|---|---|
| Hosts and sync (§5.1) | §3.1 ShellbridgeCore, §7 |
| SSH (§5.2) | §6.2, §8 |
| SFTP (§5.3) | §6.3, §8 |
| VNC (§5.4) | §6.1 |
| Security and privacy (§5.5) | §6.2.3–6.2.4, §7, §10, §11 |
| Platforms (§5.6) | §2, §9 |
| Release plan (§9) | §14 |
| Risks (§11) | §13 |
