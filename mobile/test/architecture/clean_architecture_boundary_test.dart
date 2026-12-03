import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final libDir = Directory('lib');

  List<File> dartFilesUnder(String relativePath) {
    final dir = Directory(relativePath);
    if (!dir.existsSync()) return const <File>[];
    return dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
  }

  test('domain layer contains zero Flutter, Riverpod, or Rust FFI imports', () {
    final featuresDir = Directory('${libDir.path}/features');
    expect(featuresDir.existsSync(), isTrue);

    for (final entity in featuresDir.listSync()) {
      if (entity is! Directory) continue;
      final domainFiles = dartFilesUnder('${entity.path}/domain');
      for (final file in domainFiles) {
        final src = file.readAsStringSync();
        expect(
          src.contains("import 'package:flutter/"),
          isFalse,
          reason: '${file.path} must not import Flutter UI packages',
        );
        expect(
          src.contains('flutter_riverpod'),
          isFalse,
          reason: '${file.path} must not import Riverpod',
        );
        expect(
          src.contains('/src/rust/'),
          isFalse,
          reason: '${file.path} must not import FRB DTOs',
        );
      }
    }
  });

  test(
    'presentation layer never imports data layer or generated Rust bindings',
    () {
      final featuresDir = Directory('${libDir.path}/features');
      for (final entity in featuresDir.listSync()) {
        if (entity is! Directory) continue;
        final presFiles = dartFilesUnder('${entity.path}/presentation');
        for (final file in presFiles) {
          final src = file.readAsStringSync();
          expect(
            src.contains('/data/'),
            isFalse,
            reason: '${file.path} must not import data layer directly',
          );
          expect(
            src.contains('/src/rust/'),
            isFalse,
            reason: '${file.path} must not import generated Rust FFI bindings',
          );
        }
      }
    },
  );

  test('authored mobile Dart sources contain zero em dashes', () {
    final allFiles = dartFilesUnder('lib')
        .where((f) => !f.path.replaceAll(r'\', '/').contains('lib/src/rust/'));
    for (final file in allFiles) {
      final src = file.readAsStringSync();
      expect(
        src.contains('\u2014'),
        isFalse,
        reason: '${file.path} contains a forbidden em dash',
      );
    }
  });
}
