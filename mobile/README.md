# STerm SSH Mobile

Flutter client for Android and iOS, using the shared Rust SSH, SFTP, encrypted vault, and sync crates through `core-mobile-ffi` and flutter_rust_bridge.

Start with the [feature completion checklist](../docs/mobile-feature-completion.md) and [handover checkpoint](handover_checkpoint.md). The client is under development; those documents distinguish tested behavior from remaining work.

## Development

Use Flutter 3.50.1 / Dart 3.14 or a compatible stable SDK, Rust stable, and the target platform toolchain. Android builds need Java, Android SDK/NDK, and accepted SDK licenses. iOS builds require macOS and Xcode.

From this directory:

```sh
flutter pub get
flutter analyze
flutter test --timeout 45s
flutter build apk --debug --target-platform android-arm64
```

The `rust_builder` plugin invokes Cargokit to compile the native Rust library. A first build may download Android SDK components and the Rust target.

From the repository root:

```sh
cargo test --workspace
cargo clippy --workspace --all-targets -- -D warnings
```

For iOS on macOS, run `flutter build ios --no-codesign` here for a build check. Device installation and keychain validation also require signing.

## Source layout

- `lib/core`: routing, platform services, themes, and dependency injection.
- `lib/features`: domain, data, and presentation layers for the nine app features.
- `lib/src/rust`: generated bridge bindings. Regenerate with flutter_rust_bridge_codegen 2.13.0 and `flutter_rust_bridge.yaml` when Rust API signatures change.
- `../crates/core-mobile-ffi`: native runtime and mobile API.
- `test`: domain, mapping, controller, platform-channel, and widget checks.

Widget tests mock native repositories. They do not establish physical-device SSH, background execution, biometrics, or end-to-end mobile sync readiness.

## Internal release builds

The manual [mobile release workflow](../.github/workflows/mobile-release.yml) builds signed Android bundles and iOS IPAs, with optional store upload. Required environment secrets and remaining device QA are listed in the [completion report](../docs/mobile-feature-completion.md). No signing keys are committed, and Android release builds do not fall back to debug signing.

## Android runtime smoke test

Run on a connected Android emulator/device:

```sh
flutter test integration_test/mobile_smoke_test.dart -d DEVICE_ID --timeout 5m
```

This test initializes the real Rust bridge with a unique temporary vault directory. It exercises offline initialization, host creation/editing/deletion, explicit keepalive, and lock/unlock. Secure-key preferences are in memory, so it does not overwrite the normal vault or saved biometric/sync keys. It is not a biometric, SSH-server, background-service or cross-device-sync certification.

After the integration test, rebuild/install the normal app before using it interactively; the test command installs a test harness under the same application ID. The test passed locally on the Android x64 emulator.
