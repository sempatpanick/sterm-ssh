# Mobile feature implementation and verification

Updated 2026-12-03. Scope: [mobile-architecture-plan.md](mobile-architecture-plan.md), including its 21-screen catalog and M1-M6 milestones. This supersedes the earlier handover's implementation status. Changes are local and uncommitted.

All 21 screen routes and sheets exist, but this is not a claim of complete specification acceptance. Milestone acceptance remains open: physical-device QA, the macOS/iOS build, signed distribution, and store uploads have not been run. Source coverage, automated checks, and release acceptance are separated below.

## Screen catalog

Paths below are under `mobile/lib/`.

| Plan screen | Implementation | Completion notes |
|---|---|---|
| 1. Onboarding / lock | `features/vault/presentation/pages/vault_lock_page.dart` | Offline init, password/biometric unlock, error handling and lock redirect. Biometric cancellation cannot unlock. |
| 2. Hosts | `features/hosts/presentation/pages/hosts_dashboard_page.dart` | Search, grouping, favorites, selection and connect. Group manager adds parent, credentials and routing defaults. |
| 3. Add host | `features/hosts/presentation/widgets/add_host_modal.dart` | Credentials, jump host, proxy, startup command, explicit/inherited keepalive, terminal theme, log markers, notes and draft from an unknown SSH URI. |
| 4. Host details / edit | `features/hosts/presentation/pages/host_detail_page.dart` | Edit/delete and host operations. Existing desktop fields survive model mapping and edits. |
| 5. Hop tracer | `features/hosts/presentation/widgets/hop_tracer_sheet.dart` | Hop stages, probes and selectable redacted failure report. Proxy credentials are not printed. |
| 6. Terminal | `features/terminal/presentation/pages/terminal_workspace_page.dart` | Streaming UTF-8, tabs, resize/input, environment badge, latency, SFTP/tunnel/tracer actions, disconnect/reconnect and wide host/terminal split. Desktop theme IDs and inherited log markers now affect the renderer. |
| 7. Host-key verification | `features/terminal/presentation/widgets/host_key_verify_sheet.dart` | Unknown and changed keys, expected fingerprint, accept/reject. Global overlay serves standalone SFTP/tunnels too. |
| 8. Keyboard interactive | `features/terminal/presentation/widgets/kbi_prompt_sheet.dart` | Multiple prompts and cancellation, queued with host-key prompts in FIFO order. |
| 9. Command palette | `features/terminal/presentation/widgets/command_palette_sheet.dart` | Host lookup and quick actions. Hardware keyboard launcher and navigation shortcuts. |
| 10. Snippets | `features/snippets/presentation/widgets/command_snippets_sheet.dart` | Saved command creation/deletion, filtering and terminal insertion. |
| 11. SFTP manager | `features/sftp/presentation/pages/sftp_manager_page.dart` | Remote/local browsing, pick/upload/download/share, progress/cancel, mkdir/rename/delete. Late connection and directory results cannot replace the current selection. |
| 12. Remote editor | `features/sftp/presentation/pages/sftp_text_editor_page.dart` | Strict UTF-8, 5 MiB limit, review/save, changed-remote warning and unsaved-edit confirmation. Writes remain bound to the original SFTP session. |
| 13. Permissions | `features/sftp/presentation/widgets/sftp_chmod_sheet.dart` | Permission bits and remote chmod. |
| 14. Compare / diff | `features/sftp/presentation/widgets/sftp_diff_sheet.dart` | Remote versus edited text and local-file comparison. Loading local text into the editor is distinct from writing to the server. |
| 15. Tunnels | `features/tunnels/presentation/pages/port_tunnels_page.dart` | Active tunnel stats, stop and saved rules. The mobile client honors auto-start on stored rules. The creation form saves new rules with auto-start off. Concurrent starts for the same rule ID are guarded. |
| 16. Tunnel creation | `features/tunnels/presentation/widgets/tunnel_creation_sheet.dart` | Local, remote and SOCKS5 forwarding. Standalone authentication shares the global challenge queue. |
| 17. Vault security | `features/vault/presentation/pages/vault_security_page.dart` | Biometric setting, lock, password change, encrypted backup import/export, credentials, known hosts and reset. |
| 18. Keys | `features/keys/presentation/widgets/keypair_generator_sheet.dart` | Ed25519 generation, private-key file/paste import, optional OpenSSH certificate, password credentials and public-key copy. |
| 19. Account / device sync | `features/sync/presentation/widgets/account_sync_sheet.dart` | Registration/login prefill `https://sterm-sync.panick.my.id`, matching desktop. The relay is editable. Supports sync, peers/revocation, confirmed sign-out and typed-identity/password-confirmed account deletion. |
| 20. Settings | `features/settings/presentation/pages/settings_page.dart` | Both bundled themes, font sizing, auto-lock, screen security and opt-in auto-reconnect. |
| 21. Destructive confirmation | `core/widgets/destructive_confirm_dialog.dart` | Explicit consequences and optional typed target confirmation; used by delete/reset and account actions. |

