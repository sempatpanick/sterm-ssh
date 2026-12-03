import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/settings/presentation/controllers/settings_controller.dart';
import 'package:sterm_mobile/core/utils/extra_keys_encoder.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';
import 'package:xterm3/xterm.dart';

enum TerminalTabConnectionState { connecting, connected, disconnected, failed }

const Object _unchanged = Object();

class _TerminalOutputSink implements Sink<String> {
  _TerminalOutputSink(this.terminal);

  final Terminal terminal;

  @override
  void add(String data) => terminal.write(data);

  @override
  void close() {}
}

class ExtraKeysState {
  const ExtraKeysState({this.ctrlLocked = false, this.altLocked = false});

  final bool ctrlLocked;
  final bool altLocked;

  ExtraKeysState copyWith({bool? ctrlLocked, bool? altLocked}) {
    return ExtraKeysState(
      ctrlLocked: ctrlLocked ?? this.ctrlLocked,
      altLocked: altLocked ?? this.altLocked,
    );
  }
}

final extraKeysControllerProvider =
    NotifierProvider<ExtraKeysController, ExtraKeysState>(
      ExtraKeysController.new,
    );

class ExtraKeysController extends Notifier<ExtraKeysState> {
  @override
  ExtraKeysState build() => const ExtraKeysState();

  void toggleCtrl() => state = state.copyWith(ctrlLocked: !state.ctrlLocked);
  void toggleAlt() => state = state.copyWith(altLocked: !state.altLocked);
  void resetModifiers() => state = const ExtraKeysState();
}

/// Strict FIFO queue for multi-hop ProxyJump TOFU/MITM host-key challenges and 2FA KBI prompts.
final challengeQueueControllerProvider =
    NotifierProvider<ChallengeQueueController, List<PendingAuthChallenge>>(
      ChallengeQueueController.new,
    );

class ChallengeQueueController extends Notifier<List<PendingAuthChallenge>> {
  @override
  List<PendingAuthChallenge> build() => const <PendingAuthChallenge>[];

  void clear() => state = const [];

  void enqueue(PendingAuthChallenge item) {
    if (state.any((c) => c.challengeId == item.challengeId)) {
      return;
    }
    state = <PendingAuthChallenge>[...state, item];
  }

  Future<void> removeForTab(String tabId) async {
    final pending = state.where((c) => c.tabId == tabId).toList();
    state = state.where((c) => c.tabId != tabId).toList(growable: false);
    for (final challenge in pending) {
      switch (challenge) {
        case PendingHostKeyChallenge():
          await ref.read(resolveHostKeyChallengeProvider)(
            challengeId: challenge.challengeId,
            accept: false,
          );
        case PendingKbiChallenge():
          await ref.read(resolveKbiChallengeProvider)(
            challengeId: challenge.challengeId,
            answers: null,
          );
      }
    }
  }

  Future<void> resolveFrontHostKey({required bool accept}) async {
    final front = state.firstOrNull;
    if (front is! PendingHostKeyChallenge) return;
    state = state.sublist(1);
    await ref.read(resolveHostKeyChallengeProvider)(
      challengeId: front.challenge.challengeId,
      accept: accept,
    );
    if (accept) {
      await ref.read(vaultSnapshotControllerProvider.notifier).reload();
    }
  }

  Future<void> resolveFrontKbi(List<String>? answers) async {
    final front = state.firstOrNull;
    if (front is! PendingKbiChallenge) return;
    state = state.sublist(1);
    await ref.read(resolveKbiChallengeProvider)(
      challengeId: front.challenge.challengeId,
      answers: answers,
    );
  }
}

class TerminalSessionTab {
  TerminalSessionTab({
    required this.tabId,
    required this.host,
    required this.terminal,
    required this.terminalController,
    this.sessionId,
    this.status = TerminalTabConnectionState.connecting,
    this.stageLabel = 'Initializing SSH handshake...',
    this.errorSummary,
    this.redactedReport,
    this.isAuthFailure = false,
    this.manuallyDisconnected = false,
  });

  final String tabId;
  final HostEntity host;
  final Terminal terminal;
  final TerminalController terminalController;
  final String? sessionId;
  final TerminalTabConnectionState status;
  final String stageLabel;
  final String? errorSummary;
  final String? redactedReport;
  final bool isAuthFailure;
  final bool manuallyDisconnected;

