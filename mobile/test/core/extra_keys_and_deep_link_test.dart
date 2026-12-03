import 'package:flutter_test/flutter_test.dart';
import 'package:sterm_mobile/core/router/ssh_deep_link.dart';
import 'package:sterm_mobile/core/utils/extra_keys_encoder.dart';
import 'package:sterm_mobile/core/utils/formatters.dart';

void main() {
  group('ExtraKeysEncoder', () {
    test('encodes Ctrl+c and dedicated Ctrl actions into control bytes', () {
      expect(
        ExtraKeysEncoder.encodeText('c', ctrlActive: true),
        equals(<int>[0x03]),
      );
      expect(
        ExtraKeysEncoder.encodeAction(ExtraKeyAction.ctrlC),
        equals(<int>[0x03]),
      );
      expect(
        ExtraKeysEncoder.encodeAction(ExtraKeyAction.ctrlD),
        equals(<int>[0x04]),
      );
    });

    test('encodes Alt+key with leading ESC and VT100 arrow sequences', () {
      expect(
        ExtraKeysEncoder.encodeText('f', altActive: true),
        equals(<int>[0x1b, 0x66]),
      );
      expect(
        ExtraKeysEncoder.encodeAction(ExtraKeyAction.arrowUp),
        equals(<int>[0x1b, 0x5b, 0x41]),
      );
      expect(
        ExtraKeysEncoder.encodeAction(ExtraKeyAction.pageDown),
        equals(<int>[0x1b, 0x5b, 0x36, 0x7e]),
      );
    });
  });

  group('Formatters and ssh:// deep links', () {
    test('formats byte counts and Unix permission bits cleanly', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(2048), '2.0 KiB');
      expect(formatUnixModeOctal(0x1ed), '0755');
      expect(formatUnixModeRwx(0x1ed), 'rwxr-xr-x');
    });

    test('rejects invalid ports and password-bearing or command links', () {
      for (final value in [
        'ssh://host:65536',
        'ssh://user:secret@host',
        'ssh://host/rm',
      ]) {
        expect(parseSshDeepLinkUri(Uri.parse(value)), isNull);
      }
      expect(
        parseSshDeepLinkUri(Uri.parse('ssh://ops%20team@host'))?.username,
        'ops team',
      );
    });

    test('parses ssh://[user@]host[:port] URIs safely', () {
      final parsed = parseSshDeepLinkUri(
        Uri.parse('ssh://ubuntu@prod-db.internal:2222'),
      );
      expect(parsed, isNotNull);
      expect(parsed!.username, 'ubuntu');
      expect(parsed.hostname, 'prod-db.internal');
      expect(parsed.port, 2222);

      final defaultPort = parseSshDeepLinkUri(Uri.parse('ssh://10.0.0.5'));
      expect(defaultPort?.port, 22);
      expect(defaultPort?.username, isNull);
    });
  });
}
