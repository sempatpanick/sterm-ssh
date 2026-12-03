# STerm SSH — Mobile Architecture & Implementation Plan (Android & iOS)

> [!IMPORTANT]
> **Chosen Stack (Option 1)**: **Flutter (Dart)** using **Feature-First Clean Architecture** + **`flutter_rust_bridge` (v2)** + existing **pure-Rust `core-*` crates** (`core-crypto`, `core-vault`, `core-ssh`, `core-sftp`, `core-sync`).
>
> This keeps 100% of cryptography, vault storage, SSH/ProxyJump, SFTP, and zero-knowledge sync in the shared Rust workspace while shipping one native-speed mobile UI for both Android and iOS—without introducing Node.js, React, or Tauri.

---

## 1. High-Level System Architecture

The mobile client shares the exact same Rust engine as the desktop GPUI client (`crates/sterm-gpui`) through a thin, coarse-grained FFI facade crate (`crates/core-mobile-ffi`). Inside Flutter (`mobile/`), strict **Clean Architecture** boundaries isolate the generated FFI bindings and OS plugins (`data` layer) from business rules (`domain` layer) and UI (`presentation` layer).

```mermaid
flowchart TB
    subgraph Mobile["Flutter Mobile App (mobile/)"]
        direction TB
        P["Presentation Layer\n(Pages, Widgets, xterm3, Riverpod Controllers)"]
        D["Domain Layer (Pure Dart)\n(Entities, Failures, Repository Interfaces, Use Cases)"]
        DA["Data Layer\n(Repository Impls, DTO Mappers, Platform & FFI DataSources)"]
        P --> D
        DA --> D
    end

    subgraph Platform["Native Mobile Services"]
        KS["iOS Keychain / Android Keystore\n(flutter_secure_storage)"]
        BIO["Face ID / BiometricPrompt\n(local_auth)"]
        FG["Android Foreground Service\n(flutter_foreground_task)"]
    end

    subgraph Bridge["FFI Boundary"]
        FRB["flutter_rust_bridge v2\n(Async Tokio + StreamSink)"]
        FFI["crates/core-mobile-ffi\n(cdylib / staticlib facade)"]
    end

    subgraph RustCore["Shared Rust Core Workspace"]
        CRYPTO["core-crypto"]
        VAULT["core-vault (SQLite)"]
        SSH["core-ssh (russh)"]
        SFTP["core-sftp (russh-sftp)"]
        SYNC["core-sync (reqwest + rustls)"]
    end

    DA --> KS
    DA --> BIO
    DA --> FG
    DA --> FRB
    FRB --> FFI
    FFI --> CRYPTO
    FFI --> VAULT
    FFI --> SSH
    FFI --> SFTP
    FFI --> SYNC
```

### Architectural Guardrails (Inherited from Desktop Audit)

To avoid repeating issues documented in [flow-and-feature-audit.md](./flow-and-feature-audit.md), the mobile architecture enforces these invariants from day one:

1. **Local-first onboarding**: Creating and unlocking an offline vault must work with zero network access; upgrading an offline vault to a sync account must never wipe local hosts or keys.
2. **Lossless cross-device models**: Every Dart mapper (`data/mappers/`) must round-trip all `HostRecord`, `GroupRecord`, `CredentialRecord`, `CommandRecord`, and `KnownHostRecord` fields (`tags`, `terminal_theme`, `startup_command`, `notes`, jump chains) so mobile edits never erase desktop fields during sync.
3. **FIFO challenge queues**: `HostKeyChallenge` (including `expected_fingerprint` on MITM mismatch) and multi-prompt `KeyboardInteractiveChallenge` (PAM/2FA/TOTP) must be queued FIFO per session—never overwritten in a single global slot.
4. **Transport ref-counting**: Closing a Terminal tab must not terminate an SFTP session sharing the same underlying SSH transport, and vice versa.
5. **Raw byte streaming to terminal**: Pipe raw `Vec<u8>` output from `core-ssh` over a `flutter_rust_bridge` stream directly into `xterm3`'s `Terminal.write()` rather than serializing a 2D cell grid across FFI.

---

## 2. Repository & Flutter Clean Architecture Layout

### Workspace Layout

```text
sterm/
├── Cargo.toml                           # Add "crates/core-mobile-ffi" to workspace members
├── crates/
│   ├── core-crypto/                     # Feature-gate `keyring`, introduce SecretStore trait
│   ├── core-vault/                      # Accept injected SecretStore + direct unlock_with_vault_key
│   ├── core-ssh/                        # Gate desktop OS SSH agent sockets on non-mobile targets
│   ├── core-sftp/                       # Accept injected mobile local_root instead of dirs::home_dir
│   ├── core-sync/                       # Allow custom device_label override for mobile devices
│   ├── core-mobile-ffi/                 # NEW: Coarse-grained async/stream FFI facade
│   └── sterm-gpui/                      # Desktop client (unchanged)
└── mobile/                              # NEW: Flutter Android & iOS client
    ├── pubspec.yaml
    ├── flutter_rust_bridge.yaml
    ├── rust_builder/                    # Cargokit build integration (Gradle + Xcode)
    ├── android/                         # NDK config, Foreground Service, Biometric permissions
    ├── ios/                             # Face ID Info.plist, Keychain entitlements, Runner
    ├── test/                            # Mirror of lib/ (domain unit, data mapper, widget tests)
    └── lib/
        ├── main.dart
        ├── app.dart                     # ToastificationWrapper, MaterialApp.router, dual themes, lifecycle observer
        ├── src/rust/                    # Auto-generated FRB Dart bindings (never imported by domain/presentation)
        ├── core/
        │   ├── di/                      # Riverpod dependency wiring (providers.dart)
        │   ├── error/                   # Sealed AppFailure hierarchy & Result<T> typedef
        │   ├── feedback/                # AppToastService (wraps toastification, top-anchored queue)
        │   ├── router/                  # go_router routes + vault lock redirect guard
        │   ├── theme/                   # Dual ThemeData: Obsidian Terminal (dark) & SSH Admin Studio (light)
        │   ├── platform/                # SecureKeyStore, BiometricAuth, ForegroundKeepAlive abstractions
        │   ├── widgets/                 # Shared UI primitives (destructive_confirm_dialog.dart, privacy shield)
        │   └── utils/                   # Byte/ANSI helpers, formatting, validators
        └── features/
            ├── vault/                   # Vault init, lock/unlock, biometrics, auto-lock, backup
            ├── hosts/                   # Hosts dashboard, add/edit host, hop tracer diagnostics
            ├── terminal/                # Multi-tab SSH sessions, xterm3, extra-keys bar, command palette, challenges
            ├── sftp/                    # Remote file manager, transfer queue, file compare/diff, inline editor
            ├── tunnels/                 # Local (-L), Remote (-R), Dynamic SOCKS5 (-D) tunnels & creation sheet
            ├── keys/                    # Credentials keychain, keypair generator, known hosts manager
            ├── snippets/                # Saved command snippets sheet + one-tap terminal injection
            ├── sync/                    # Account & device E2EE sync sheet, sync-server URL, peer devices
            └── settings/                # Theme toggle (Obsidian Dark / Studio Light), terminal font, preferences
```

