import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/rust_error_mapper.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';
import 'package:sterm_mobile/features/terminal/domain/repositories/ssh_repository.dart';
import 'package:sterm_mobile/src/rust/api/app.dart' as app_api;
import 'package:sterm_mobile/src/rust/api/ssh.dart' as ssh_api;
import 'package:sterm_mobile/src/rust/types.dart';

class SshEventMapper {
  const SshEventMapper._();

  static HostKeyChallengeEntity hostKeyToDomain(HostKeyChallengeDto dto) {
    return HostKeyChallengeEntity(
      challengeId: dto.challengeId,
      hostname: dto.hostname,
      port: dto.port,
      algorithm: dto.algorithm,
      fingerprintSha256: dto.fingerprintSha256,
      publicKeyB64: dto.publicKeyB64,
      expectedFingerprint: dto.expectedFingerprint,
    );
  }

  static KbiChallengeEntity kbiToDomain(KbiChallengeDto dto) {
    return KbiChallengeEntity(
      challengeId: dto.challengeId,
      hostname: dto.hostname,
      port: dto.port,
      username: dto.username,
      name: dto.name,
      instructions: dto.instructions,
      prompts: dto.prompts
          .map((p) => KbiPromptItemEntity(prompt: p.prompt, echo: p.echo))
          .toList(growable: false),
    );
  }

  static TerminalSessionEvent toDomain(SshSessionEventDto dto) {
    return switch (dto) {
      SshSessionEventDto_StageChanged(:final endpoint, :final stage) =>
        TerminalStageChangedEvent(endpoint: endpoint, stage: stage),
      SshSessionEventDto_HostKeyPrompt(:final challenge) =>
        TerminalHostKeyPromptEvent(hostKeyToDomain(challenge)),
      SshSessionEventDto_KbiPrompt(:final challenge) => TerminalKbiPromptEvent(
        kbiToDomain(challenge),
      ),
      SshSessionEventDto_Connected(
        :final sessionId,
        :final hostId,
        :final label,
        :final hostname,
        :final port,
        :final username,
      ) =>
        TerminalConnectedEvent(
          sessionId: sessionId,
          hostId: hostId,
          label: label,
          hostname: hostname,
          port: port,
          username: username,
        ),
      SshSessionEventDto_Output(:final data) => TerminalOutputEvent(data),
      SshSessionEventDto_Closed(:final reason) => TerminalClosedEvent(reason),
      SshSessionEventDto_Failed(
        :final stage,
        :final endpoint,
        :final message,
        :final redactedReport,
        :final isAuthError,
      ) =>
        TerminalFailedEvent(
          stage: stage,
          endpoint: endpoint,
          message: message,
          redactedReport: redactedReport,
          isAuthError: isAuthError,
        ),
    };
  }
}

class RustSshRepository implements SshRepository {
  const RustSshRepository();

  @override
  Stream<TerminalSessionEvent> watchConnectionEvents() =>
      ssh_api.subscribeConnectionEvents().map(SshEventMapper.toDomain);

  @override
  Stream<TerminalSessionEvent> connectHost({
    required String hostId,
    required int cols,
    required int rows,
    String? overridePassword,
  }) {
    return ssh_api
        .connectHost(
          hostId: hostId,
          cols: cols,
          rows: rows,
          overridePassword: overridePassword,
        )
        .map(SshEventMapper.toDomain);
  }

  @override
  Future<Result<void>> sendTerminalBytes({
    required String sessionId,
    required List<int> bytes,
  }) => guardRustCall(
    () => ssh_api.sendTerminalInput(sessionId: sessionId, bytes: bytes),
  );

  @override
  Future<Result<void>> resizeTerminal({
    required String sessionId,
    required int cols,
    required int rows,
  }) => guardRustCall(
    () => ssh_api.resizeTerminal(sessionId: sessionId, cols: cols, rows: rows),
  );

  @override
  Future<Result<void>> disconnectSession(String sessionId) =>
      guardRustCall(() => ssh_api.disconnectSession(sessionId: sessionId));

  @override
  Future<Result<bool>> isSessionAlive(String sessionId) =>
      guardRustCall(() => ssh_api.isSessionAlive(sessionId: sessionId));

  @override
  Future<Result<bool>> resolveHostKey({
    required String challengeId,
    required bool accept,
  }) => guardRustCall(
    () => ssh_api.resolveHostKey(challengeId: challengeId, accept: accept),
  );

  @override
  Future<Result<bool>> resolveKbi({
    required String challengeId,
    List<String>? answers,
  }) => guardRustCall(
    () => ssh_api.resolveKbi(challengeId: challengeId, answers: answers),
  );

  @override
  Future<Result<ActiveKeepAliveCountsEntity>> activeKeepAliveCounts() =>
      guardRustCall(() async {
        final dto = await app_api.activeKeepaliveCounts();
        return ActiveKeepAliveCountsEntity(
          activeTerminals: dto.activeTerminals.toInt(),
          activeSftp: dto.activeSftp.toInt(),
          activeTunnels: dto.activeTunnels.toInt(),
        );
      });
}