## Cross-cutting requirements

- Shared Rust preparation: injectable secret store and local SFTP root, mobile SSH-agent cfg gates, mobile device label, native vault-key unlock and the `core-mobile-ffi` facade are implemented. Desktop remains Rust/GPUI.
- Architecture: domain imports and presentation/FFI separation are checked automatically. Repository contracts and typed results isolate native operations. All 64 current domain use cases have individual tests for repository calls and failure propagation, including stream errors. Additional tests cover domain rules, model mappings and selected controller/widget workflows.
- Authentication: terminals and standalone transports deliver challenges to Flutter. Lock clears pending Rust challenges and hides/clears the UI queue. Late prompts while locked are rejected. Closing/reconnecting a terminal rejects its pending challenges.
- Transport ownership: host-scoped async locks serialize standalone creation and reference changes. Closing a shell leaves shared SFTP/tunnels alive; the last reference closes the transport.
- Host preferences: the editor exposes keepalive inheritance explicitly, including zero to disable it. Theme and log-marker settings can be edited per host. A blank host username is accepted when an ancestor group supplies it, without copying that username into the stored host. Host cards and details display effective connection values. The nearest group fills unset values before its ancestors, with cycle protection matching the native resolver. All seven desktop theme IDs/aliases are recognized; unknown IDs preserve app fallback. Literal, case-sensitive log markers render on visible rows, handle wide/combining characters, refresh after scrolling/output and stay off in alternate-screen TUIs. Matching is batched and does not rewrite terminal bytes or selection.
- Terminal interaction: sticky Ctrl/Alt and control sequences, 44 logical-pixel extra-key targets, pinch font resize, long-press selection with draggable handles, copy/paste, preserved scrollback and opt-in reconnection. Manual disconnect suppresses auto-reconnect. Configured startup commands still run on a new SSH connection; typed commands are not replayed.
- Lifecycle: timeout timer locks while execution is available, with elapsed-time checking after suspension. Cached vault snapshots clear immediately, and the privacy shield remains until the lock operation completes. OS suspension can delay Dart timers, so this is not a promise of background execution on iOS.
- Network: connectivity changes, periodic foreground checks and resume trigger liveness checks. Detection still depends on the native transport observing the socket failure/keepalive timeout.
- Background service: Android uses `connectedDevice`, includes its prerequisite permission, requests notification permission and serializes updates. Active SFTP counts participate. iOS uses resume health checks, not a foreground-service equivalent.
- Native privacy: Android secure window, backup exclusions, sensitive clipboard marking and 45-second clearing; iOS privacy overlay and signed default keychain access group. No universal hardware-sealing claim is made.
- Deep links: pending `ssh://` targets survive lock and snapshot loading. Saved hosts connect; unknown hosts open a prefilled host form. Password-bearing and command-path URIs are rejected.
- Assets: bundled offline fonts and the Shellcat app mark. After editing `mobile/assets/sterm-mark.svg`, run `python mobile/tool/render_app_icons.py` (requires Pillow and resvg-py) to regenerate desktop icons, mobile launchers, splash art and the shared in-app image.
- Build integration: Cargokit follows Flutter's selected Android ABIs and resolves Cargo library names correctly. CI verifies that each packaged Flutter ABI also contains `libcore_mobile_ffi.so`.

## Verification

Completed local checks:

- Flutter: `flutter analyze` passes with no issues; `flutter test` passes all **115 tests**. Coverage includes streaming UTF-8, challenge cancellation/FIFO, standalone prompts, locked SSH links, timed locking/cache clearing, reconnect/manual disconnect, late SFTP cleanup, terminal gestures, secure-storage failures, settings layouts, account deletion guards, inherited usernames/themes/log markers, and reachable empty/error actions with large text in short layouts.
- Rust: `cargo test --workspace` and `cargo clippy --workspace --all-targets -- -D warnings` passed after the final native changes.
- Native integration: four mobile FFI tests pass, including encrypted vault/backup round trips, SSH TOFU/MITM/KBI, standalone SFTP authentication, byte-checked SFTP upload/download, cancellation and shared transport ownership. Shared SSH loopback tests also cover certificate authentication, multiple bastions, local/SOCKS forwarding, resize and keepalive.
- Mobile/desktop sync: the mobile API and desktop sync client exchanged encrypted records in both directions through a disposable local relay. The integration test also covers registration with an unlocked offline vault, rejection of an incorrect vault password, device revocation, linked password rotation, fresh desktop login, session restoration, account deletion, and preservation of local records on attempted account switches.
- Android runtime: `flutter test integration_test/mobile_smoke_test.dart -d emulator-5554 --timeout 5m` passes on the Android x64 emulator. It uses the real Rust bridge and a unique temporary vault to verify offline initialization, host creation/editing/deletion, explicit zero keepalive, saved theme/log markers, and lock/unlock. Secure-key storage is replaced with an in-memory store; this does not verify device biometrics.
- Android ABI coverage: split debug APK builds passed for `armeabi-v7a`, `arm64-v8a`, and `x86_64`; every APK contains both Flutter and Rust shared libraries. Final artifacts are `mobile/build/app/outputs/flutter-apk/app-{armeabi-v7a,arm64-v8a,x86_64}-debug.apk`. These are debug builds, not signed release artifacts.
- Normal Android launch verified separately from the integration harness. After installing the rebuilt x64 APK in a read-only Pixel emulator instance, Android reported the STerm activity displayed. After dismissing a Pixel Launcher timeout, the app accessibility tree contained Create Local Vault, the password control, and Initialize Encrypted Vault.
- Cargokit artifact-name regression check passed.
- Native Android XML and iOS plist files parse. The iOS Cargokit build script passes Bash syntax validation; its environment dump was removed to avoid logging CI environment values. Flutter 3.50.1 supplies CocoaPods integration for the Rust plugin on macOS alongside Swift Package Manager.
- Both workflow YAML files parse; Python release/icon tools pass syntax checks. This does not establish that signing or uploads succeed.