### Strict Clean Architecture Feature Structure

Every folder under `mobile/lib/features/<feature>/` follows the exact same 3-layer separation:

```text
features/terminal/
├── domain/                                       # PURE DART — zero Flutter, zero FRB, zero plugin imports
│   ├── entities/
│   │   ├── ssh_session.dart                      # SessionId, HostId, ConnectionStage, SessionStatus
│   │   ├── terminal_event.dart                   # Sealed: OutputChunk, StageChanged, HostKeyPrompt, KbiPrompt, Closed, Failed
│   │   ├── host_key_challenge.dart               # Fingerprint, algorithm, status (Unknown | Mismatch(expected))
│   │   └── kbi_challenge.dart                    # Multi-prompt PAM/2FA challenge entity
│   ├── repositories/
│   │   └── ssh_repository.dart                   # Abstract contract for SSH transport & challenges
│   └── usecases/
│       ├── connect_host_session.dart             # Starts session + ensures Android foreground service
│       ├── send_terminal_bytes.dart              # Encodes/sends user input or extra-key sequences
│       ├── resize_terminal.dart                  # Propagates cols/rows changes on rotation/keyboard toggle
│       ├── resolve_host_key_challenge.dart       # Accepts/rejects fingerprint and persists trust
│       ├── resolve_kbi_challenge.dart            # Submits multi-prompt 2FA answers
│       └── disconnect_session.dart               # Closes session + releases ref-count/foreground service
├── data/                                         # IMPLEMENTS domain contracts; isolates FRB & plugins
│   ├── datasources/
│   │   └── ssh_rust_datasource.dart              # Calls generated src/rust/api/ssh.dart
│   ├── mappers/
│   │   └── ssh_event_mapper.dart                 # Converts FRB DTOs <-> Domain Entities
│   └── repositories/
│       └── rust_ssh_repository.dart              # Implements SshRepository; maps Rust errors -> AppFailure
└── presentation/                                 # FLUTTER UI — depends ONLY on domain + Riverpod
    ├── controllers/
    │   ├── terminal_sessions_controller.dart     # Manages multi-tab sessions & xterm3 Terminal instances
    │   ├── challenge_queue_controller.dart       # FIFO queue for HostKey & KBI prompts
    │   └── extra_keys_controller.dart            # Sticky Ctrl/Alt modifier state
    ├── pages/
    │   └── terminal_workspace_page.dart          # Tab strip + TerminalView + docked Extra-Keys bar
    └── widgets/
        ├── extra_keys_bar.dart                   # Esc, Tab, Ctrl, Alt, arrows, symbols, Snippets trigger
        ├── host_key_verify_sheet.dart            # TOFU / MITM warning bottom sheet
        └── kbi_prompt_sheet.dart                 # Multi-prompt PAM/2FA bottom sheet
```

### Dependency Rules (Enforced in Code Reviews & Lint)

| Layer | Allowed Imports | Forbidden Imports |
|---|---|---|
| `domain/` | Dart SDK, `core/error/`, other feature `domain/entities/` | `package:flutter/*`, `src/rust/*`, `data/*`, `presentation/*`, plugins |
| `data/` | `domain/`, `core/`, `src/rust/*`, platform plugins | `presentation/*`, `package:flutter/material.dart` |
| `presentation/` | `domain/`, `core/theme/`, `core/router/`, `core/di/`, Flutter/Riverpod/`xterm3` | `data/*`, `src/rust/*` |

> [!TIP]
> Because `domain/` has zero Flutter or FFI dependencies, all vault unlock rules, challenge queueing, extra-key control-character encoding (`Ctrl+C` → `0x03`), and SFTP transfer state machines can be unit-tested in milliseconds via `flutter test` without compiling Rust or booting an emulator.

---

## 3. Core Layer Contracts (Domain & Platform)

### Sealed Error & Result Model (`mobile/lib/core/error/`)

All use cases return `Result<T>` (e.g., sealed `Success<T>` / `Failure<T>` or `fpdart`/`Either`) wrapping a typed `AppFailure` mapped from Rust's `VaultError`, `SshError`, `SftpError`, `SyncError`, and `CryptoError`:

