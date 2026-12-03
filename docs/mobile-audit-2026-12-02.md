# Mobile handover audit, 2026-12-02

> Follow-up on 2026-12-03: implementation findings 1-4 below are now fixed. The [feature completion report](mobile-feature-completion.md) supersedes this historical test count and readiness status. Physical-device and signed-release validation remain open.

The Flutter client and Rust bridge are implemented, but the original handover overstated readiness. This audit found functional defects beyond the unfinished lint/test run. The fixes below are local and uncommitted. Existing desktop changes were left untouched.

## Fixed during this audit

1. **Terminal output was buffered until decoder close.** Replaced `StringConversionSink.withCallback` with an incremental string sink. SSH prompts now render while the connection is open, including multibyte UTF-8 split across packets. Reconnect resets decoder state and closes the previous terminal session. Nullable session/error fields can now actually be cleared. Stream completion marks the tab disconnected.
2. **Closing authentication tabs left Rust challenges unanswered.** Tab close/reconnect now reject queued host-key and keyboard-interactive challenges. The Rust bridge disconnects a newly established terminal if delivering its Connected event fails. Configuration errors now emit a Failed event instead of silently dropping the result.
3. **Android sensitive clipboard calls used the wrong method name.** Dart now invokes the implemented `copySensitiveText` method, allowing native sensitive-content marking to run.
4. **Android connected-device foreground service lacked a prerequisite permission.** Added `CHANGE_NETWORK_STATE`. Android requires one of its documented prerequisites in addition to the service permission; see the [platform reference](https://developer.android.com/reference/android/content/pm/ServiceInfo#FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE).
5. **Standalone SFTP did not update foreground-service counts.** Connect, failure after replacing a connection, and disconnect now refresh the service. Transfer stream errors become state/toast failures instead of unhandled errors, and completed subscriptions are removed.
6. **iOS keychain configuration did not match signing.** Wired `Runner.entitlements` into Debug, Profile, and Release. Removed the unprefixed explicit `groupId`; storage now uses the application's default signed access group. This is source-verified, not device-verified.
7. **Quick unlock accepted a false success value.** Authentication must return true before loading the key or calling Rust. Key-storage read exceptions become domain failures. UI copy no longer promises hardware sealing on every supported device.
8. **Flutter widget assertions and phone layout failures.** Added Material surfaces for lock/vault/settings list tiles. The terminal host picker awaits the vault snapshot. Settings font-size text wraps and the auto-lock dropdown fits phone widths. Challenge tests now pump bounded frames while the connecting indicator animates.
9. **Rust Clippy failure.** Removed an unnecessary `format!` in the mobile runtime.
10. **Debug native builds ignored the requested ABI set.** The bundled Cargokit Gradle helper appended x86 and x64 targets to every debug build. It now follows Flutter's selected targets. The installed Flutter 3.50.1 dependency builder uses that same list and explicitly excludes unsupported x86 from app packaging. The first build successfully compiled ARM64, then was stopped when this unnecessary x86 build was discovered; verification resumed with the corrected helper.
11. **Successful APK builds omitted the Rust library.** Cargokit looked for `libcore-mobile-ffi.so`, but Cargo emits `libcore_mobile_ffi.so`. The helper now distinguishes package names from library names, honoring an explicit `[lib].name` or Cargo's underscore normalization. Android fails the build if no shared library is discovered. The iOS, precompile, and binary-verification paths use the same corrected library name. CI now checks native naming and verifies the APK contains a Rust bridge for every packaged Flutter engine ABI.

## Initial follow-up findings (historical)

Items 1-4 describe the original defects. The follow-up adds the shared challenge stream, pending SSH targets, timed locking and connected-device-only foreground service. Item 5 remains an acceptance gate.

1. **High: standalone SFTP and tunnels cannot handle interactive authentication.** `open_sftp_for_host` and `start_port_tunnel` call `ensure_transport_for_host(..., None)` in `crates/core-mobile-ffi/src/runtime.rs`. Without an event sink, `MobileHostKeyVerifier` rejects unknown/changed host keys and keyboard-interactive prompts. A live terminal connection can be reused as a workaround. Complete this by routing all connection types through a shared challenge stream/UI, including cancellation.
2. **Medium: SSH links are discarded by the lock gate.** `mobile/lib/core/router/app_router.dart` redirects to `/lock` before retaining the incoming SSH URI, then returns `/hosts` after unlock. Even unlocked handling reads only the currently cached host snapshot. Retain a pending target and resolve it after unlock and snapshot load; test cold start and foreground links.
3. **Medium: auto-lock timing differs from its labels.** In `mobile/lib/app.dart`, non-immediate timeouts are checked on resume, with no background timer. With Android foreground execution, the vault can remain unlocked past the selected timeout until resume. Schedule locking while execution is allowed and retain the resume check for suspension. Verify that the privacy overlay stays up until locking has completed.
4. **Medium: Android keep-alive has an operating-system time limit.** The service always requests `dataSync` together with `connectedDevice`. Android 15+ limits background `dataSync` service time to six hours per 24 hours. Long-running SSH needs a deliberate service-type/lifecycle policy and timeout handling, verified on a device. See [Android foreground-service timeout documentation](https://developer.android.com/develop/background-work/services/fgs/timeout).
5. **Release verification remains incomplete.** No physical Android/iOS device was connected. iOS requires macOS/Xcode and signing for device keychain/Face ID checks. Actual mobile-to-desktop sync, process death, background suspension, notification permissions, keyboard behavior, accessibility, and the complete 21-screen interaction matrix have not been certified. Existing Rust loopback tests do not substitute for those checks.

## Initial audit verification

- `flutter test --timeout 45s`: **25 passed**, including new terminal streaming/reconnect/cancellation, quick-unlock failure, SFTP keep-alive, clipboard channel, and two-theme settings tests.
- `cargo test --workspace`: **passed**, including three mobile FFI integration tests, live loopback SSH, and sync-server integration coverage.
- `cargo clippy --workspace --all-targets -- -D warnings`: **passed** after the final Rust change.
- `flutter analyze`: **passed**, no issues after the final Dart change.
- `flutter build apk --debug --target-platform android-arm64`: **passed** after correcting the bundled helper. Output: `mobile/build/app/outputs/flutter-apk/app-debug.apk`. ZIP inspection confirms `lib/arm64-v8a/libcore_mobile_ffi.so` alongside the Flutter engine. The first build installed required Android SDK platforms, NDK, CMake, and Rust targets. This is a debug artifact, not a signed release build or device-runtime test.
- `dart run tool/check_artifact_names.dart` in the bundled build tool: **passed**, covering hyphenated Cargo package names and explicit library-name overrides for Android and iOS artifact names. This standalone regression check avoids the bundled legacy test runner, which cannot locate the frontend-server snapshot in Dart 3.14. CI was updated but not dispatched.
- iOS build: not run on this Windows host.
- Rust reports an upstream future-incompatibility notice for `proc-macro-error2 2.0.1`; it does not fail the current gates.

## Antislop delivery gate

Mode: during, selected for this audit. Existing design direction remains Obsidian Terminal / SSH Admin Studio, ENERGY 2 / RHYTHM 2 / MOTION 1. Functional fixes preserve the supplied palette, typography, and hierarchy.

- **Hard gate: partial, no release sign-off.** Authored Dart passes the em-dash check. Tested phone layouts are free of framework errors. Full contrast, keyboard, touch-target, and all-screen interaction checks remain unverified.
- **Purpose gate: preserved.** No new decorative assets or visual treatments were introduced. Material wrappers restore visible interaction feedback; layout changes keep settings usable on phones.
- **Liveliness: preserved, not re-certified.** The existing design tokens retain the established direction and dials. This audit did not redesign screens.
- **Craftsmanship: partial.** Concrete widget interactions exercised: password submit opens Hosts; phone-to-tablet layout changes navigation and detail view; Vault navigation opens its security screen; TOFU, changed-host-key, and 2FA challenges resolve in order; destructive confirmation requires the target text; Settings renders and scrolls in both themes. These were automated widget interactions with repository mocks, not physical-device click-throughs. Remaining functional findings above prevent full delivery approval.

No commits, pushes, CI dispatches, or deployments were performed.
