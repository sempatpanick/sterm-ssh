import 'package:flutter/material.dart';
import 'package:toastification/toastification.dart';

abstract interface class AppToastService {
  void success(String title, {String? description});
  void info(String title, {String? description});
  void warning(String title, {String? description});
  void error(String title, {String? description, VoidCallback? onTap});
}

class ToastificationToastService implements AppToastService {
  const ToastificationToastService();

  void _show({
    required ToastificationType type,
    required String title,
    String? description,
    VoidCallback? onTap,
    Duration duration = const Duration(seconds: 4),
  }) {
    try {
      toastification.show(
        alignment: Alignment.topCenter,
        type: type,
        style: ToastificationStyle.flatColored,
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        ),
        description: description == null || description.isEmpty
            ? null
            : Text(description, style: const TextStyle(fontSize: 12.5)),
        autoCloseDuration: duration,
        showProgressBar: false,
        callbacks: ToastificationCallbacks(
          onTap: onTap == null ? null : (_) => onTap(),
        ),
      );
    } on AssertionError {
      // Ignored in unit tests that do not mount ToastificationWrapper.
    }
  }

  @override
  void success(String title, {String? description}) => _show(
    type: ToastificationType.success,
    title: title,
    description: description,
  );

  @override
  void info(String title, {String? description}) => _show(
    type: ToastificationType.info,
    title: title,
    description: description,
  );

  @override
  void warning(String title, {String? description}) => _show(
    type: ToastificationType.warning,
    title: title,
    description: description,
  );

  @override
  void error(String title, {String? description, VoidCallback? onTap}) => _show(
    type: ToastificationType.error,
    title: title,
    description: description,
    onTap: onTap,
    duration: const Duration(seconds: 6),
  );
}

class NoopToastService implements AppToastService {
  const NoopToastService();

  @override
  void success(String title, {String? description}) {}

  @override
  void info(String title, {String? description}) {}

  @override
  void warning(String title, {String? description}) {}

  @override
  void error(String title, {String? description, VoidCallback? onTap}) {}
}
