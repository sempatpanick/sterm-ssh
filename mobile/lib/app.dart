import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/router/app_router.dart';
import 'package:sterm_mobile/features/tunnels/presentation/controllers/tunnels_controller.dart';
import 'package:sterm_mobile/core/platform/network_monitor.dart';
import 'package:sterm_mobile/features/terminal/presentation/widgets/auth_challenge_overlay.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/widgets/privacy_shield_overlay.dart';
import 'package:sterm_mobile/features/settings/domain/entities/app_preferences_entity.dart';
import 'package:sterm_mobile/features/settings/presentation/controllers/settings_controller.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_sessions_controller.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';
import 'package:toastification/toastification.dart';

class StermMobileApp extends ConsumerStatefulWidget {
  const StermMobileApp({super.key});

  @override
  ConsumerState<StermMobileApp> createState() => _StermMobileAppState();
}

class _StermMobileAppState extends ConsumerState<StermMobileApp>
    with WidgetsBindingObserver {
  DateTime? _backgroundedAt;
  bool _privacyObscured = false;
  Timer? _lockTimer;
  Timer? _healthTimer;
  Timer? _networkDebounce;
  Future<void>? _locking;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _healthTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(
          ref
              .read(terminalSessionsControllerProvider.notifier)
              .verifySessionsOnResume(),
        );
      }
    });
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    _healthTimer?.cancel();
    _networkDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final prefs =
        ref.read(settingsControllerProvider).value ??
        const AppPreferencesEntity();

    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        if (prefs.screenSecurity && !_privacyObscured) {
          setState(() => _privacyObscured = true);
        }
      case AppLifecycleState.paused:
        _backgroundedAt ??= DateTime.now();
        _lockTimer?.cancel();
        final timeout = prefs.autoLockTimeout.duration;
        if (timeout != null) {
          if (timeout == Duration.zero) {
            unawaited(_lock());
          } else {
            _lockTimer = Timer(timeout, _lock);
          }
        }
      case AppLifecycleState.resumed:
        unawaited(_resume(prefs));
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _lock() => _locking ??= ref
      .read(vaultStatusControllerProvider.notifier)
      .lock()
      .whenComplete(() => _locking = null);

  Future<void> _resume(AppPreferencesEntity prefs) async {
    _lockTimer?.cancel();
    final since = _backgroundedAt;
    _backgroundedAt = null;
    final timeout = prefs.autoLockTimeout.duration;
    if (since != null &&
        timeout != null &&
        DateTime.now().difference(since) >= timeout) {
      await _lock();
    } else if (_locking != null) {
      await _locking;
    }
    if (!mounted) return;
    setState(() => _privacyObscured = false);
    await ref
        .read(terminalSessionsControllerProvider.notifier)
        .verifySessionsOnResume();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(networkChangesProvider, (_, next) {
      if (next.value != true) return;
      _networkDebounce?.cancel();
      _networkDebounce = Timer(const Duration(seconds: 1), () {
        if (mounted) {
          unawaited(
            ref
                .read(terminalSessionsControllerProvider.notifier)
                .verifySessionsOnResume(),
          );
        }
      });
    });
    ref.listen(vaultSnapshotControllerProvider, (_, next) {
      if (next.hasValue &&
          (ref.read(vaultStatusControllerProvider).value?.unlocked ?? false)) {
        Future<void>(() async {
          if (!mounted) return;
          await ref.read(activeTunnelsControllerProvider.future);
          if (mounted) {
            await ref
                .read(activeTunnelsControllerProvider.notifier)
                .autoStartRules(next.value!.portForwards);
          }
        });
      }
    });
    final router = ref.watch(appRouterProvider);
    final prefs =
        ref.watch(settingsControllerProvider).value ??
        const AppPreferencesEntity();
    final theme = prefs.themeChoice == AppThemeChoice.studioLight
        ? StermAppThemes.studioLight()
        : StermAppThemes.obsidianDark();

    return ToastificationWrapper(
      child: MaterialApp.router(
        title: 'STerm SSH',
        debugShowCheckedModeBanner: false,
        theme: theme,
        routerConfig: router,
        builder: (context, child) {
          return PrivacyShieldOverlay(
            obscured: _privacyObscured,
            child: AuthChallengeOverlay(
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
      ),
    );
  }
}
