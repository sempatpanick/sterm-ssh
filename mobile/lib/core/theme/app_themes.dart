import 'package:flutter/material.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';

class StermAppThemes {
  const StermAppThemes._();

  static const tabularMonoStyle = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  static ThemeData obsidianDark() {
    const t = StermSurfaceTokens.obsidian;
    final scheme = ColorScheme.dark(
      surface: t.ground,
      onSurface: t.textPrimary,
      primary: const Color(0xFF38BDF8),
      onPrimary: const Color(0xFF00283B),
      primaryContainer: const Color(0xFF1D4ED8),
      onPrimaryContainer: const Color(0xFFF8FAFC),
      secondary: const Color(0xFF60A5FA),
      onSecondary: const Color(0xFF06162E),
      tertiary: const Color(0xFF34D399),
      onTertiary: const Color(0xFF022C22),
      error: const Color(0xFFF87171),
      onError: const Color(0xFF450A0A),
      outline: t.border,
      outlineVariant: const Color(0xFF1E293B),
    );

    return _buildTheme(
      brightness: Brightness.dark,
      scheme: scheme,
      tokens: t,
      headlineFont: 'SpaceGrotesk',
      bodyFont: 'Geist',
    );
  }

  static ThemeData studioLight() {
    const t = StermSurfaceTokens.studio;
    final scheme = ColorScheme.light(
      surface: t.ground,
      onSurface: t.textPrimary,
      primary: const Color(0xFF004AC6),
      onPrimary: const Color(0xFFFFFFFF),
      primaryContainer: const Color(0xFF1D4ED8),
      onPrimaryContainer: const Color(0xFFFFFFFF),
      secondary: const Color(0xFF4338CA),
      onSecondary: const Color(0xFFFFFFFF),
      tertiary: const Color(0xFF15803D),
      onTertiary: const Color(0xFFFFFFFF),
      error: const Color(0xFFB91C1C),
      onError: const Color(0xFFFFFFFF),
      outline: t.border,
      outlineVariant: const Color(0xFFCBD5E1),
    );

    return _buildTheme(
      brightness: Brightness.light,
      scheme: scheme,
      tokens: t,
      headlineFont: 'Inter',
      bodyFont: 'Inter',
    );
  }

  static ThemeData _buildTheme({
    required Brightness brightness,
    required ColorScheme scheme,
    required StermSurfaceTokens tokens,
    required String headlineFont,
    required String bodyFont,
  }) {
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(tokens.controlRadius),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: tokens.ground,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      fontFamily: bodyFont,
      extensions: <ThemeExtension<dynamic>>[tokens],
      textTheme: TextTheme(
        headlineLarge: TextStyle(
          fontFamily: headlineFont,
          fontSize: 26,
          height: 32 / 26,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: tokens.textPrimary,
        ),
        headlineMedium: TextStyle(
          fontFamily: headlineFont,
          fontSize: 20,
          height: 26 / 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: tokens.textPrimary,
        ),
        titleMedium: TextStyle(
          fontFamily: headlineFont,
          fontSize: 16,
          height: 22 / 16,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        titleSmall: TextStyle(
          fontFamily: headlineFont,
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontFamily: bodyFont,
          fontSize: 15,
          height: 22 / 15,
          color: tokens.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontFamily: bodyFont,
          fontSize: 13.5,
          height: 20 / 13.5,
          color: tokens.textSecondary,
        ),
        bodySmall: TextStyle(
          fontFamily: bodyFont,
          fontSize: 12,
          height: 17 / 12,
          color: tokens.textMuted,
        ),
        labelLarge: TextStyle(
          fontFamily: bodyFont,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
        labelSmall: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: tokens.textMuted,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.ground,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: headlineFont,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: tokens.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: tokens.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          side: BorderSide(color: tokens.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.elevated,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.sheetRadius),
          side: BorderSide(color: tokens.border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.elevated,
        modalBackgroundColor: tokens.elevated,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.sheetRadius),
          ),
          side: BorderSide(color: tokens.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.ground,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        labelStyle: TextStyle(color: tokens.textMuted, fontSize: 13),
        hintStyle: TextStyle(color: tokens.textMuted, fontSize: 13),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.focusRing, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.statusDanger, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          borderSide: BorderSide(color: tokens.statusDanger, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 44),
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          shape: controlShape,
          enabledMouseCursor: SystemMouseCursors.click,
          disabledMouseCursor: SystemMouseCursors.forbidden,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: tokens.textPrimary,
          side: BorderSide(color: tokens.border),
          shape: controlShape,
          enabledMouseCursor: SystemMouseCursors.click,
          disabledMouseCursor: SystemMouseCursors.forbidden,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: tokens.accent,
          shape: controlShape,
          enabledMouseCursor: SystemMouseCursors.click,
          disabledMouseCursor: SystemMouseCursors.forbidden,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          enabledMouseCursor: SystemMouseCursors.click,
          disabledMouseCursor: SystemMouseCursors.forbidden,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        backgroundColor: tokens.card,
        indicatorColor: tokens.accent.withValues(alpha: 0.18),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: bodyFont,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? tokens.accent : tokens.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? tokens.accent : tokens.textMuted,
          );
        }),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.border.withValues(alpha: 0.55),
        thickness: 1,
        space: 1,
      ),
    );
  }
}