- `VaultLockedFailure` / `InvalidMasterPasswordFailure` / `VaultNotInitializedFailure`
- `SshConnectionFailure(stage, endpoint, redactedReport)` — preserves `SshError::redacted_report()` from [crates/core-ssh/src/lib.rs](../crates/core-ssh/src/lib.rs)
- `SshAuthFailure` / `HostKeyRejectedFailure`
- `SftpTransferFailure` / `SftpCancelledFailure` / `SftpFileTooLargeFailure`
- `SyncNetworkFailure` / `SyncAuthFailure` / `SyncConflictFailure`
- `BiometricUnavailableFailure` / `BiometricCancelledFailure`

### Platform Abstractions (`mobile/lib/core/platform/`)

Defined as interfaces in `core/platform/` and implemented in `data/`:

1. **`SecureKeyStore`** (`flutter_secure_storage ^11.0.0`):
   - Stores/reads/deletes the base64 `vault_key` and `sync_refresh_token` in iOS Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) and Android Keystore (v11 native **RSA-OAEP + AES-GCM** cipher storage with `AndroidOptions.biometric()`, replacing the deprecated Jetpack `EncryptedSharedPreferences`).
2. **`BiometricAuthService`** (`local_auth ^3.0.2`):
   - Checks hardware support (`Face ID`, `Touch ID`, `BiometricPrompt`) and gates vault unlock using the v3 top-level API (`persistAcrossBackgrounding: true`).
3. **`BackgroundKeepAliveService`** (`flutter_foreground_task ^11.0.3`):
   - **Android**: Automatically starts a Foreground Service notification (`"STerm SSH — N active sessions"`) whenever `activeSessions + activeTunnels > 0`, and stops it when all sessions/tunnels close.
   - **iOS**: No-op foreground service; pairs with `AppLifecycleState.resumed` detection to check socket liveness and trigger one-tap or auto-reconnect if iOS suspended the background socket.

---

## 4. Phase 1 — Rust Core Preparation (`crates/core-*`)

All five shared crates already use mobile-friendly pure-Rust / bundled dependencies (`russh` with `ring`, `reqwest` with `rustls`, `rusqlite` with `bundled`, `argon2`, `aes-gcm`, `tokio`). Only five small, non-breaking changes are required:

| Crate | File(s) | Required Change | Desktop Impact |
|---|---|---|---|
| `core-crypto` | [Cargo.toml](../crates/core-crypto/Cargo.toml), [keychain.rs](../crates/core-crypto/src/keychain.rs) | Gate `keyring = "4"` behind default feature `desktop-keychain`. Add a `SecretStore` trait (`get`/`set`/`delete`) with `DesktopKeyringStore` default and a mobile/no-op implementation. | None (`desktop-keychain` stays enabled by default for `sterm-gpui`). |
| `core-vault` | [store.rs](../crates/core-vault/src/store.rs) | Allow injecting `Arc<dyn SecretStore>` (defaulting to `DesktopKeyringStore` when `desktop-keychain` is enabled). Add `unlock_with_vault_key(&mut self, key: SecretKey) -> VaultResult<VaultStatus>` and `export_unlocked_vault_key(&self) -> Option<SecretKey>` so mobile biometric unlock uses `flutter_secure_storage`. | None (existing `try_unlock_from_os_keychain()` remains intact). |
| `core-sftp` | [manager.rs](../crates/core-sftp/src/manager.rs) | Replace the 4 `dirs::home_dir()` fallbacks (lines 107, 950, 956, 982) with an injectable `local_root: PathBuf` field on `SftpManager` (defaulting to `dirs::home_dir()` on desktop). | None. |
| `core-ssh` | [manager.rs](../crates/core-ssh/src/manager.rs) | Gate local OS SSH Agent socket/Pageant functions (`AgentClient` / `list_agent_identities` / `SshAuthMethod::SshAgent`) with `#[cfg(not(any(target_os = "ios", target_os = "android")))]`, returning a clear `SshError::Auth` message on mobile. | None. |
| `core-sync` | [protocol.rs](../crates/core-sync/src/protocol.rs), [client.rs](../crates/core-sync/src/client.rs) | Add `SyncClient::with_device_label(label: String)` so mobile passes `"iPhone 16 Pro (ios)"` or `"Pixel 9 (android)"` instead of falling back to empty `HOSTNAME`/`COMPUTERNAME`. | None (desktop keeps existing `device_label()`). |

---

## 5. Phase 2 — Rust Mobile FFI Facade (`crates/core-mobile-ffi`)

`crates/core-mobile-ffi` is a thin adapter crate (`crate-type = ["cdylib", "staticlib"]`) that owns a single `OnceLock<Arc<MobileRuntime>>` holding:

- `tokio::runtime::Runtime` (multi-threaded async runtime; Argon2 KDF runs via `spawn_blocking` so it never stalls the Flutter UI isolate)
- `Mutex<VaultStore>`
- `Arc<SshManager>` & `Arc<SftpManager>`
- `SyncClient`
- `DashMap<String, oneshot::Sender<bool>>` (pending `HostKeyChallenge` prompts)
- `DashMap<String, oneshot::Sender<Option<Vec<String>>>>` (pending `KeyboardInteractiveChallenge` prompts)

### Exposed FRB API Surface

| Module | Functions & Streams |
|---|---|
| `api/app.rs` | `init_mobile_core(app_data_dir, local_sftp_root, device_label)` |
| `api/vault.rs` | `vault_status`, `initialize_vault`, `unlock_with_password`, `unlock_with_vault_key_b64`, `lock_vault`, `change_master_password`, `list_snapshot`, `upsert_host`, `delete_host`, `upsert_group`, `delete_group`, `upsert_credential`, `delete_credential`, `generate_ssh_key`, `upsert_snippet`, `delete_snippet`, `list_known_hosts`, `delete_known_host`, `export_backup`, `import_backup` |
| `api/ssh.rs` | `connect_host(host_id, cols, rows, event_sink: StreamSink<SshSessionEventDto>) -> String`, `send_terminal_input(session_id, bytes)`, `resize_terminal(session_id, cols, rows)`, `disconnect_session(session_id)`, `resolve_host_key(challenge_id, accept)`, `resolve_kbi(challenge_id, answers)`, `start_tunnel`, `stop_tunnel`, `list_tunnels` |
| `api/sftp.rs` | `open_sftp_for_host(host_id)`, `open_sftp_for_session(session_id)`, `close_sftp(sftp_id)`, `list_remote_dir(sftp_id, path)`, `download_file(sftp_id, remote_path, local_path, progress_sink)`, `upload_file(sftp_id, local_path, remote_path, progress_sink)`, `cancel_transfer(transfer_id)`, `read_remote_text`, `write_remote_text`, `mkdir`, `rename`, `delete_entry`, `chmod` |
| `api/sync.rs` | `sync_register`, `sync_login`, `sync_now`, `sync_profile`, `sync_list_peers`, `sync_revoke_peer`, `sync_logout`, `sync_delete_account` |

