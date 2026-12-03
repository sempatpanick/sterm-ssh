import 'package:flutter_riverpod/flutter_riverpod.dart';

sealed class ShellNavigationIntent {
  const ShellNavigationIntent();
}

final class ConnectHostTerminalIntent extends ShellNavigationIntent {
  const ConnectHostTerminalIntent(this.hostId);
  final String hostId;
}

final class OpenHostSftpIntent extends ShellNavigationIntent {
  const OpenHostSftpIntent(this.hostId);
  final String hostId;
}

final shellNavigationIntentProvider =
    NotifierProvider<ShellNavigationIntentController, ShellNavigationIntent?>(
      ShellNavigationIntentController.new,
    );

class ShellNavigationIntentController extends Notifier<ShellNavigationIntent?> {
  @override
  ShellNavigationIntent? build() => null;

  void requestTerminalForHost(String hostId) {
    state = ConnectHostTerminalIntent(hostId);
  }

  void requestSftpForHost(String hostId) {
    state = OpenHostSftpIntent(hostId);
  }

  void consume() {
    state = null;
  }
}
