import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/theme/host_terminal_theme.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_log_highlights.dart';
import 'package:sterm_mobile/features/settings/presentation/controllers/settings_controller.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_sessions_controller.dart';
import 'package:xterm3/xterm.dart';

class MobileTerminalView extends ConsumerStatefulWidget {
  const MobileTerminalView({
    super.key,
    required this.tab,
    required this.fontSize,
    required this.alwaysShowCursor,
    this.groups = const [],
  });
  final TerminalSessionTab tab;
  final List<GroupEntity> groups;
  final double fontSize;
  final bool alwaysShowCursor;
  @override
  ConsumerState<MobileTerminalView> createState() => _MobileTerminalViewState();
}

class _MobileTerminalViewState extends ConsumerState<MobileTerminalView> {
  final _viewKey = GlobalKey<TerminalViewState>();
  final _scroll = ScrollController();
  final _pointers = <int, Offset>{};
  double? _initialDistance;
  double? _initialFontSize;
  double? _zoomFontSize;
  late TerminalLogHighlights _highlights;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateHighlightViewport);
    _highlights = TerminalLogHighlights(
      widget.tab.terminal,
      widget.tab.terminalController,
    );
    _highlights.update(
      widget.tab.host.withGroupDefaults(widget.groups).logHighlights,
    );
  }

  @override
  void didUpdateWidget(covariant MobileTerminalView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab.terminal != widget.tab.terminal) {
      _highlights.dispose();
      _highlights = TerminalLogHighlights(
        widget.tab.terminal,
        widget.tab.terminalController,
      );
    }
    _highlights.update(
      widget.tab.host.withGroupDefaults(widget.groups).logHighlights,
    );
    if (oldWidget.fontSize != widget.fontSize && _initialDistance == null) {
      _zoomFontSize = null;
    }
  }

  void _updateHighlightViewport() {
    final render = _viewKey.currentState?.renderTerminal;
    if (render == null || !render.hasSize) return;
    _highlights.setViewport(
      render.getCellOffset(Offset.zero).y,
      (render.size.height / render.lineHeight).ceil(),
    );
  }

  @override
  void dispose() {
    _highlights.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _endPointer(int pointer) {
    _pointers.remove(pointer);
    if (_pointers.length < 2 && _initialDistance != null) {
      final size = _zoomFontSize;
      _initialDistance = null;
      _initialFontSize = null;
      if (size != null) {
        ref
            .read(settingsControllerProvider.notifier)
            .updatePreferences((p) => p.copyWith(terminalFontSize: size));
      }
    }
  }

  Future<void> _copy() async {
    final selection = widget.tab.terminalController.selection;
    if (selection == null) return;
    final text = widget.tab.terminal.buffer.getText(selection);
    await ref.read(sensitiveClipboardServiceProvider).copySensitive(text);
    if (!mounted) return;
    widget.tab.terminalController.clearSelection();
    ref
        .read(appToastServiceProvider)
        .info(
          'Copied terminal selection',
          description: 'Clipboard clears after 45 seconds.',
        );
  }

  Future<void> _paste() async {
    final value = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || value?.text == null) return;
    widget.tab.terminal.paste(value!.text!);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateHighlightViewport();
    });
    return Listener(
      onPointerDown: (e) => _pointers[e.pointer] = e.localPosition,
      onPointerUp: (e) => _endPointer(e.pointer),
      onPointerCancel: (e) => _endPointer(e.pointer),
      onPointerMove: (e) {
        _pointers[e.pointer] = e.localPosition;
        if (_pointers.length != 2) return;
        final distance =
            (_pointers.values.first - _pointers.values.last).distance;
        _initialDistance ??= distance;
        _initialFontSize ??= widget.fontSize;
        if (_initialDistance! <= 0) return;
        setState(
          () => _zoomFontSize =
              (_initialFontSize! * distance / _initialDistance!).clamp(10, 24),
        );
      },
      child: AnimatedBuilder(
        animation: Listenable.merge([widget.tab.terminalController, _scroll]),
        builder: (context, _) {
          final selection = widget.tab.terminalController.selection?.normalized;
          final render = _viewKey.currentState?.renderTerminal;
          return Stack(
            children: [
              TerminalView(
                widget.tab.terminal,
                key: _viewKey,
                controller: widget.tab.terminalController,
                scrollController: _scroll,
                theme: hostTerminalTheme(
                  widget.tab.host
                      .withGroupDefaults(widget.groups)
                      .terminalTheme,
                  tokens.toTerminalTheme(),
                ),
                textStyle: TerminalStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: _zoomFontSize ?? widget.fontSize,
                ),
                padding: const EdgeInsets.all(8),
                autofocus: true,
                alwaysShowCursor: widget.alwaysShowCursor,
              ),
              if (selection != null && render != null) ...[
                for (final start in [true, false])
                  Positioned(
                    left:
                        (render
                                    .getOffset(
                                      start ? selection.begin : selection.end,
                                    )
                                    .dx -
                                22)
                            .clamp(
                              0,
                              (render.size.width - 44).clamp(
                                0,
                                double.infinity,
                              ),
                            ),
                    top:
                        (render
                                    .getOffset(
                                      start ? selection.begin : selection.end,
                                    )
                                    .dy +
                                render.lineHeight -
                                10)
                            .clamp(
                              0,
                              (render.size.height - 44).clamp(
                                0,
                                double.infinity,
                              ),
                            ),
                    child: GestureDetector(
                      onPanUpdate: (details) {
                        final moved =
                            render.globalToLocal(details.globalPosition) -
                            Offset(0, render.lineHeight);
                        final fixed = render.getOffset(
                          start ? selection.end : selection.begin,
                        );
                        render.selectCharacters(
                          start ? moved : fixed,
                          start ? fixed : moved,
                        );
                      },
                      child: Semantics(
                        label: start ? 'Selection start' : 'Selection end',
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            Icons.circle,
                            size: 20,
                            color: tokens.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: Material(
                    color: tokens.elevated,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(onPressed: _copy, child: const Text('Copy')),
                        TextButton(
                          onPressed: _paste,
                          child: const Text('Paste'),
                        ),
                        IconButton(
                          tooltip: 'Clear selection',
                          onPressed:
                              widget.tab.terminalController.clearSelection,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
