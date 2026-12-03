import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/theme/host_terminal_theme.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_log_highlights.dart';
import 'package:xterm3/xterm.dart';

void main() {
  const host = HostEntity(
    id: 'h',
    label: 'host',
    hostname: 'local',
    username: '',
    groupId: 'child',
    updatedAt: 0,
  );
  const groups = [
    GroupEntity(
      id: 'child',
      name: 'child',
      parentId: 'parent',
      defaults: GroupDefaultsEntity(terminalTheme: 'nord', keepaliveSecs: 15),
      updatedAt: 0,
    ),
    GroupEntity(
      id: 'parent',
      name: 'parent',
      parentId: 'child',
      defaultUsername: 'ops',
      defaultCredentialId: 'key',
      defaults: GroupDefaultsEntity(
        terminalTheme: 'obsidian',
        keepaliveSecs: 60,
        logHighlights: ['ERROR'],
        jumpHostId: 'jump',
      ),
      updatedAt: 0,
    ),
  ];
  test(
    'closest group wins, ancestors fill unset defaults and cycles terminate',
    () {
      final effective = host.withGroupDefaults(groups);
      expect(effective.terminalTheme, 'nord');
      expect(effective.keepaliveSecs, 15);
      expect(effective.logHighlights, ['ERROR']);
      expect(effective.username, 'ops');
      expect(effective.credentialId, 'key');
      expect(effective.jumpHostId, 'jump');
      expect(host.terminalTheme, isNull);
      expect(host.inheritKeepalive, isTrue);
    },
  );
  test(
    'explicit zero keepalive and host styling survive group inheritance',
    () {
      final effective = host
          .copyWith(
            keepaliveSecs: 0,
            inheritKeepalive: false,
            terminalTheme: 'tokyo-night',
            logHighlights: ['PANIC'],
          )
          .withGroupDefaults(groups);
      expect(effective.keepaliveSecs, 0);
      expect(effective.terminalTheme, 'tokyo-night');
      expect(effective.logHighlights, ['PANIC']);
    },
  );
  test('parent group jump host participates in diagnostic hop chain', () {
    const jump = HostEntity(
      id: 'jump',
      label: 'jump',
      hostname: 'bastion',
      username: 'ops',
      updatedAt: 0,
    );
    expect(host.resolveHopChain([host, jump], groups).map((h) => h.id), [
      'jump',
      'h',
    ]);
  });
  test(
    'desktop theme aliases resolve and unknown themes preserve app fallback',
    () {
      final fallback = StermSurfaceTokens.obsidian.toTerminalTheme();
      expect(
        hostTerminalTheme('nord', fallback).background,
        const Color(0xFF2E3440),
      );
      expect(
        hostTerminalTheme('tokyo_night', fallback),
        hostTerminalTheme('tokyo-night', fallback),
      );
      expect(
        hostTerminalTheme('antigravity_light', fallback).foreground,
        const Color(0xFF1F1F1F),
      );
      expect(hostTerminalTheme('future-theme', fallback), same(fallback));
      expect(hostTerminalTheme(null, fallback), same(fallback));
    },
  );
  test('new log highlights remain visible after thousands of old matches', () {
    final terminal = Terminal(maxLines: 5000);
    final controller = TerminalController();
    final highlights = TerminalLogHighlights(terminal, controller);
    highlights.update(['ERROR']);
    for (var i = 0; i < 1200; i++) {
      terminal.write('ERROR $i\r\n');
    }
    highlights.refresh();
    expect(controller.searchHighlights, isNotEmpty);
    expect(controller.searchHighlights.last.p2.y, greaterThan(1100));
    highlights.setViewport(0, 10);
    highlights.refresh();
    expect(controller.searchHighlights.first.p1.y, 0);
    highlights.dispose();
    controller.dispose();
  });

  test('literal log markers handle Unicode and split output without changing bytes or selection', () async {
    final terminal = Terminal();
    final controller = TerminalController();
    final highlights = TerminalLogHighlights(terminal, controller);
    highlights.update(['[ERROR]', '\u8b66\u544a', 'e\u0301']);
    terminal.write('prefix [ERR');
    highlights.refresh();
    expect(controller.searchHighlights, isEmpty);
    terminal.write('OR] \u8b66\u544a e\u0301 lower [error]');
    final original = terminal.buffer.getText();
    highlights.refresh();
    expect(controller.searchHighlights, hasLength(3));
    final wide = controller.searchHighlights[1];
    expect(wide.p2.x - wide.p1.x, 4);
    final combining = controller.searchHighlights[2];
    expect(combining.p2.x - combining.p1.x, 1);
    expect(terminal.buffer.getText(), original);
    expect(controller.selection, isNull);
    terminal.write('\x1b[?1049h[ERROR]');
    highlights.refresh();
    expect(controller.searchHighlights, isEmpty);
    terminal.write('\x1b[?1049l');
    highlights.refresh();
    expect(controller.searchHighlights, hasLength(3));
    highlights.update([]);
    highlights.refresh();
    expect(controller.searchHighlights, isEmpty);
    highlights.dispose();
    controller.dispose();
  });
}
