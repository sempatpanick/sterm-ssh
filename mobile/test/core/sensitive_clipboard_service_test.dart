import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sterm_mobile/core/platform/sensitive_clipboard_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Android secrets use the native sensitive clipboard method', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('app.sterm.ssh/security');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final service = SensitiveClipboardService(clearDelay: Duration.zero);
    addTearDown(() {
      service.dispose();
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });
    await service.copySensitive('test secret', label: 'SSH password');
    expect(calls.single.method, 'copySensitiveText');
    expect(calls.single.arguments, {
      'text': 'test secret',
      'label': 'SSH password',
    });
  });
}
