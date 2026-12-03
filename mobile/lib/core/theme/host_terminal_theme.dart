import 'package:flutter/material.dart';
import 'package:xterm3/xterm.dart';

// Theme IDs and foreground/background/cursor colors match the desktop client.
TerminalTheme hostTerminalTheme(String? name, TerminalTheme fallback) {
  final colors = switch (name) {
    'admin-dark' || 'admin_dark' => (0x0B0F19, 0xE2E8F0, 0x60A5FA),
    'antigravity-cli' || 'antigravity_dark' => (0x131314, 0xE3E3E3, 0xA8C7FA),
    'antigravity-cli-light' ||
    'antigravity_light' => (0xFFFFFF, 0x1F1F1F, 0x0B57D0),
    'obsidian' => (0x0C0D10, 0xE5E9F0, 0x38BDF8),
    'tokyo-night' || 'tokyo_night' => (0x1A1B26, 0xC0CAF5, 0x7AA2F7),
    'nord' => (0x2E3440, 0xD8DEE9, 0x88C0D0),
    'catppuccin' => (0x1E1E2E, 0xCDD6F4, 0xF5E0DC),
    _ => null,
  };
  if (colors == null) return fallback;
  final light = colors.$1 == 0xFFFFFF;
  Color opaque(int rgb) => Color(0xFF000000 | rgb);
  return TerminalTheme(
    background: opaque(colors.$1),
    foreground: opaque(colors.$2),
    cursor: opaque(colors.$3),
    selection: opaque(colors.$3).withValues(alpha: 0.28),
    black: fallback.black,
    white: light ? const Color(0xFF526070) : fallback.white,
    red: light ? const Color(0xFFB91C1C) : fallback.red,
    green: light ? const Color(0xFF15803D) : fallback.green,
    yellow: light ? const Color(0xFF854D0E) : fallback.yellow,
    blue: light ? const Color(0xFF1D4ED8) : fallback.blue,
    magenta: light ? const Color(0xFF7E22CE) : fallback.magenta,
    cyan: light ? const Color(0xFF0E7490) : fallback.cyan,
    brightBlack: fallback.brightBlack,
    brightRed: light ? const Color(0xFFB91C1C) : fallback.brightRed,
    brightGreen: light ? const Color(0xFF15803D) : fallback.brightGreen,
    brightYellow: light ? const Color(0xFF854D0E) : fallback.brightYellow,
    brightBlue: light ? const Color(0xFF1D4ED8) : fallback.brightBlue,
    brightMagenta: light ? const Color(0xFF7E22CE) : fallback.brightMagenta,
    brightCyan: light ? const Color(0xFF0E7490) : fallback.brightCyan,
    brightWhite: light ? const Color(0xFF334155) : fallback.brightWhite,
    searchHitBackground: const Color(0xFFFDE68A),
    searchHitBackgroundCurrent: const Color(0xFFFDE68A),
    searchHitForeground: const Color(0xFF090D16),
  );
}