  TerminalSessionTab copyWith({
    Object? sessionId = _unchanged,
    TerminalTabConnectionState? status,
    String? stageLabel,
    Object? errorSummary = _unchanged,
    Object? redactedReport = _unchanged,
    bool? isAuthFailure,
    bool? manuallyDisconnected,
  }) {
    return TerminalSessionTab(
      tabId: tabId,
      host: host,
      terminal: terminal,
      terminalController: terminalController,
      sessionId: identical(sessionId, _unchanged)
          ? this.sessionId
          : sessionId as String?,
      status: status ?? this.status,
      stageLabel: stageLabel ?? this.stageLabel,
      errorSummary: identical(errorSummary, _unchanged)
          ? this.errorSummary
          : errorSummary as String?,
      redactedReport: identical(redactedReport, _unchanged)
          ? this.redactedReport
          : redactedReport as String?,
      isAuthFailure: isAuthFailure ?? this.isAuthFailure,
      manuallyDisconnected: manuallyDisconnected ?? this.manuallyDisconnected,
    );
  }
}

class TerminalWorkspaceState {
  const TerminalWorkspaceState({
    this.tabs = const <TerminalSessionTab>[],
    this.activeTabId,
  });

  final List<TerminalSessionTab> tabs;
  final String? activeTabId;

  TerminalSessionTab? get activeTab =>
      tabs.where((t) => t.tabId == activeTabId).firstOrNull ?? tabs.firstOrNull;
}

final terminalSessionsControllerProvider =
    NotifierProvider<TerminalSessionsController, TerminalWorkspaceState>(
      TerminalSessionsController.new,
    );

class TerminalSessionsController extends Notifier<TerminalWorkspaceState> {
  final Map<String, StreamSubscription<TerminalSessionEvent>> _subscriptions =
      <String, StreamSubscription<TerminalSessionEvent>>{};
  final Map<String, ByteConversionSink> _utf8Sinks =
      <String, ByteConversionSink>{};

  @override
  TerminalWorkspaceState build() {
    ref.onDispose(() {
      for (final sub in _subscriptions.values) {
        sub.cancel();
      }
      _subscriptions.clear();
      _utf8Sinks.clear();
    });
    return const TerminalWorkspaceState();
  }

  Future<void> _syncKeepAlive() async {
    final res = await ref.read(getActiveKeepAliveCountsProvider)();
    if (res is Success<ActiveKeepAliveCountsEntity>) {
      await ref
          .read(backgroundKeepAliveServiceProvider)
          .syncActiveCounts(
            activeTerminals: res.value.activeTerminals,
            activeSftp: res.value.activeSftp,
            activeTunnels: res.value.activeTunnels,
          );
    }
  }

  Future<void> openHostSession(
    HostEntity host, {
    String? overridePassword,
  }) async {
    final tabId = 'tab-${DateTime.now().microsecondsSinceEpoch}';
    late final Terminal terminal;
    terminal = Terminal(
      maxLines: 5000,
      onOutput: (String text) {
        final tab = state.tabs.where((t) => t.tabId == tabId).firstOrNull;
        final sid = tab?.sessionId;
        if (sid == null ||
            tab?.status != TerminalTabConnectionState.connected) {
          return;
        }
        final mods = ref.read(extraKeysControllerProvider);
        final bytes = ExtraKeysEncoder.encodeText(
          text,
          ctrlActive: mods.ctrlLocked,
          altActive: mods.altLocked,
        );
        if (mods.ctrlLocked || mods.altLocked) {
          ref.read(extraKeysControllerProvider.notifier).resetModifiers();
        }
        ref.read(sendTerminalBytesProvider)(sessionId: sid, bytes: bytes);
      },
      onResize: (int cols, int rows, int _, int _) {
        final tab = state.tabs.where((t) => t.tabId == tabId).firstOrNull;
        final sid = tab?.sessionId;
        if (sid != null &&
            tab?.status == TerminalTabConnectionState.connected) {
          ref.read(resizeTerminalProvider)(
            sessionId: sid,
            cols: cols,
            rows: rows,
          );
        }
      },
    );

    final chunkedDecoder = const Utf8Decoder(allowMalformed: true)
        .startChunkedConversion(
          StringConversionSink.from(_TerminalOutputSink(terminal)),
        );
    _utf8Sinks[tabId] = chunkedDecoder;

    final newTab = TerminalSessionTab(
      tabId: tabId,
      host: host,
      terminal: terminal,
      terminalController: TerminalController(),
    );

    state = TerminalWorkspaceState(
      tabs: <TerminalSessionTab>[...state.tabs, newTab],
      activeTabId: tabId,
    );

    _startStreamForTab(
      tabId: tabId,
      host: host,
      cols: terminal.viewWidth > 0 ? terminal.viewWidth : 80,
      rows: terminal.viewHeight > 0 ? terminal.viewHeight : 24,
      overridePassword: overridePassword,
    );
  }

