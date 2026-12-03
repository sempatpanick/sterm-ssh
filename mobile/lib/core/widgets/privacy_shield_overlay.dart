import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';

/// Masks live terminal and vault data in OS app-switcher snapshots when inactive.
class PrivacyShieldOverlay extends StatelessWidget {
  const PrivacyShieldOverlay({
    super.key,
    required this.obscured,
    required this.child,
  });

  final bool obscured;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        child,
        if (obscured)
          Positioned.fill(
            child: Semantics(
              label: 'Privacy shield active while app is inactive',
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: ColoredBox(
                  color: tokens.ground.withValues(alpha: 0.92),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.shield_outlined,
                          size: 40,
                          color: tokens.accent,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'STerm SSH Protected',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Terminal output and vault records are hidden in task view.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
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