### `MobileHostKeyVerifier` Bridge

`crates/core-mobile-ffi/src/mobile_verifier.rs` implements `core_ssh::manager::HostKeyVerifier`:

1. `lookup_known_host` queries `VaultStore` directly in Rust.
2. `prompt_user(challenge)` inserts a `oneshot::channel` keyed by `challenge.challenge_id`, emits `SshSessionEventDto::HostKeyPrompt(challenge)` on the session's `StreamSink`, and `await`s the user's decision from Flutter.
3. `prompt_keyboard_interactive(challenge)` follows the same `oneshot` pattern for multi-prompt PAM/2FA challenges.
4. `connection_stage_at` streams live hop progress (`"Bastion hop 1 · SSH handshake"`, `"Destination · Authentication"`) to the Flutter connecting overlay.

---

## 6. Phase 3 — Flutter Tech Stack & Mobile UX Design

### Audited Flutter Dependencies (`mobile/pubspec.yaml`)

> [!NOTE]
> Audited against `pub.dev` (Dec 2026). The original `xterm` (`4.0.0`) package is **unmaintained** and replaced below by **`xterm3`** (with **`xterm2`** under verified publisher `sofluffy.io` as a conservative fallback).

| Category | Package & Target Version | Maintainer / Health | Role & Audit Notes |
|---|---|---|---|
| Rust FFI | `flutter_rust_bridge: ^2.13.0` | Flutter Favorite · Active | Async `tokio` calls, `StreamSink` → Dart `Stream`, `cargokit` native builds |
| Terminal Engine | `xterm3: ^6.6.0` *(alt: `xterm2: ^5.5.0`)* | Active fork/successor | Rewritten Canvas VT100/xterm-256color renderer, improved mobile IME, soft-wrap & TUI speed *(do **not** use legacy unmaintained `xterm` 4.0.0)* |
| State & DI | `flutter_riverpod: ^3.5.0` | Active (Remi Rousselet) | Clean Architecture DI + reactive `AsyncNotifier` & `.family` session scoping *(optional codegen: `riverpod_annotation` + `riverpod_generator: ^4.0.10`)* |
| Navigation | `go_router: ^18.1.5` | Official `flutter.dev` | Deep links (`ssh://user@host:port`), `StatefulShellRoute` tabs, vault lock redirect guard |
| Secure Storage | `flutter_secure_storage: ^11.0.0` | Active | iOS Keychain & Android Keystore using **RSA-OAEP + AES-GCM** (API 23+, native `AndroidOptions.biometric()`; deprecated `EncryptedSharedPreferences` removed) |
| Biometrics | `local_auth: ^3.0.2` | Official `flutter.dev` | Face ID / Touch ID / Android `BiometricPrompt` (v3 uses top-level `authenticate` params like `persistAcrossBackgrounding`) |
| Background Service | `flutter_foreground_task: ^11.0.3` | Active | Android 14/15 compliant Foreground Service keeping SSH sessions & port forwarding alive (requires modern Kotlin/Gradle) |
| File Picker | `file_picker: ^13.4.1` | Active | Android SAF & iOS file/directory selection for SFTP uploads |
| Share & Paths | `share_plus: ^13.3.1`, `path_provider: ^2.1.5` | Flutter Community / `flutter.dev` | App sandbox dirs (`vault.db`, SFTP staging) & sharing downloaded files (`SharePlus.instance.share()`) |
| Device Metadata | `device_info_plus: ^13.3.0`, `package_info_plus: ^10.2.2` | Flutter Community (`plus`) | Populates `device_label` for `core-sync` peer list & diagnostics |
| Toast Notifications | `toastification: ^3.2.2` | Active | Queued, Obsidian-themed top-aligned overlay toasts via `ToastificationWrapper` (never blocked by soft keyboard / Extra-Keys bar, avoids Android 11+ native `Toast` styling restrictions) |
| Models / Testing | `freezed_annotation: ^4.0.3` *(optional)*, `mocktail: ^1.0.5` *(dev)* | Active | Immutable DTOs/entities (or pure Dart 3 `sealed class` to minimize `build_runner`) + pure-Dart UseCase unit tests |

### Adaptive Navigation & Mobile UX Conventions

- **Phone layout**: 5-tab bottom navigation bar (`StatefulShellRoute`) matching the Stitch mobile mockups — **Hosts**, **Terminal**, **SFTP**, **Tunnels**, **Vault** (with **Settings**, **Account Sync**, and **Command Palette / Quick Launcher** accessible from header actions and modals).
- **Tablet / iPad layout**: Adaptive 12-column grid with left `NavigationRail` + split-pane operations (e.g., 4-column host manager + 8-column active terminal) and full hardware keyboard shortcut support.
- **Terminal Workspace UX**:
  - Top session tab strip with status indicator, environment safety badge (`PROD`/`STAGING`/`DEV`), host latency, and quick actions (SFTP drawer, Tunnels, Hop Tracer, Reconnect, Disconnect).
  - Sticky `44px` **Extra-Keys Bar** docked above the soft keyboard: `Esc`, `Tab`, sticky `Ctrl`, sticky `Alt`, `↑ ↓ ← →`, `/`, `|`, `-`, `~`, `Ctrl+C`, `Ctrl+D`, `Ctrl+Z`, and a **Snippets** trigger opening `mobile_command_snippets_sheet`.
  - Pinch-to-zoom terminal font sizing and long-press copy/paste selection handles.
