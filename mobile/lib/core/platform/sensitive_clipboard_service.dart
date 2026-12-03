import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SensitiveClipboardService {
  SensitiveClipboardService({
    this.clearDelay = const Duration(seconds: 45),
    MethodChannel? securityChannel,
  }) : _securityChannel =
           securityChannel ?? const MethodChannel('app.sterm.ssh/security');

  final Duration clearDelay;
  final MethodChannel _securityChannel;
  Timer? _clearTimer;
  String? _lastSensitivePayload;

  Future<void> copySensitive(String value, {String label = 'Secret'}) async {
    _lastSensitivePayload = value;
    _clearTimer?.cancel();

    var handledNatively = false;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _securityChannel.invokeMethod<void>(
          'copySensitiveText',
          <String, Object?>{'label': label, 'text': value},
        );
        handledNatively = true;
      } on MissingPluginException {
        handledNatively = false;
      } on PlatformException {
        handledNatively = false;
      }
    }

    if (!handledNatively) {
      await Clipboard.setData(ClipboardData(text: value));
    }

    if (clearDelay > Duration.zero) {
      _clearTimer = Timer(clearDelay, () async {
        final current = await Clipboard.getData(Clipboard.kTextPlain);
        if (current?.text == _lastSensitivePayload) {
          await Clipboard.setData(const ClipboardData(text: ''));
        }
        _lastSensitivePayload = null;
      });
    }
  }

  Future<void> copyPublic(String value) async {
    _clearTimer?.cancel();
    _lastSensitivePayload = null;
    await Clipboard.setData(ClipboardData(text: value));
  }

  Future<void> setSecureScreen({required bool enabled}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await _securityChannel.invokeMethod<void>(
        'setSecureScreen',
        <String, Object?>{'enabled': enabled},
      );
    } on MissingPluginException {
      // Widget tests and desktop hosts do not register the Android Activity channel.
    } on PlatformException {
      // Ignore if window flags cannot be toggled in the current host state.
    }
  }

  void dispose() {
    _clearTimer?.cancel();
  }
}