## Action recheck

The source audit found an app caller for each of the 21 catalog entries. The Flutter suite exercises the inherited-username SSH link and the chmod sheet, including mode 0000 and special permission bits. Host deletion now stays on the details page when storage rejects the request. SFTP folder and permission failures display the backend error, and file dialogs check that their original SFTP session is still selected. Tunnel stop and delete failures also display the backend error. These actions have different levels of runtime coverage. The Android integration test covers vault and host CRUD, while the full device action matrix is still open.

## Release setup

Use `.github/workflows/mobile-release.yml`, which is manually dispatched with a platform, a unique numeric build number, and an upload flag (default false). It builds signed Android AAB / iOS IPA artifacts; optional upload targets Play internal testing / App Store Connect. It has not been dispatched.

Create the `mobile-release` GitHub environment and supply the relevant secrets:

| Platform | Required secrets |
|---|---|
| Android signing | `ANDROID_KEYSTORE_B64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS` |
| Play upload | `PLAY_SERVICE_ACCOUNT_JSON` |
| iOS signing | `IOS_DISTRIBUTION_P12_B64`, `IOS_DISTRIBUTION_P12_PASSWORD`, `IOS_PROFILE_B64` |
| App Store Connect upload | `APP_STORE_API_KEY_B64`, `APP_STORE_API_KEY_ID`, `APP_STORE_API_ISSUER` |

The certificate/profile and store app records must match `app.sterm.ssh`. Keep signing material out of Git. Local Android release builds can use ignored `mobile/android/key.properties` with `storeFile`, `storePassword`, `keyPassword`, and `keyAlias`; release builds no longer silently use the debug key. Store metadata, privacy declarations, encryption declarations, service declarations and tester groups remain release-owner work.

Toolchain adjustment: the local Flutter 3.50.1 toolchain requires Android API 24, so the implementation uses minimum API 24 rather than the plan's API 23. The successful local native build uses NDK 28.2.13676358. iOS targets 15.0. CI pins Flutter 3.50.1 and configures Android ARM64/ARMv7/x64 and iOS device/simulator Rust targets; local Android ARMv7, ARM64 and x64 debug APK builds now pass, including native-library ZIP inspection for each ABI.

## Open milestone acceptance checks

The following platform and release acceptance checks remain open.

1. Run the macOS iOS build and simulator launch; then test signed device keychain, Face ID/Touch ID, LAN permission and lifecycle behavior.
2. Install on Android hardware and verify notification grant/denial, background SSH/SFTP/tunnels, screen locking, process death, rotation, software IME and hardware keyboard.
3. Exercise direct and multi-hop `vim`, `htop` and `tmux` with password, private key, certificate and 2FA authentication on both platforms, including Wi-Fi/cellular transitions.
4. Android emulator sign-in and pull from the intended HTTPS relay passed: 13 records pulled, none pushed; a repeat sync at the same sequence transferred nothing. Device-to-desktop push, conflicts, account changes and revocation against this relay remain unverified.
5. Run the complete screen matrix in both themes at phone/tablet sizes, including screen readers, large text, keyboard focus, all touch targets and contrast.
6. Run signed internal distribution and complete the physical Android/iOS QA sign-off required by M6.

## Design delivery check

Antislop mode is During, as selected by the user. Existing Obsidian Terminal / SSH Admin Studio direction is retained. Automated interactions cover lock/unlock and host CRUD with the native backend, phone/tablet navigation, both settings themes, FIFO challenges, terminal selection/copy/pinch, inherited terminal styling, large-text empty/error states, account deletion guards and typed destructive confirmation. Main text, secondary text, muted text and accent token pairs on their tested backgrounds exceed 4.5:1 in both themes; this is not an all-screen contrast certification. The icon was visually inspected. Full device and accessibility sign-off remains open.