- **Biometric Auto-Lock**:
  - `WidgetsBindingObserver` tracks `AppLifecycleState.paused` timestamp; locks `VaultStore` after user-configured idle timeout (`Immediate`, `1m`, `5m`, `15m`) and clears plaintext secrets from memory.
- **Toast Notifications (`core/feedback/AppToastService`)**:
  - Wrapped globally with `ToastificationWrapper` in `app.dart`, anchored at `Alignment.topCenter` so notifications never collide with the soft keyboard or `44px` Extra-Keys bar.
  - Triggered strictly in `presentation/` (e.g., via `ref.listen` on controller/async states), keeping `domain/` completely UI-agnostic.
  - Used for non-blocking feedback: SSH connected/reconnected, SFTP transfer completed/cancelled, vault synced, clipboard copy confirmation, and redacted connection error summaries (with tap-to-open Hop Tracer diagnostic sheet).

---

## 7. Mobile Design System & Screen Catalog (`stitch_sterm_ssh_mobile_design_system/`)

All mobile screens and visual tokens are already authored in [stitch_sterm_ssh_mobile_design_system/](../stitch_sterm_ssh_mobile_design_system/) across **two switchable themes** (bundled in `mobile/lib/core/theme/`):

### Dual-Theme Tokens

| Theme | Spec | Canvas & Card Surfaces | Primary Accent & Status | Typography | Shape Language |
|---|---|---|---|---|---|
| **Obsidian Terminal (Dark)** | [obsidian_terminal/DESIGN.md](../stitch_sterm_ssh_mobile_design_system/obsidian_terminal/DESIGN.md) | Ground `#090d16` / `#0f131c`, Cards `#0e1726` / `#181b25`, Modals `#161f30` | Electric Cyan `#38bdf8`, Cobalt `#2563eb`; Emerald `#10b981`, Amber `#f59e0b`, Rose `#ef4444` | `Space Grotesk` (headlines), `Geist` (body), `JetBrains Mono` (terminal/telemetry) | Tight architectural (`4px` controls, `8px` modals, `12px` terminal) |
| **SSH Admin Studio (Light)** | [ssh_admin_studio/DESIGN.md](../stitch_sterm_ssh_mobile_design_system/ssh_admin_studio/DESIGN.md) | Canvas `#f8f9ff` / `#f4f6f9`, Cards `#ffffff`, Dark Terminal Pane `#0b0f19` | Cobalt Blue `#004ac6` / `#2563eb`; `PROD` `#dc2626`, `STAGING` `#d97706`, `DEV` `#16a34a` | `Inter` (UI chrome), `JetBrains Mono` (terminal/badges) | Crisp rounded (`8px` controls, `12px` cards, `16px` modals) |

> [!TIP]
> Bundle `Space Grotesk`, `Geist`, `Inter`, and `JetBrains Mono` directly in `mobile/assets/fonts/` (rather than runtime Google Fonts downloads) so typography works identically offline and enforces tabular numerals (`FontFeature.tabularFigures()`) for ping RTT, byte counters, and transfer speeds.

### Screen-to-Clean-Architecture Mapping (21 Screens / 40 Mockups)

