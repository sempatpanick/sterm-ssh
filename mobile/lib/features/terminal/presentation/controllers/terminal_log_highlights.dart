import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:xterm3/xterm.dart';

class TerminalLogHighlights {
  TerminalLogHighlights(this.terminal, this.controller) {
    terminal.addListener(_schedule);
  }
  final Terminal terminal;
  final TerminalController controller;
  List<String> _terms = const [];
  Timer? _timer;
  int? _firstLine;
  int? _lineCount;

  void setViewport(int firstLine, int lineCount) {
    if (_firstLine == firstLine && _lineCount == lineCount) return;
    _firstLine = firstLine;
    _lineCount = lineCount;
    _schedule();
  }

  void update(List<String> terms) {
    final next = terms.where((term) => term.isNotEmpty).toSet().toList();
    if (listEquals(next, _terms)) return;
    _terms = next;
    _schedule();
  }

  void _schedule() {
    if (_terms.isEmpty && controller.searchHighlights.isEmpty) return;
    // Batch output bursts without postponing highlighting during continuous logs.
    _timer ??= Timer(const Duration(milliseconds: 100), refresh);
  }

  void refresh() {
    _timer?.cancel();
    _timer = null;
    if (_terms.isEmpty || terminal.isUsingAltBuffer) {
      controller.clearSearchHighlights();
      return;
    }
    final buffer = terminal.buffer;
    final count = _lineCount ?? terminal.viewHeight;
    final start = (_firstLine ?? buffer.lines.length - count).clamp(
      0,
      buffer.lines.length,
    );
    final end = (start + count + 1).clamp(start, buffer.lines.length);
    final pattern = RegExp(_terms.map(RegExp.escape).join('|'), unicode: true);
    final ranges = <BufferRangeLine>[];
    // Only inspect displayed rows. Old scrollback must not exhaust a match cap
    // and suppress highlights in newly arriving logs.
    for (var row = start; row < end; row++) {
      final line = buffer.lines[row];
      final text = StringBuffer();
      final columns = <int>[];
      final ends = <int>[];
      for (var column = 0; column < line.writtenLength; column++) {
        final width = line.getWidth(column);
        if (width == 0 && column > 0 && line.getWidth(column - 1) == 2) {
          continue;
        }
        final code = line.getCodePoint(column);
        final cell =
            String.fromCharCode(code == 0 ? 32 : code) +
            (line.getCombiningCharacters(column) ?? '');
        text.write(cell);
        for (var offset = 0; offset < cell.length; offset++) {
          columns.add(column);
          ends.add(column + (width == 0 ? 1 : width));
        }
      }
      for (final match in pattern.allMatches(text.toString())) {
        if (match.start == match.end) continue;
        ranges.add(
          BufferRangeLine(
            CellOffset(columns[match.start], row),
            CellOffset(ends[match.end - 1], row),
          ),
        );
      }
    }
    controller.setSearchHighlights(buffer, ranges);
  }

  void dispose() {
    terminal.removeListener(_schedule);
    _timer?.cancel();
    controller.clearSearchHighlights();
  }
}
