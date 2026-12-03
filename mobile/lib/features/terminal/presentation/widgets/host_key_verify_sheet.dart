import 'package:flutter/material.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';

/// Screen #7: Host Key Verification Sheet (TOFU First-Connect & High-Severity MITM Key-Changed Alert).
class HostKeyVerifySheet extends StatelessWidget {
  const HostKeyVerifySheet({
    super.key,
    required this.challenge,
    required this.queueRemaining,
    required this.onDecision,
  });

  final HostKeyChallengeEntity challenge;
  final int queueRemaining;
  final ValueChanged<bool> onDecision;

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final isMitm = challenge.isMitmWarning;
    final bannerColor = isMitm ? tokens.statusDanger : tokens.statusWarning;

    return Container(
      key: const Key('host_key_verify_sheet'),
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tokens.elevated,
        borderRadius: BorderRadius.circular(tokens.sheetRadius),
        border: Border.all(color: bannerColor, width: isMitm ? 2 : 1.2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                isMitm ? Icons.gpp_bad_outlined : Icons.verified_user_outlined,
                color: bannerColor,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isMitm
                      ? 'REMOTE HOST KEY CHANGED'
                      : 'Verify Unknown SSH Host Key',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: isMitm ? tokens.statusDanger : tokens.textPrimary,
                  ),
                ),
              ),
              if (queueRemaining > 1)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.card,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Text(
                    '1 of $queueRemaining',
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 11,
                      color: tokens.textMuted,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            isMitm
                ? 'WARNING: ${challenge.endpointDisplay} presented a different host key than the one pinned in your vault. An attacker could be intercepting this connection, or the server was reinstalled.'
                : 'Authenticity of host ${challenge.endpointDisplay} (${challenge.algorithm}) has not been established yet. Compare its SHA-256 fingerprint out-of-band before trusting.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          if (isMitm && challenge.expectedFingerprint != null) ...<Widget>[
            _FingerprintBox(
              label: 'EXPECTED PINNED FINGERPRINT',
              fingerprint: challenge.expectedFingerprint!,
              highlightColor: tokens.statusOnline,
            ),
            const SizedBox(height: 8),
          ],
          _FingerprintBox(
            label: isMitm
                ? 'PRESENTED FINGERPRINT (MISMATCH)'
                : 'PRESENTED ${challenge.algorithm.toUpperCase()} FINGERPRINT',
            fingerprint: challenge.fingerprintSha256,
            highlightColor: isMitm ? tokens.statusDanger : tokens.accent,
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  key: const Key('host_key_reject_btn'),
                  onPressed: () => onDecision(false),
                  child: const Text('Abort Connection'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const Key('host_key_accept_btn'),
                  style: isMitm
                      ? FilledButton.styleFrom(
                          backgroundColor: tokens.statusDanger,
                          foregroundColor:
                              tokens.variant == StermThemeVariant.obsidianDark
                              ? const Color(0xFF280505)
                              : Colors.white,
                        )
                      : null,
                  onPressed: () => onDecision(true),
                  child: Text(
                    isMitm ? 'Replace Key & Trust' : 'Trust & Save Key',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FingerprintBox extends StatelessWidget {
  const _FingerprintBox({
    required this.label,
    required this.fingerprint,
    required this.highlightColor,
  });

  final String label;
  final String fingerprint;
  final Color highlightColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.ground,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: highlightColor.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: StermAppThemes.tabularMonoStyle.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: highlightColor,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            fingerprint,
            style: StermAppThemes.tabularMonoStyle.copyWith(
              fontSize: 12,
              color: tokens.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