| # | Screen / Modal | Clean Architecture Feature & Widget | Route / Trigger | Light Studio Reference | Obsidian Dark Reference | Backing Rust FFI |
|---|---|---|---|---|---|---|
| 1 | **Onboarding & Vault Lock / Unlock** | `features/vault/presentation/pages/vault_lock_page.dart` | `/lock` (initial guard route) | [lock_light](../stitch_sterm_ssh_mobile_design_system/mobile_onboarding_vault_lock_unlock_obsidian_dark_1/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_onboarding_vault_lock_unlock_obsidian_dark_1/code.html)) | [lock_dark](../stitch_sterm_ssh_mobile_design_system/mobile_onboarding_vault_lock_unlock_obsidian_dark_2/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_onboarding_vault_lock_unlock_obsidian_dark_2/code.html)) | `vault_status`, `initialize_vault`, `unlock_with_password`, `unlock_with_vault_key_b64` |
| 2 | **Dashboard / Hosts** | `features/hosts/presentation/pages/hosts_dashboard_page.dart` | Tab 1: `/hosts` | [hosts_1](../stitch_sterm_ssh_mobile_design_system/mobile_dashboard_hosts_1/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_dashboard_hosts_1/code.html)) | [hosts_2](../stitch_sterm_ssh_mobile_design_system/mobile_dashboard_hosts_2/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_dashboard_hosts_2/code.html)) | `list_snapshot`, `connect_host` |
| 3 | **Add Host Connection Modal** | `features/hosts/presentation/widgets/add_host_modal.dart` | Modal from `/hosts` FAB | [add_host](../stitch_sterm_ssh_mobile_design_system/mobile_add_host_connection_modal/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_add_host_connection_modal/code.html)) | [dark_1](../stitch_sterm_ssh_mobile_design_system/mobile_add_host_connection_modal_obsidian_dark_1/screen.png), [dark_2](../stitch_sterm_ssh_mobile_design_system/mobile_add_host_connection_modal_obsidian_dark_2/screen.png) | `upsert_host`, `upsert_credential` |
| 4 | **Host Details & Edit Connection** | `features/hosts/presentation/pages/host_detail_page.dart` | `/hosts/:hostId` | [host_details](../stitch_sterm_ssh_mobile_design_system/mobile_host_details_edit_connection/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_host_details_edit_connection/code.html)) | Uses Obsidian tokens | `upsert_host`, `delete_host` |
| 5 | **Connection Diagnostic & Hop Tracer** | `features/hosts/presentation/widgets/hop_tracer_sheet.dart` | Bottom sheet on connect/error | [hop_tracer](../stitch_sterm_ssh_mobile_design_system/mobile_connection_diagnostic_hop_tracer_sheet/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_connection_diagnostic_hop_tracer_sheet/code.html)) | [hop_tracer_dark](../stitch_sterm_ssh_mobile_design_system/mobile_connection_diagnostic_hop_tracer_sheet_obsidian_dark/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_connection_diagnostic_hop_tracer_sheet_obsidian_dark/code.html)) | `SshSessionEventDto::Stage`, `SshError::redacted_report` |
| 6 | **SSH Terminal Workspace** | `features/terminal/presentation/pages/terminal_workspace_page.dart` | Tab 2: `/terminal` | [terminal_1](../stitch_sterm_ssh_mobile_design_system/mobile_ssh_terminal_1/screen.png), [terminal_2](../stitch_sterm_ssh_mobile_design_system/mobile_ssh_terminal_2/screen.png) | Dark terminal canvas (`#090d16` / `#0b0f19`) in both themes | `connect_host`, `send_terminal_input`, `resize_terminal` |
| 7 | **Host Key Verification & MITM Alert** | `features/terminal/presentation/widgets/host_key_verify_sheet.dart` | FIFO sheet on `HostKeyPrompt` | [mitm_light](../stitch_sterm_ssh_mobile_design_system/mobile_host_key_verification_mitm_alert_obsidian_dark_1/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_host_key_verification_mitm_alert_obsidian_dark_1/code.html)) | [mitm_dark](../stitch_sterm_ssh_mobile_design_system/mobile_host_key_verification_mitm_alert_obsidian_dark_2/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_host_key_verification_mitm_alert_obsidian_dark_2/code.html)) | `SshSessionEventDto::HostKeyPrompt`, `resolve_host_key` |
| 8 | **Keyboard-Interactive / 2FA Sheet** | `features/terminal/presentation/widgets/kbi_prompt_sheet.dart` | FIFO sheet on `KbiPrompt` | [kbi_light](../stitch_sterm_ssh_mobile_design_system/mobile_keyboard_interactive_2fa_sheet_obsidian_dark_1/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_keyboard_interactive_2fa_sheet_obsidian_dark_1/code.html)) | [kbi_dark](../stitch_sterm_ssh_mobile_design_system/mobile_keyboard_interactive_2fa_sheet_obsidian_dark_2/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_keyboard_interactive_2fa_sheet_obsidian_dark_2/code.html)) | `SshSessionEventDto::KeyboardInteractivePrompt`, `resolve_kbi` |
| 9 | **Command Palette / Quick Launcher** | `features/terminal/presentation/widgets/command_palette_sheet.dart` | Global search / quick-launch overlay | [palette_1](../stitch_sterm_ssh_mobile_design_system/mobile_command_palette_quick_launcher_1/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_command_palette_quick_launcher_1/code.html)) | [palette_2](../stitch_sterm_ssh_mobile_design_system/mobile_command_palette_quick_launcher_2/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_command_palette_quick_launcher_2/code.html)) | Local filter over `VaultSnapshot` + quick actions |
| 10 | **Command Snippets Sheet** | `features/snippets/presentation/widgets/command_snippets_sheet.dart` | Sheet from Terminal Extra-Keys bar | [snippets](../stitch_sterm_ssh_mobile_design_system/mobile_command_snippets_sheet/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_command_snippets_sheet/code.html)) | Uses Obsidian tokens | `upsert_snippet`, `delete_snippet`, `send_terminal_input` |
| 11 | **SFTP File Manager** | `features/sftp/presentation/pages/sftp_manager_page.dart` | Tab 3: `/sftp` | [sftp](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_manager/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_manager/code.html)) | [sftp_dark](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_manager_obsidian_dark/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_manager_obsidian_dark/code.html)) | `open_sftp_*`, `list_remote_dir`, `upload_file`, `download_file` |
| 12 | **SFTP Remote Text Editor** | `features/sftp/presentation/pages/sftp_text_editor_page.dart` | `/sftp/edit` (full-screen editor) | [editor_light](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_remote_text_editor_light/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_remote_text_editor_light/code.html)) | [editor_dark](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_remote_text_editor_obsidian_dark/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_remote_text_editor_obsidian_dark/code.html)) | `read_remote_text`, `write_remote_text` |
| 13 | **SFTP File Permissions (`chmod`)** | `features/sftp/presentation/widgets/sftp_chmod_sheet.dart` | Sheet from `/sftp` entry menu | [chmod_light](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_file_permissions_chmod_obsidian_dark_1/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_file_permissions_chmod_obsidian_dark_1/code.html)) | [chmod_dark](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_file_permissions_chmod_obsidian_dark_2/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_file_permissions_chmod_obsidian_dark_2/code.html)) | `chmod` |
| 14 | **SFTP File Compare / Diff Sheet** | `features/sftp/presentation/widgets/sftp_diff_sheet.dart` | Sheet from `/sftp` actions | [sftp_diff](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_file_compare_diff_sheet/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_sftp_file_compare_diff_sheet/code.html)) | Uses Obsidian tokens | `list_remote_dir`, `read_remote_text` |
| 15 | **Port Tunnels Dashboard** | `features/tunnels/presentation/pages/port_tunnels_page.dart` | Tab 4: `/tunnels` | [tunnels](../stitch_sterm_ssh_mobile_design_system/mobile_port_tunnels/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_port_tunnels/code.html)) | [tunnels_dark](../stitch_sterm_ssh_mobile_design_system/mobile_port_tunnels_obsidian_dark/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_port_tunnels_obsidian_dark/code.html)) | `list_tunnels`, `stop_tunnel` + Foreground Service |
| 16 | **Port Tunnel Creation Sheet** | `features/tunnels/presentation/widgets/tunnel_creation_sheet.dart` | Sheet from `/tunnels` FAB | [tunnel_create](../stitch_sterm_ssh_mobile_design_system/mobile_port_tunnel_creation_sheet/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_port_tunnel_creation_sheet/code.html)) | Uses Obsidian tokens | `start_tunnel` (`Local` / `Remote` / `DynamicSocks5`) |
| 17 | **Vault & Security** | `features/vault/presentation/pages/vault_security_page.dart` | Tab 5: `/vault` | [vault](../stitch_sterm_ssh_mobile_design_system/mobile_vault_security/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_vault_security/code.html)) | [vault_dark](../stitch_sterm_ssh_mobile_design_system/mobile_vault_security_obsidian_dark/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_vault_security_obsidian_dark/code.html)) | `vault_status`, `lock_vault`, `list_known_hosts`, `export_backup` |
| 18 | **Keypair Generator Sheet** | `features/keys/presentation/widgets/keypair_generator_sheet.dart` | Sheet from `/vault` | [keygen_1](../stitch_sterm_ssh_mobile_design_system/mobile_keypair_generator_sheet_1/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_keypair_generator_sheet_1/code.html)) | [keygen_2](../stitch_sterm_ssh_mobile_design_system/mobile_keypair_generator_sheet_2/screen.png), [keygen_dark](../stitch_sterm_ssh_mobile_design_system/mobile_keypair_generator_sheet_obsidian_dark/screen.png) | `generate_ssh_key`, `upsert_credential` |
| 19 | **Account & Device Sync Sheet** | `features/sync/presentation/widgets/account_sync_sheet.dart` | Sheet from `/vault` & `/settings` | [sync_2](../stitch_sterm_ssh_mobile_design_system/mobile_account_device_sync_sheet_2/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_account_device_sync_sheet_2/code.html)) | [sync_1](../stitch_sterm_ssh_mobile_design_system/mobile_account_device_sync_sheet_1/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_account_device_sync_sheet_1/code.html)) | `sync_register`, `sync_login`, `sync_now`, `sync_list_peers` |
| 20 | **Settings & Preferences** | `features/settings/presentation/pages/settings_page.dart` | `/settings` (from header/Vault) | [settings_1](../stitch_sterm_ssh_mobile_design_system/mobile_settings_preferences_1/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_settings_preferences_1/code.html)) | [settings_2](../stitch_sterm_ssh_mobile_design_system/mobile_settings_preferences_2/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_settings_preferences_2/code.html)) | Local prefs + `change_master_password`, auto-lock config |
| 21 | **Destructive Confirmation Dialogs** | `core/widgets/destructive_confirm_dialog.dart` | Reusable guard for delete/logout/reset | [confirm_light](../stitch_sterm_ssh_mobile_design_system/mobile_destructive_confirmation_dialogs_obsidian_dark_2/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_destructive_confirmation_dialogs_obsidian_dark_2/code.html)) | [confirm_dark](../stitch_sterm_ssh_mobile_design_system/mobile_destructive_confirmation_dialogs_obsidian_dark_1/screen.png) ([html](../stitch_sterm_ssh_mobile_design_system/mobile_destructive_confirmation_dialogs_obsidian_dark_1/code.html)) | `delete_host`, `delete_credential`, `delete_entry`, `sync_logout`, `sync_delete_account` |