  void _startStreamForTab({
    required String tabId,
    required HostEntity host,
    required int cols,
    required int rows,
    String? overridePassword,
  }) {
    _subscriptions[tabId]?.cancel();
    final stream = ref.read(connectHostSessionProvider)(
      hostId: host.id,
      cols: cols,
      rows: rows,
      overridePassword: overridePassword,
    );

    _subscriptions[tabId] = stream.listen(
      (event) => _handleEvent(tabId, event),
      onError: (Object error) {
        _utf8Sinks.remove(tabId)?.close();
        _updateTab(
          tabId,
          (t) => t.copyWith(
            status: TerminalTabConnectionState.failed,
            errorSummary: error.toString(),
          ),
        );
        _syncKeepAlive();
      },
      onDone: () {
        _utf8Sinks.remove(tabId)?.close();
        final tab = state.tabs.where((t) => t.tabId == tabId).firstOrNull;
        if (tab != null &&
            (tab.status == TerminalTabConnectionState.connected ||
                tab.status == TerminalTabConnectionState.connecting)) {
          _updateTab(
            tabId,
            (t) => t.copyWith(
              status: TerminalTabConnectionState.disconnected,
              stageLabel: 'Connection closed',
            ),
          );
          _syncKeepAlive();
        }
      },
    );
  }

  void _handleEvent(String tabId, TerminalSessionEvent event) {
    switch (event) {
      case TerminalStageChangedEvent(:final endpoint, :final stage):
        _updateTab(tabId, (t) => t.copyWith(stageLabel: '$endpoint: $stage'));
      case TerminalHostKeyPromptEvent(:final challenge):
        ref
            .read(challengeQueueControllerProvider.notifier)
            .enqueue(
              PendingHostKeyChallenge(tabId: tabId, challenge: challenge),
            );
      case TerminalKbiPromptEvent(:final challenge):
        ref
            .read(challengeQueueControllerProvider.notifier)
            .enqueue(PendingKbiChallenge(tabId: tabId, challenge: challenge));
      case TerminalConnectedEvent(:final sessionId):
        _updateTab(
          tabId,
          (t) => t.copyWith(
            sessionId: sessionId,
            status: TerminalTabConnectionState.connected,
            stageLabel: 'Connected',
            errorSummary: null,
            redactedReport: null,
            isAuthFailure: false,
          ),
        );
        ref.read(appToastServiceProvider).success('SSH connected');
        _syncKeepAlive();
      case TerminalOutputEvent(:final data):
        final sink = _utf8Sinks[tabId];
        if (sink != null) {
          sink.add(data);
        } else {
          final tab = state.tabs.where((t) => t.tabId == tabId).firstOrNull;
          tab?.terminal.write(utf8.decode(data, allowMalformed: true));
        }
      case TerminalClosedEvent(:final reason):
        _utf8Sinks.remove(tabId)?.close();
        _updateTab(
          tabId,
          (t) => t.copyWith(
            status: TerminalTabConnectionState.disconnected,
            stageLabel: reason,
          ),
        );
        _syncKeepAlive();
      case TerminalFailedEvent(
        :final stage,
        :final endpoint,
        :final message,
        :final redactedReport,
        :final isAuthError,
      ):
        _updateTab(
          tabId,
          (t) => t.copyWith(
            status: TerminalTabConnectionState.failed,
            stageLabel: '$endpoint failed at $stage',
            errorSummary: message,
            redactedReport: redactedReport,
            isAuthFailure: isAuthError,
          ),
        );
        _syncKeepAlive();
    }
  }

  Future<void> disconnectTab(String tabId) async {
    final tab = state.tabs.where((t) => t.tabId == tabId).firstOrNull;
    if (tab == null) return;
    await _subscriptions.remove(tabId)?.cancel();
    await ref
        .read(challengeQueueControllerProvider.notifier)
        .removeForTab(tabId);
    if (tab.sessionId != null) {
      await ref.read(disconnectSessionProvider)(tab.sessionId!);
    }
    _utf8Sinks.remove(tabId)?.close();
    _updateTab(
      tabId,
      (t) => t.copyWith(
        sessionId: null,
        status: TerminalTabConnectionState.disconnected,
        manuallyDisconnected: true,
        stageLabel: 'Disconnected by you',
      ),
    );
    await _syncKeepAlive();
  }

