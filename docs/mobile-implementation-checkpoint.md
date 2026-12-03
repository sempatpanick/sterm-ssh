# Mobile implementation checkpoint

Updated 2026-12-03. Read [mobile-feature-completion.md](mobile-feature-completion.md) for the architecture-plan mapping, release configuration and outstanding acceptance checks. This replaces the earlier handover's overstated readiness claims.

## Workspace

- Flutter app: `mobile/`, nine feature modules with domain/data/presentation separation.
- Native facade: `crates/core-mobile-ffi`, shared `core-*` crates and generated Flutter Rust Bridge bindings under `mobile/lib/src/rust/`.
- Baseline defect record: [mobile-audit-2026-12-02.md](mobile-audit-2026-12-02.md).
- CI: `.github/workflows/mobile-ci.yml`; manual signed distribution: `.github/workflows/mobile-release.yml`.
- Keep unrelated desktop working-tree changes. Nothing has been committed or published as part of this work.

## Local Windows environment

```powershell
$env:PATH = "C:/develop/flutter/bin;C:/Users/dadang/.cargo/bin;$env:LOCALAPPDATA/Android/Sdk/platform-tools;$env:PATH"
```

Flutter 3.50.1 / Dart 3.14 are installed in `C:/develop/flutter/bin`. Rust stable is 1.100.0. Android SDK is under `%LOCALAPPDATA%/Android/Sdk`, with NDK 28.2.13676358 installed; Java comes from Android Studio. Android minimum SDK is 24. iOS builds require macOS/Xcode and cannot run on this host.

Flutter Rust Bridge codegen 2.13.0 is cached at:

```text
C:/Users/dadang/.gemini/antigravity/brain/0031fb47-64ef-4a14-87ab-bcc06da99e53/scratch/bin/flutter_rust_bridge_codegen.exe
```

Run `generate` from `mobile/` only when changing the exposed native API. Set `RUSTC_BOOTSTRAP=1` only for code generation with the local cargo-expand setup; remove it for ordinary Rust checks. Generated bindings are not hand-maintained.

## Verification commands

From the repository root:

```powershell
cargo test --workspace
cargo clippy --workspace --all-targets -- -D warnings
```

From `mobile/`:

```powershell
flutter pub get
flutter analyze
flutter test
flutter test integration_test/mobile_smoke_test.dart -d DEVICE_ID --timeout 5m
flutter build apk --debug --target-platform android-arm,android-arm64,android-x64 --split-per-abi
```

From `mobile/rust_builder/cargokit/build_tool/`:

```powershell
dart run tool/check_artifact_names.dart
```

The APKs are `mobile/build/app/outputs/flutter-apk/app-{armeabi-v7a,arm64-v8a,x86_64}-debug.apk`. Inspect each ZIP for both `lib/<ABI>/libflutter.so` and `lib/<ABI>/libcore_mobile_ffi.so`; a successful Gradle build alone previously hid a native packaging defect. The integration test builds a separate test harness, so rebuild the normal app afterward. The latest local run passes 115 Flutter unit/widget tests and the native Android vault/host CRUD integration test.

On macOS, run `flutter build ios --no-codesign` and simulator/device QA. See the completion report for signing secrets and manual release workflow inputs. Remaining acceptance work includes device, accessibility and release verification. See the completion report for the exact limits.
