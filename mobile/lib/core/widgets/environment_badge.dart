import 'package:flutter/material.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';

enum EnvironmentTier { prod, staging, dev }

EnvironmentTier? resolveEnvironmentTier({
  required List<String> tags,
  String? groupName,
}) {
  final lowered = <String>[
    ...tags.map((e) => e.toLowerCase().trim()),
    if (groupName != null) groupName.toLowerCase().trim(),
  ];
  for (final token in lowered) {
    if (token == 'prod' || token == 'production' || token.contains('prod')) {
      return EnvironmentTier.prod;
    }
    if (token == 'staging' || token == 'stage' || token.contains('stag')) {
      return EnvironmentTier.staging;
    }
    if (token == 'dev' || token == 'development' || token == 'lab') {
      return EnvironmentTier.dev;
    }
  }
  return null;
}

class EnvironmentBadge extends StatelessWidget {
  const EnvironmentBadge({super.key, required this.tier});

  final EnvironmentTier tier;

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final (String label, Color fg, Color bg) = switch (tier) {
      EnvironmentTier.prod => ('PROD', tokens.prodBadgeFg, tokens.prodBadgeBg),
      EnvironmentTier.staging => (
        'STAGING',
        tokens.stagingBadgeFg,
        tokens.stagingBadgeBg,
      ),
      EnvironmentTier.dev => ('DEV', tokens.devBadgeFg, tokens.devBadgeBg),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(tokens.controlRadius),
        border: Border.all(color: fg.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: StermAppThemes.tabularMonoStyle.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: fg,
        ),
      ),
    );
  }
}