---

## 8. Mobile Security, OS Permissions & Runtime Hardening

### Platform Permissions & Store Compliance

| Platform | Required Configuration | Purpose |
|---|---|---|
| **iOS (`Info.plist`)** | `NSLocalNetworkUsageDescription` | **Mandatory** — without this, iOS silently blocks SSH/SFTP connections to LAN/homelab hosts (`192.168.x.x`, `10.x.x.x`, `.local`). |
| **iOS (`Info.plist`)** | `NSFaceIDUsageDescription` | Required for Face ID vault unlock (`local_auth`). |
| **iOS (`Info.plist`)** | `ITSAppUsesNonExemptEncryption` | Export compliance declaration for App Store Connect (SSH/AES-256-GCM/E2EE). |
| **iOS (Entitlements)** | Keychain Access Group (`app.sterm.ssh`) | Hardware-backed storage for `vault_key` & sync refresh token (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`). |
| **Android (`AndroidManifest.xml`)** | `INTERNET`, `USE_BIOMETRIC`, `POST_NOTIFICATIONS` (API 33+), `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC` / `CONNECTED_DEVICE` | Network transport, BiometricPrompt, and Android 14/15 Foreground Service keeping SSH/tunnels alive. |
| **Android (`AndroidManifest.xml`)** | `android:allowBackup="false"` + `android:dataExtractionRules` | Prevents Android Auto Backup / device transfer from copying `vault.db` or desyncing Keystore-bound keys. |
| **Android (`MainActivity.kt`)** | Extend `FlutterFragmentActivity` + `WindowManager.LayoutParams.FLAG_SECURE` | Required by `local_auth` (`BiometricPrompt`) and blocks screenshots / Recent Apps switcher previews of live terminals & keys. |

### Runtime Security & Resilience Specifications

- **App-Switcher Privacy Shield**: Android uses `FLAG_SECURE`; iOS overlays a full-screen blurred STerm shield whenever `AppLifecycleState.inactive` fires so iOS never caches terminal output or secret fields in the app switcher snapshot.
- **Sensitive Clipboard Auto-Clear**: Copying passwords, PEM keys, or passphrases tags clipboard entries as sensitive (`ClipDescription.EXTRA_IS_SENSITIVE` on Android 13+) and schedules an automatic clear after 45 seconds (with toast confirmation).
- **Argon2id Unlock Threading**: [crates/core-crypto/src/kdf.rs](../crates/core-crypto/src/kdf.rs#L23-L30) uses `64 MiB`, `t=3`, `p=4` (required for cross-device E2EE sync parity with `sterm-gpui`). Password unlock always executes inside `tokio::task::spawn_blocking` with a non-blocking spinner; subsequent biometric unlocks bypass Argon2 entirely by reading the hardware-protected `vault_key` from `flutter_secure_storage`.
- **Network Switch & iOS Resume State Machine**: On `AppLifecycleState.resumed` or Wi-Fi ↔ 5G transition, active sessions check socket health via TCP keepalive; if suspended by iOS or dropped mid-roam, the terminal preserves its `xterm3` scrollback buffer and displays a non-blocking `"Connection lost · Tap to reconnect"` banner (or auto-reconnects when enabled in Settings).
- **Mobile SSH Private Key Import**: Supports three paths since phones lack `~/.ssh/`: (1) `file_picker` for `.pem` / `id_ed25519` files, (2) direct PEM paste inside Add Key / Keypair screen, and (3) automatic encrypted sync from desktop `sterm-gpui` via `core-sync`.

---

## 9. Build Tooling, Testing & CI/CD

### Cross-Compilation Toolchain

- **App Identifier**: `app.sterm.ssh` (iOS Bundle ID & Android `applicationId`).
- **Windows Dev Workflow**: Local development targets Android emulators & physical Android devices (`flutter run`), while iOS compilation, simulator validation, and TestFlight/App Store signing run via GitHub Actions `macos-latest` (or a macOS host).
- **Android**: Rust targets `aarch64-linux-android`, `armv7-linux-androideabi`, `x86_64-linux-android` + Android NDK (r26/r27), `minSdk 23`, Kotlin `2.2+`, Gradle `8.11+`.
- **iOS**: Rust targets `aarch64-apple-ios` (device) and `aarch64-apple-ios-sim` (Apple Silicon simulator) + Xcode on macOS.
- **Automated native builds**: `cargokit` (bundled with `flutter_rust_bridge`) hooks into Gradle and Xcode so `flutter run` and `flutter build apk/aab/ipa` compile the right Rust target automatically.

### Verification Pyramid

1. **Rust Workspace & FFI Tests**:
   - `cargo test --workspace` and `cargo clippy --workspace --all-targets -- -D warnings` (mandatory per [AGENTS.md](../AGENTS.md)).
   - `cargo test -p core-mobile-ffi` covering vault lifecycle, SSH mock connection + host-key/KBI challenge `oneshot` resolution, SFTP transfers, and sync flows.
2. **Flutter Clean Architecture Tests**:
   - `test/features/*/domain/`: Pure Dart unit tests for every UseCase (mocked repository interfaces via `mocktail`, zero FFI).
   - `test/features/*/data/`: DTO ↔ Entity round-trip mapper tests verifying **no desktop fields are dropped**.
   - `test/features/*/presentation/`: Widget tests for lock screen, FIFO HostKey/KBI sheets, destructive confirmation dialogs, extra-keys byte encoding (`Ctrl+C` → `[0x03]`), and host CRUD.
3. **CI Workflow (`.github/workflows/mobile-ci.yml`)**:
   - `ubuntu-latest`: `cargo check -p core-mobile-ffi --target aarch64-linux-android`, `flutter analyze`, `flutter test`, `flutter build apk --debug`.
   - `macos-latest`: `cargo check -p core-mobile-ffi --target aarch64-apple-ios`, `flutter build ios --no-codesign`.

---

## 10. Implementation Milestones

| Milestone | Scope | Exit Criteria |
|---|---|---|
| **M1 — Rust Core Mobile Prep** | Feature-gate `keyring` + `SecretStore` in `core-crypto`/`core-vault`; injectable `local_root` in `core-sftp`; mobile cfg gates in `core-ssh`; custom `device_label` in `core-sync`. | `cargo test --workspace` & `cargo clippy` pass; all `core-*` crates `cargo check` cleanly for Android & iOS targets. |
| **M2 — FFI Crate & Clean Flutter Skeleton** | Create `crates/core-mobile-ffi`, wire `flutter_rust_bridge` + `cargokit`, scaffold `mobile/` with `core/` + `features/vault/` + `features/hosts/` (full Clean Architecture layers). | App runs on Android emulator & iOS simulator; offline vault init, unlock, and lossless host CRUD pass unit + widget tests. |
| **M3 — Interactive SSH Terminal MVP** | Implement `features/terminal/` (`domain`/`data`/`presentation`), `xterm3` stream wiring, Extra-Keys bar, FIFO HostKey & multi-prompt KBI sheets, and `features/snippets/`. | Full interactive `vim`/`htop`/`tmux` SSH sessions work over direct & `ProxyJump` hosts with password, key, certificate, and 2FA auth. |
| **M4 — Biometrics & E2EE Sync** | Implement `features/sync/`, `features/keys/`, `local_auth`, `flutter_secure_storage`, and auto-lock lifecycle observer. | Face ID / Fingerprint unlocks vault; creating a host on desktop `sterm-gpui` syncs end-to-end encrypted to mobile and vice versa. |
| **M5 — SFTP, Port Forwarding & Background Service** | Implement `features/sftp/` (browse, upload/download progress, inline editor) and `features/tunnels/` (`-L`/`-R`/`-D` live stats) + Android Foreground Service + iOS resume reconnect. | Active SSH & tunnels survive Android app switching; SFTP upload/download/cancel works end-to-end. |
| **M6 — Polish & Release Pipeline** | Obsidian theme refinement, iPad/tablet adaptive layout, app icons & splash, `.github/workflows/mobile-ci.yml`, TestFlight & Play Store Internal Testing builds. | Real-device QA sign-off on physical Android and iOS devices. |
