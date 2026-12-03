import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

@pragma('vm:entry-point')
void stermForegroundServiceCallback() {
  FlutterForegroundTask.setTaskHandler(_NoopSshKeepAliveHandler());
}

class _NoopSshKeepAliveHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

abstract interface class BackgroundKeepAliveService {
  Future<void> initialize();
  Future<void> syncActiveCounts({
    required int activeTerminals,
    required int activeSftp,
    required int activeTunnels,
  });
  Future<void> stopAll();
}

/// Manages the Android 14+ Foreground Service (`connectedDevice`) so active SSH,
/// SFTP, and tunnel transports stay alive while backgrounded and stop immediately at zero.
class AndroidForegroundKeepAliveService implements BackgroundKeepAliveService {
  bool _initialized = false;
  Future<void> _pending = Future.value();
  bool _notificationRequested = false;

  @override
  Future<void> initialize() async {
    if (_initialized ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'sterm_ssh_keepalive',
        channelName: 'Active SSH Sessions',
        channelDescription: 'Keeps active SSH shells, SFTP transfers, and port tunnels connected.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
    _initialized = true;
  }

  @override
  Future<void> syncActiveCounts({
    required int activeTerminals,
    required int activeSftp,
    required int activeTunnels,
  }) {
    _pending = _pending
        .then(
          (_) => _syncCounts(
            activeTerminals: activeTerminals,
            activeSftp: activeSftp,
            activeTunnels: activeTunnels,
          ),
        )
        .catchError((Object error) {
          debugPrint('Unable to update SSH foreground service: $error');
        });
    return _pending;
  }

  Future<void> _syncCounts({
    required int activeTerminals,
    required int activeSftp,
    required int activeTunnels,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    await initialize();
    final total = activeTerminals + activeSftp + activeTunnels;
    final running = await FlutterForegroundTask.isRunningService;
    if (total <= 0) {
      if (running) {
        await FlutterForegroundTask.stopService();
      }
      return;
    }

    final parts = <String>[
      if (activeTerminals > 0)
        '$activeTerminals ${activeTerminals == 1 ? "shell" : "shells"}',
      if (activeTunnels > 0)
        '$activeTunnels ${activeTunnels == 1 ? "tunnel" : "tunnels"}',
      if (activeSftp > 0) '$activeSftp SFTP',
    ];
    final summary = parts.join(' | ');
    if (running) {
      await FlutterForegroundTask.updateService(
        notificationTitle: 'STerm SSH active',
        notificationText: summary,
      );
    } else {
      if (!_notificationRequested) {
        _notificationRequested = true;
        await FlutterForegroundTask.requestNotificationPermission();
      }
      await FlutterForegroundTask.startService(
        serviceId: 4222,
        notificationIcon: const NotificationIcon(
          metaDataName: 'app.sterm.notification_icon',
        ),
        serviceTypes: const <ForegroundServiceTypes>[
          ForegroundServiceTypes.connectedDevice,
        ],
        notificationTitle: 'STerm SSH active',
        notificationText: summary,
        callback: stermForegroundServiceCallback,
      );
    }
  }

  @override
  Future<void> stopAll() =>
      syncActiveCounts(activeTerminals: 0, activeSftp: 0, activeTunnels: 0);
}

class NoopKeepAliveService implements BackgroundKeepAliveService {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> syncActiveCounts({
    required int activeTerminals,
    required int activeSftp,
    required int activeTunnels,
  }) async {}

  @override
  Future<void> stopAll() async {}
}
