import 'dart:typed_data';

class HostKeyChallengeEntity {
  const HostKeyChallengeEntity({
    required this.challengeId,
    required this.hostname,
    required this.port,
    required this.algorithm,
    required this.fingerprintSha256,
    required this.publicKeyB64,
    this.expectedFingerprint,
  });

  final String challengeId;
  final String hostname;
  final int port;
  final String algorithm;
  final String fingerprintSha256;
  final String publicKeyB64;
  final String? expectedFingerprint;

  bool get isMitmWarning =>
      expectedFingerprint != null && expectedFingerprint!.isNotEmpty;

  String get endpointDisplay => port == 22 ? hostname : '$hostname:$port';
}

class KbiPromptItemEntity {
  const KbiPromptItemEntity({required this.prompt, required this.echo});

  final String prompt;
  final bool echo;
}

class KbiChallengeEntity {
  const KbiChallengeEntity({
    required this.challengeId,
    required this.hostname,
    required this.port,
    required this.username,
    required this.name,
    required this.instructions,
    required this.prompts,
  });

  final String challengeId;
  final String hostname;
  final int port;
  final String username;
  final String name;
  final String instructions;
  final List<KbiPromptItemEntity> prompts;

  String get endpointDisplay =>
      port == 22 ? '$username@$hostname' : '$username@$hostname:$port';
}

sealed class PendingAuthChallenge {
  const PendingAuthChallenge({required this.tabId});
  final String tabId;

  String get challengeId;
}

final class PendingHostKeyChallenge extends PendingAuthChallenge {
  const PendingHostKeyChallenge({
    required super.tabId,
    required this.challenge,
  });

  final HostKeyChallengeEntity challenge;

  @override
  String get challengeId => challenge.challengeId;
}

final class PendingKbiChallenge extends PendingAuthChallenge {
  const PendingKbiChallenge({required super.tabId, required this.challenge});

  final KbiChallengeEntity challenge;

  @override
  String get challengeId => challenge.challengeId;
}

sealed class TerminalSessionEvent {
  const TerminalSessionEvent();
}

final class TerminalStageChangedEvent extends TerminalSessionEvent {
  const TerminalStageChangedEvent({
    required this.endpoint,
    required this.stage,
  });
  final String endpoint;
  final String stage;
}

final class TerminalHostKeyPromptEvent extends TerminalSessionEvent {
  const TerminalHostKeyPromptEvent(this.challenge);
  final HostKeyChallengeEntity challenge;
}

final class TerminalKbiPromptEvent extends TerminalSessionEvent {
  const TerminalKbiPromptEvent(this.challenge);
  final KbiChallengeEntity challenge;
}

final class TerminalConnectedEvent extends TerminalSessionEvent {
  const TerminalConnectedEvent({
    required this.sessionId,
    required this.hostId,
    required this.label,
    required this.hostname,
    required this.port,
    required this.username,
  });

  final String sessionId;
  final String hostId;
  final String label;
  final String hostname;
  final int port;
  final String username;
}

final class TerminalOutputEvent extends TerminalSessionEvent {
  const TerminalOutputEvent(this.data);
  final Uint8List data;
}

final class TerminalClosedEvent extends TerminalSessionEvent {
  const TerminalClosedEvent(this.reason);
  final String reason;
}

final class TerminalFailedEvent extends TerminalSessionEvent {
  const TerminalFailedEvent({
    required this.stage,
    required this.endpoint,
    required this.message,
    required this.redactedReport,
    required this.isAuthError,
  });

  final String stage;
  final String endpoint;
  final String message;
  final String redactedReport;
  final bool isAuthError;
}

class ActiveKeepAliveCountsEntity {
  const ActiveKeepAliveCountsEntity({
    required this.activeTerminals,
    required this.activeSftp,
    required this.activeTunnels,
  });

  final int activeTerminals;
  final int activeSftp;
  final int activeTunnels;
}
