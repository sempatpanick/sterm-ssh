import 'dart:convert';
import 'dart:typed_data';

enum ExtraKeyAction {
  escape,
  tab,
  arrowUp,
  arrowDown,
  arrowRight,
  arrowLeft,
  home,
  end,
  pageUp,
  pageDown,
  pipe,
  slash,
  dash,
  tilde,
  ctrlC,
  ctrlD,
  ctrlZ,
  ctrlL,
}

/// Encodes mobile Extra-Keys bar taps and sticky Ctrl/Alt modifiers into raw VT100/xterm bytes.
class ExtraKeysEncoder {
  const ExtraKeysEncoder._();

  static Uint8List encodeAction(
    ExtraKeyAction action, {
    bool ctrlActive = false,
    bool altActive = false,
  }) {
    final base = switch (action) {
      ExtraKeyAction.escape => const <int>[0x1b],
      ExtraKeyAction.tab => const <int>[0x09],
      ExtraKeyAction.arrowUp => const <int>[0x1b, 0x5b, 0x41],
      ExtraKeyAction.arrowDown => const <int>[0x1b, 0x5b, 0x42],
      ExtraKeyAction.arrowRight => const <int>[0x1b, 0x5b, 0x43],
      ExtraKeyAction.arrowLeft => const <int>[0x1b, 0x5b, 0x44],
      ExtraKeyAction.home => const <int>[0x1b, 0x5b, 0x48],
      ExtraKeyAction.end => const <int>[0x1b, 0x5b, 0x46],
      ExtraKeyAction.pageUp => const <int>[0x1b, 0x5b, 0x35, 0x7e],
      ExtraKeyAction.pageDown => const <int>[0x1b, 0x5b, 0x36, 0x7e],
      ExtraKeyAction.pipe => const <int>[0x7c],
      ExtraKeyAction.slash => const <int>[0x2f],
      ExtraKeyAction.dash => const <int>[0x2d],
      ExtraKeyAction.tilde => const <int>[0x7e],
      ExtraKeyAction.ctrlC => const <int>[0x03],
      ExtraKeyAction.ctrlD => const <int>[0x04],
      ExtraKeyAction.ctrlZ => const <int>[0x1a],
      ExtraKeyAction.ctrlL => const <int>[0x0c],
    };

    if (altActive &&
        action != ExtraKeyAction.escape &&
        base.length == 1 &&
        base.first >= 0x20) {
      return Uint8List.fromList(<int>[0x1b, ...base]);
    }
    if (ctrlActive && base.length == 1) {
      return encodeText(
        String.fromCharCode(base.first),
        ctrlActive: true,
        altActive: altActive,
      );
    }
    return Uint8List.fromList(base);
  }

  /// Applies sticky Ctrl/Alt modifiers to printable IME/keyboard text before writing to SSH.
  static Uint8List encodeText(
    String input, {
    bool ctrlActive = false,
    bool altActive = false,
  }) {
    if (input.isEmpty) {
      return Uint8List(0);
    }

    if (!ctrlActive && !altActive) {
      return Uint8List.fromList(utf8.encode(input));
    }

    final out = <int>[];
    for (final rune in input.runes) {
      if (altActive) {
        out.add(0x1b);
      }
      if (ctrlActive) {
        out.add(_toCtrlByte(rune));
      } else {
        out.addAll(utf8.encode(String.fromCharCode(rune)));
      }
    }
    return Uint8List.fromList(out);
  }

  static int _toCtrlByte(int rune) {
    final upper = String.fromCharCode(rune).toUpperCase().codeUnitAt(0);
    if (upper >= 0x40 && upper <= 0x5f) {
      return upper & 0x1f;
    }
    if (rune == 0x20) {
      return 0x00;
    }
    if (rune == 0x2f) {
      return 0x1f;
    }
    if (rune == 0x3f) {
      return 0x7f;
    }
    return rune & 0xff;
  }
}
