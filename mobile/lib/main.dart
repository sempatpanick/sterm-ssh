import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sterm_mobile/app.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/src/rust/api/app.dart' as app_api;
import 'package:sterm_mobile/src/rust/frb_generated.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();

  final supportDir = await getApplicationSupportDirectory();
  final docsDir = await getApplicationDocumentsDirectory();
  final sftpSandbox = Directory('${docsDir.path}/sftp');
  if (!sftpSandbox.existsSync()) {
    sftpSandbox.createSync(recursive: true);
  }

  final deviceLabel = await _resolveDeviceLabel();
  await app_api.initMobileCore(
    appDataDir: supportDir.path,
    localSftpRoot: sftpSandbox.path,
    deviceLabel: deviceLabel,
  );

  runApp(
    ProviderScope(
      overrides: [
        appSandboxDirectoryProvider.overrideWithValue(sftpSandbox.path),
      ],
      child: const StermMobileApp(),
    ),
  );
}

Future<String> _resolveDeviceLabel() async {
  final plugin = DeviceInfoPlugin();
  try {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final info = await plugin.androidInfo;
      return '${info.brand} ${info.model} (android)';
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      final info = await plugin.iosInfo;
      return '${info.name} (${info.utsname.machine})';
    }
  } catch (_) {
    // Fall back to OS identifier if device metadata lookup fails.
  }
  return 'STerm Mobile (${Platform.operatingSystem})';
}