  Future<void> reconnectTab(String tabId, {String? overridePassword}) async {
    final tab = state.tabs.where((t) => t.tabId == tabId).firstOrNull;
    if (tab == null) return;
    await _subscriptions.remove(tabId)?.cancel();
    await ref
        .read(challengeQueueControllerProvider.notifier)
        .removeForTab(tabId);
    if (tab.sessionId != null) {
      await ref.read(disconnectSessionProvider)(tab.sessionId!);
    }
    _utf8Sinks.remove(tabId)?.close();
    _utf8Sinks[tabId] = const Utf8Decoder(allowMalformed: true)
        .startChunkedConversion(
          StringConversionSink.from(_TerminalOutputSink(tab.terminal)),
        );
    tab.terminal.write(
      '\r\n\x1b[36m[Reconnecting to ${tab.host.endpointDisplay}...]\x1b[0m\r\n',
    );
    _updateTab(
      tabId,
      (t) => t.copyWith(
        status: TerminalTabConnectionState.connecting,
        sessionId: null,
        stageLabel: 'Reconnecting...',
        manuallyDisconnected: false,
        errorSummary: null,
        redactedReport: null,
        isAuthFailure: false,
      ),
    );
    _startStreamForTab(
      tabId: tabId,
      host: tab.host,
      cols: tab.terminal.viewWidth > 0 ? tab.terminal.viewWidth : 80,
      rows: tab.terminal.viewHeight > 0 ? tab.terminal.viewHeight : 24,
      overridePassword: overridePassword,
    );
  }

  Future<void> sendExtraKey(ExtraKeyAction action) async {
    final active = state.activeTab;
    final sid = active?.sessionId;
    if (sid == null || active?.status != TerminalTabConnectionState.connected) {
      return;
    }
    final mods = ref.read(extraKeysControllerProvider);
    final bytes = ExtraKeysEncoder.encodeAction(
      action,
      ctrlActive: mods.ctrlLocked,
      altActive: mods.altLocked,
    );
    if (mods.ctrlLocked || mods.altLocked) {
      ref.read(extraKeysControllerProvider.notifier).resetModifiers();
    }
    await ref.read(sendTerminalBytesProvider)(sessionId: sid, bytes: bytes);
  }

  Future<void> sendRawString(String text) async {
    final active = state.activeTab;
    final sid = active?.sessionId;
    if (sid == null || active?.status != TerminalTabConnectionState.connected) {
      return;
    }
    final bytes = Uint8List.fromList(utf8.encode(text));
    await ref.read(sendTerminalBytesProvider)(sessionId: sid, bytes: bytes);
  }

  void selectTab(String tabId) {
    state = TerminalWorkspaceState(tabs: state.tabs, activeTabId: tabId);
  }

  Future<void> closeTab(String tabId) async {
    final tab = state.tabs.where((t) => t.tabId == tabId).firstOrNull;
    await _subscriptions.remove(tabId)?.cancel();
    _utf8Sinks.remove(tabId)?.close();
    await ref
        .read(challengeQueueControllerProvider.notifier)
        .removeForTab(tabId);
    if (tab?.sessionId != null) {
      await ref.read(disconnectSessionProvider)(tab!.sessionId!);
    }
    final remaining = state.tabs
        .where((t) => t.tabId != tabId)
        .toList(growable: false);
    state = TerminalWorkspaceState(
      tabs: remaining,
      activeTabId: state.activeTabId == tabId
          ? remaining.lastOrNull?.tabId
          : state.activeTabId,
    );
    await _syncKeepAlive();
  }

  /// Checks session liveness when resuming on iOS/Android so suspended sockets show the Reconnect banner.
  bool _checkingHealth = false;
  Future<void> verifySessionsOnResume() async {
    if (_checkingHealth || state.tabs.isEmpty) return;
    _checkingHealth = true;
    try {
      for (final tab in state.tabs) {
        if (tab.status == TerminalTabConnectionState.connected &&
            tab.sessionId != null) {
          final res = await ref.read(checkSessionAliveProvider)(tab.sessionId!);
          if (res is Success<bool> && !res.value) {
            _updateTab(
              tab.tabId,
              (t) => t.copyWith(
                status: TerminalTabConnectionState.disconnected,
                stageLabel: 'Connection lost. Tap to reconnect',
              ),
            );
          }
        }
      }
      if ((ref.read(settingsControllerProvider).value?.autoReconnect ??
              false) &&
          (ref.read(vaultStatusControllerProvider).value?.unlocked ?? false)) {
        for (final tab in state.tabs.toList()) {
          if (tab.status == TerminalTabConnectionState.disconnected &&
              !tab.manuallyDisconnected) {
            await reconnectTab(tab.tabId);
          }
        }
      }
      await _syncKeepAlive();
    } finally {
      _checkingHealth = false;
    }
  }

  void _updateTab(
    String tabId,
    TerminalSessionTab Function(TerminalSessionTab current) updater,
  ) {
    state = TerminalWorkspaceState(
      tabs: state.tabs
          .map((t) => t.tabId == tabId ? updater(t) : t)
          .toList(growable: false),
      activeTabId: state.activeTabId,
    );
  }
}
