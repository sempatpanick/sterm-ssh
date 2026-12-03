String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kib = bytes / 1024.0;
  if (kib < 1024) return '${kib.toStringAsFixed(1)} KiB';
  final mib = kib / 1024.0;
  if (mib < 1024) return '${mib.toStringAsFixed(1)} MiB';
  final gib = mib / 1024.0;
  return '${gib.toStringAsFixed(2)} GiB';
}

String formatUnixModeOctal(int? mode) {
  if (mode == null) return '0644';
  final masked = mode & 0xfff;
  return masked.toRadixString(8).padLeft(4, '0');
}

String formatUnixModeRwx(int? mode) {
  final m = (mode ?? 0x1a4) & 0x1ff;
  final chars = <String>[
    (m & 0x100) != 0 ? 'r' : '-',
    (m & 0x080) != 0 ? 'w' : '-',
    (m & 0x040) != 0 ? 'x' : '-',
    (m & 0x020) != 0 ? 'r' : '-',
    (m & 0x010) != 0 ? 'w' : '-',
    (m & 0x008) != 0 ? 'x' : '-',
    (m & 0x004) != 0 ? 'r' : '-',
    (m & 0x002) != 0 ? 'w' : '-',
    (m & 0x001) != 0 ? 'x' : '-',
  ];
  return chars.join();
}

String formatRelativeEpochSeconds(int? epochSeconds, {DateTime? now}) {
  if (epochSeconds == null || epochSeconds <= 0) {
    return 'never';
  }
  final current = now ?? DateTime.now();
  final millis = epochSeconds > 100000000000
      ? epochSeconds
      : epochSeconds * 1000;
  final target = DateTime.fromMillisecondsSinceEpoch(millis);
  final diff = current.difference(target);
  if (diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 30) return '${diff.inDays}d ago';
  final y = target.year.toString().padLeft(4, '0');
  final m = target.month.toString().padLeft(2, '0');
  final d = target.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
