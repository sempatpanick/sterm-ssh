import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';

abstract interface class SshRepository {
  Stream<TerminalSessionEvent> watchConnectionEvents();

  Stream<TerminalSessionEvent> connectHost({
    required String hostId,
    required int cols,
    required int rows,
    String? overridePassword,
  });

  Future<Result<void>> sendTerminalBytes({
    required String sessionId,
    required List<int> bytes,
  });

  Future<Result<void>> resizeTerminal({
    required String sessionId,
    required int cols,
    required int rows,
  });

  Future<Result<void>> disconnectSession(String sessionId);

  Future<Result<bool>> isSessionAlive(String sessionId);

  Future<Result<bool>> resolveHostKey({
    required String challengeId,
    required bool accept,
  });

  Future<Result<bool>> resolveKbi({
    required String challengeId,
    List<String>? answers,
  });

  Future<Result<ActiveKeepAliveCountsEntity>> activeKeepAliveCounts();
}

class ConnectHostSession {
  const ConnectHostSession(this._repo);
  final SshRepository _repo;

  Stream<TerminalSessionEvent> call({
    required String hostId,
    required int cols,
    required int rows,
    String? overridePassword,
  }) => _repo.connectHost(
    hostId: hostId,
    cols: cols.clamp(20, 500),
    rows: rows.clamp(5, 250),
    overridePassword: overridePassword,
  );
}

class SendTerminalBytes {
  const SendTerminalBytes(this._repo);
  final SshRepository _repo;

  Future<Result<void>> call({
    required String sessionId,
    required List<int> bytes,
  }) => _repo.sendTerminalBytes(sessionId: sessionId, bytes: bytes);
}

class ResizeTerminal {
  const ResizeTerminal(this._repo);
  final SshRepository _repo;

  Future<Result<void>> call({
    required String sessionId,
    required int cols,
    required int rows,
  }) => _repo.resizeTerminal(
    sessionId: sessionId,
    cols: cols.clamp(20, 500),
    rows: rows.clamp(5, 250),
  );
}

class DisconnectSession {
  const DisconnectSession(this._repo);
  final SshRepository _repo;

  Future<Result<void>> call(String sessionId) =>
      _repo.disconnectSession(sessionId);
}

class CheckSessionAlive {
  const CheckSessionAlive(this._repo);
  final SshRepository _repo;

  Future<Result<bool>> call(String sessionId) =>
      _repo.isSessionAlive(sessionId);
}

class ResolveHostKeyChallenge {
  const ResolveHostKeyChallenge(this._repo);
  final SshRepository _repo;

  Future<Result<bool>> call({
    required String challengeId,
    required bool accept,
  }) => _repo.resolveHostKey(challengeId: challengeId, accept: accept);
}

class ResolveKbiChallenge {
  const ResolveKbiChallenge(this._repo);
  final SshRepository _repo;

  Future<Result<bool>> call({
    required String challengeId,
    List<String>? answers,
  }) => _repo.resolveKbi(challengeId: challengeId, answers: answers);
}

class GetActiveKeepAliveCounts {
  const GetActiveKeepAliveCounts(this._repo);
  final SshRepository _repo;

  Future<Result<ActiveKeepAliveCountsEntity>> call() =>
      _repo.activeKeepAliveCounts();
}
