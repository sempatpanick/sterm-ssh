import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_sessions_controller.dart';
import 'package:sterm_mobile/features/terminal/presentation/widgets/host_key_verify_sheet.dart';
import 'package:sterm_mobile/features/terminal/presentation/widgets/kbi_prompt_sheet.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

final connectionEventsProvider = StreamProvider<TerminalSessionEvent>(
  (ref) => ref.watch(sshRepositoryProvider).watchConnectionEvents(),
);

class AuthChallengeOverlay extends ConsumerWidget {
  const AuthChallengeOverlay({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(vaultStatusControllerProvider, (_, next) {
      if (!(next.value?.unlocked ?? false)) {
        ref.read(challengeQueueControllerProvider.notifier).clear();
      }
    });
    ref.listen(connectionEventsProvider, (_, next) {
      final queue = ref.read(challengeQueueControllerProvider.notifier);
      switch (next.value) {
        case TerminalHostKeyPromptEvent(:final challenge):
          queue.enqueue(
            PendingHostKeyChallenge(tabId: 'transport', challenge: challenge),
          );
        case TerminalKbiPromptEvent(:final challenge):
          queue.enqueue(
            PendingKbiChallenge(tabId: 'transport', challenge: challenge),
          );
        default:
          break;
      }
    });
    final unlocked =
        ref.watch(vaultStatusControllerProvider).value?.unlocked ?? false;
    final queue = ref.watch(challengeQueueControllerProvider);
    return Stack(
      children: [
        child,
        if (unlocked && queue.isNotEmpty)
          Positioned.fill(
            child: Material(
              color: Colors.black.withValues(alpha: 0.62),
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: switch (queue.first) {
                        PendingHostKeyChallenge(:final challenge) =>
                          HostKeyVerifySheet(
                            key: ValueKey(challenge.challengeId),
                            challenge: challenge,
                            queueRemaining: queue.length,
                            onDecision: (accept) => ref
                                .read(challengeQueueControllerProvider.notifier)
                                .resolveFrontHostKey(accept: accept),
                          ),
                        PendingKbiChallenge(:final challenge) => KbiPromptSheet(
                          key: ValueKey(challenge.challengeId),
                          challenge: challenge,
                          onSubmit: (answers) => ref
                              .read(challengeQueueControllerProvider.notifier)
                              .resolveFrontKbi(answers),
                        ),
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
