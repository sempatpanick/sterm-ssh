enum AppThemeChoice { obsidianDark, studioLight }

enum AutoLockTimeout {
  immediate,
  oneMinute,
  fiveMinutes,
  fifteenMinutes,
  never,
}

extension AutoLockTimeoutDuration on AutoLockTimeout {
  Duration? get duration => switch (this) {
    AutoLockTimeout.immediate => Duration.zero,
    AutoLockTimeout.oneMinute => const Duration(minutes: 1),
    AutoLockTimeout.fiveMinutes => const Duration(minutes: 5),
    AutoLockTimeout.fifteenMinutes => const Duration(minutes: 15),
    AutoLockTimeout.never => null,
  };

  String get displayLabel => switch (this) {
    AutoLockTimeout.immediate => 'Immediate on background',
    AutoLockTimeout.oneMinute => 'After 1 minute',
    AutoLockTimeout.fiveMinutes => 'After 5 minutes',
    AutoLockTimeout.fifteenMinutes => 'After 15 minutes',
    AutoLockTimeout.never => 'Manual lock only',
  };
}

class AppPreferencesEntity {
  const AppPreferencesEntity({
    this.themeChoice = AppThemeChoice.obsidianDark,
    this.terminalFontSize = 13.5,
    this.cursorBlink = false,
    this.autoLockTimeout = AutoLockTimeout.fiveMinutes,
    this.autoReconnectBanner = true,
    this.autoReconnect = false,
    this.screenSecurity = true,
  });

  final AppThemeChoice themeChoice;
  final double terminalFontSize;
  final bool cursorBlink;
  final AutoLockTimeout autoLockTimeout;
  final bool autoReconnectBanner;
  final bool autoReconnect;
  final bool screenSecurity;

  AppPreferencesEntity copyWith({
    AppThemeChoice? themeChoice,
    double? terminalFontSize,
    bool? cursorBlink,
    AutoLockTimeout? autoLockTimeout,
    bool? autoReconnectBanner,
    bool? autoReconnect,
    bool? screenSecurity,
  }) {
    return AppPreferencesEntity(
      themeChoice: themeChoice ?? this.themeChoice,
      terminalFontSize: terminalFontSize ?? this.terminalFontSize,
      cursorBlink: cursorBlink ?? this.cursorBlink,
      autoLockTimeout: autoLockTimeout ?? this.autoLockTimeout,
      autoReconnectBanner: autoReconnectBanner ?? this.autoReconnectBanner,
      autoReconnect: autoReconnect ?? this.autoReconnect,
      screenSecurity: screenSecurity ?? this.screenSecurity,
    );
  }
}
