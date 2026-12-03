import 'package:build_tool/src/artifacts_provider.dart';
import 'package:build_tool/src/cargo.dart';
import 'package:build_tool/src/target.dart';

void check(Object? actual, Object? expected) {
  if (actual != expected) {
    throw StateError('Expected $expected, got $actual');
  }
}

void main() {
  final crate = CrateInfo.parseManifest('[package]\nname = "core-mobile-ffi"');
  check(crate.packageName, 'core-mobile-ffi');
  check(crate.libraryName, 'core_mobile_ffi');
  check(
      getArtifactNames(
        target: Target(rust: 'aarch64-linux-android'),
        libraryName: crate.libraryName,
        remote: false,
      ).single,
      'libcore_mobile_ffi.so');

  final custom = CrateInfo.parseManifest(
    '[package]\nname = "core-mobile-ffi"\n[lib]\nname = "custom_bridge"',
  );
  check(custom.packageName, 'core-mobile-ffi');
  check(custom.libraryName, 'custom_bridge');
  check(
      getArtifactNames(
        target: Target(
            rust: 'aarch64-apple-ios',
            darwinArch: 'arm64',
            darwinPlatform: 'iphoneos'),
        libraryName: custom.libraryName,
        remote: false,
      ).single,
      'libcustom_bridge.a');
  print('Native artifact naming checks passed.');
}
