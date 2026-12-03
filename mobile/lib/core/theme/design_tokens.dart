import 'package:flutter/material.dart';
import 'package:xterm3/xterm.dart';

/// Design Read (R-37 & Part 3):
/// Reading this as: native mobile SSH, SFTP, port-tunnel, and E2EE vault client
/// for infrastructure engineers and sysadmins, in switchable Obsidian Terminal
/// (dark) and SSH Admin Studio (light) styles, dial ENERGY 2 / RHYTHM 2 / MOTION 1.
///
/// Written decision reasons (R-31):
/// - Palette: OLED void (#090d16) in Obsidian Dark preserves battery during long sessions;
///   Cool Mist (#f8f9ff) in Studio Light stays legible in daylight while keeping terminals dark (#0b0f19).
/// - Accent: Electric Cyan (#38bdf8) in Dark and Cobalt (#004ac6) in Light mark active focus,
///   active session tabs, and primary actions without spilling across decorative chrome.
/// - Typography: Space Grotesk / Inter for UI hierarchy, Geist for form legibility, and JetBrains Mono
///   with tabular figures so IP addresses, SHA-256 fingerprints, and live byte counters never jitter.
/// - Radii: Tight geometric 4px/8px/12px in Obsidian Dark and 8px/12px/16px in Studio Light distinguish
///   inputs, cards, and sheets instead of flattening everything into pills (R-11).
/// - Elevation: Tonal surface steps + 1px borders replace heavy drop shadows to keep dense server lists sharp (R-12).
/// - Motion: MOTION 1 uses crisp state transitions only and zero endless decorative pulses (R-19).
enum StermThemeVariant { obsidianDark, studioLight }

@immutable
class StermSurfaceTokens extends ThemeExtension<StermSurfaceTokens> {
  const StermSurfaceTokens({
    required this.variant,
    required this.ground,
    required this.card,
    required this.elevated,
    required this.border,
    required this.focusRing,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.statusOnline,
    required this.statusWarning,
    required this.statusDanger,
    required this.prodBadgeFg,
    required this.prodBadgeBg,
    required this.stagingBadgeFg,
    required this.stagingBadgeBg,
    required this.devBadgeFg,
    required this.devBadgeBg,
    required this.terminalBg,
    required this.terminalFg,
    required this.terminalCursor,
    required this.controlRadius,
    required this.cardRadius,
    required this.sheetRadius,
  });

  final StermThemeVariant variant;
  final Color ground;
  final Color card;
  final Color elevated;
  final Color border;
  final Color focusRing;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color statusOnline;
  final Color statusWarning;
  final Color statusDanger;
  final Color prodBadgeFg;
  final Color prodBadgeBg;
  final Color stagingBadgeFg;
  final Color stagingBadgeBg;
  final Color devBadgeFg;
  final Color devBadgeBg;
  final Color terminalBg;
  final Color terminalFg;
  final Color terminalCursor;
  final double controlRadius;
  final double cardRadius;
  final double sheetRadius;

  // Verified with contrast-check.py: all text pairings >= 6.41:1 (WCAG AA 4.5:1 PASS).
  static const obsidian = StermSurfaceTokens(
    variant: StermThemeVariant.obsidianDark,
    ground: Color(0xFF090D16),
    card: Color(0xFF0E1726),
    elevated: Color(0xFF161F30),
    border: Color(0xFF334155),
    focusRing: Color(0xFF38BDF8),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFE2E8F0),
    textMuted: Color(0xFFA3B3C6),
    accent: Color(0xFF38BDF8),
    statusOnline: Color(0xFF34D399),
    statusWarning: Color(0xFFFBBF24),
    statusDanger: Color(0xFFF87171),
    prodBadgeFg: Color(0xFFFCA5A5),
    prodBadgeBg: Color(0x33EF4444),
    stagingBadgeFg: Color(0xFFFCD34D),
    stagingBadgeBg: Color(0x33F59E0B),
    devBadgeFg: Color(0xFF6EE7B7),
    devBadgeBg: Color(0x3310B981),
    terminalBg: Color(0xFF090D16),
    terminalFg: Color(0xFFF8FAFC),
    terminalCursor: Color(0xFF38BDF8),
    controlRadius: 4,
    cardRadius: 8,
    sheetRadius: 12,
  );

  // Verified with contrast-check.py: all text pairings >= 5.02:1 (WCAG AA 4.5:1 PASS).
  static const studio = StermSurfaceTokens(
    variant: StermThemeVariant.studioLight,
    ground: Color(0xFFF8F9FF),
    card: Color(0xFFFFFFFF),
    elevated: Color(0xFFEFF4FF),
    border: Color(0xFF94A3B8),
    focusRing: Color(0xFF004AC6),
    textPrimary: Color(0xFF0B1C30),
    textSecondary: Color(0xFF334155),
    textMuted: Color(0xFF475569),
    accent: Color(0xFF004AC6),
    statusOnline: Color(0xFF15803D),
    statusWarning: Color(0xFFB45309),
    statusDanger: Color(0xFFB91C1C),
    prodBadgeFg: Color(0xFFB91C1C),
    prodBadgeBg: Color(0x1FDC2626),
    stagingBadgeFg: Color(0xFFB45309),
    stagingBadgeBg: Color(0x1FD97706),
    devBadgeFg: Color(0xFF15803D),
    devBadgeBg: Color(0x1F16A34A),
    terminalBg: Color(0xFF0B0F19),
    terminalFg: Color(0xFFE2E8F0),
    terminalCursor: Color(0xFF60A5FA),
    controlRadius: 8,
    cardRadius: 12,
    sheetRadius: 16,
  );

  TerminalTheme toTerminalTheme() => TerminalTheme(
    cursor: terminalCursor,
    selection: terminalCursor.withValues(alpha: 0.28),
    foreground: terminalFg,
    background: terminalBg,
    black: const Color(0xFF0F172A),
    red: const Color(0xFFF87171),
    green: const Color(0xFF34D399),
    yellow: const Color(0xFFFBBF24),
    blue: const Color(0xFF60A5FA),
    magenta: const Color(0xFFC084FC),
    cyan: const Color(0xFF38BDF8),
    white: const Color(0xFFE2E8F0),
    brightBlack: const Color(0xFF64748B),
    brightRed: const Color(0xFFFCA5A5),
    brightGreen: const Color(0xFF6EE7B7),
    brightYellow: const Color(0xFFFDE68A),
    brightBlue: const Color(0xFF93C5FD),
    brightMagenta: const Color(0xFFD8B4FE),
    brightCyan: const Color(0xFF7DD3FC),
    brightWhite: const Color(0xFFF8FAFC),
    searchHitBackground: const Color(0x66F59E0B),
    searchHitBackgroundCurrent: const Color(0xCCF59E0B),
    searchHitForeground: const Color(0xFF090D16),
  );

  @override
  StermSurfaceTokens copyWith({StermThemeVariant? variant}) => this;

  @override
  StermSurfaceTokens lerp(ThemeExtension<StermSurfaceTokens>? other, double t) {
    if (other is! StermSurfaceTokens) return this;
    return t < 0.5 ? this : other;
  }
}

extension StermThemeContext on BuildContext {
  StermSurfaceTokens get stermTokens =>
      Theme.of(this).extension<StermSurfaceTokens>() ??
      StermSurfaceTokens.obsidian;
}
