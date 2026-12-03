import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/background_keep_alive_service.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';
import 'package:sterm_mobile/features/terminal/domain/repositories/ssh_repository.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_sessions_controller.dart';

class _SshRepository extends Mock implements SshRepository {}

void main() {
  const host = HostEntity(
    id: 'host',
    label: 'test',
    hostname: 'localhost',
    username: 'test',
    updatedAt: 0,
  );
  const connected = TerminalConnectedEvent(
    sessionId: 'session',
    hostId: 'host',
    label: 'test',
    hostname: 'localhost',
    port: 22,
    username: 'test',
  );
  late _SshRepository repository;
  late StreamController<TerminalSessionEvent> events;
  late ProviderContainer container;
  late TerminalSessionsController controller;

  setUp(() {
    repository = _SshRepository();
    events = StreamController<TerminalSessionEvent>(sync: true);
    when(
      () => repository.connectHost(
        hostId: any(named: 'hostId'),
        cols: any(named: 'cols'),
        rows: any(named: 'rows'),
        overridePassword: any(named: 'overridePassword'),
      ),
    ).thenAnswer((_) => events.stream);
    when(() => repository.activeKeepAliveCounts()).thenAnswer(
      (_) async => const Success(
        ActiveKeepAliveCountsEntity(
          activeTerminals: 1,
          activeSftp: 0,
          activeTunnels: 0,
        ),
      ),
    );
    when(() => repository.disconnectSession(any()))
        .thenAnswer((_) async => const Success<void>(null));
    container = ProviderContainer(
      overrides: [
        sshRepositoryProvider.overrideWithValue(repository),
        backgroundKeepAliveServiceProvider.overrideWithValue(
          NoopKeepAliveService(),
        ),
      ],
    );
    controller = container.read(terminalSessionsControllerProvider.notifier);
  });

  tearDown(() async {
    container.dispose();
    await events.close();
  });

  test(
    'renders output before the SSH stream closes, including split UTF-8',
    () async {
      await controller.openHostSession(host);
      events.add(connected);
      final terminal = container
          .read(terminalSessionsControllerProvider)
          .activeTab!
          .terminal;
      events.add(
        TerminalOutputEvent(Uint8List.fromList(utf8.encode('prompt> '))),
      );
      expect(terminal.buffer.getText(), contains('prompt> '));
      final bytes = utf8.encode('€');
      events.add(TerminalOutputEvent(Uint8List.fromList(bytes.sublist(0, 2))));
      expect(terminal.buffer.getText(), isNot(contains('�')));
      events.add(TerminalOutputEvent(Uint8List.fromList(bytes.sublist(2))));
      expect(terminal.buffer.getText(), contains('prompt> €'));
      await Future<void>.delayed(Duration.zero);
    },
  );

  test('stream completion marks a connected tab disconnected', () async {
    await controller.openHostSession(host);
    events.add(connected);
    await events.close();
    expect(
      container.read(terminalSessionsControllerProvider).activeTab!.status,
      TerminalTabConnectionState.disconnected,
    );
    await Future<void>.delayed(Duration.zero);
  });

  test('closing a tab rejects pending authentication challenges', () async {
    when(() => repository.resolveHostKey(challengeId: 'pending', accept: false))
        .thenAnswer((_) async => const Success(true));
    await controller.openHostSession(host);
    events.add(
      const TerminalHostKeyPromptEvent(
        HostKeyChallengeEntity(
          challengeId: 'pending',
          hostname: 'localhost',
          port: 22,
          algorithm: 'ssh-ed25519',
          fingerprintSha256: 'SHA256:test',
          publicKeyB64: 'test',
        ),
      ),
    );
    final tab = container.read(terminalSessionsControllerProvider).activeTab!;
    await controller.closeTab(tab.tabId);
    verify(
      () => repository.resolveHostKey(challengeId: 'pending', accept: false),
    ).called(1);
    expect(container.read(challengeQueueControllerProvider), isEmpty);
  });

  test('reconnect closes the old session and clears failure details', () async {
    await controller.openHostSession(host);
    events.add(connected);
    events.add(
      const TerminalFailedEvent(
        stage: 'read',
        endpoint: 'host',
        message: 'failed',
        redactedReport: 'old report',
        isAuthError: true,
      ),
    );
    final oldTab = container
        .read(terminalSessionsControllerProvider)
        .activeTab!;
    final nextEvents = StreamController<TerminalSessionEvent>(sync: true);
    when(
      () => repository.connectHost(
        hostId: any(named: 'hostId'),
        cols: any(named: 'cols'),
        rows: any(named: 'rows'),
        overridePassword: any(named: 'overridePassword'),
      ),
    ).thenAnswer((_) => nextEvents.stream);
    await controller.reconnectTab(oldTab.tabId);
    final tab = container.read(terminalSessionsControllerProvider).activeTab!;
    verify(() => repository.disconnectSession('session')).called(1);
    expect(tab.sessionId, isNull);
    expect(tab.errorSummary, isNull);
    expect(tab.redactedReport, isNull);
    expect(tab.isAuthFailure, isFalse);
    nextEvents.add(
      TerminalOutputEvent(Uint8List.fromList(utf8.encode('new session'))),
    );
    expect(tab.terminal.buffer.getText(), contains('new session'));
    await nextEvents.close();
    await Future<void>.delayed(Duration.zero);
  });
}
