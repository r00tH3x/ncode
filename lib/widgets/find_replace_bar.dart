import 'package:flutter/material.dart';
import 'package:flutter_code_editor/flutter_code_editor.dart';

import '../core/i18n.dart';
import '../core/regex_replacement.dart';

/// Panel find & replace untuk satu file.
///
/// Semua perubahan dilakukan lewat [CodeController] supaya undo/redo dan
/// auto-save tetap jalan seperti edit biasa.
class FindReplaceBar extends StatefulWidget {
  const FindReplaceBar({
    super.key,
    required this.controller,
    required this.onClose,
    this.focusRequest = 0,
  });

  final CodeController controller;
  final VoidCallback onClose;

  /// Naikkan nilainya supaya kolom cari langsung mendapat fokus (mis. saat
  /// Ctrl+F ditekan lagi ketika panel sudah terbuka).
  final int focusRequest;

  @override
  State<FindReplaceBar> createState() => FindReplaceBarState();
}

class FindReplaceBarState extends State<FindReplaceBar> {
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final FocusNode _findFocus = FocusNode();

  List<RegExpMatch> _matches = const <RegExpMatch>[];
  int _current = -1;
  bool _caseSensitive = false;
  bool _regex = false;
  String? _error;
  String _lastText = '';
  bool _bulkReplacing = false;

  @override
  void initState() {
    super.initState();
    _lastText = widget.controller.text;
    _prefillFromSelection();
    widget.controller.addListener(_handleDocumentChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _recompute(jump: true);
    });
  }

  @override
  void didUpdateWidget(covariant FindReplaceBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleDocumentChanged);
      widget.controller.addListener(_handleDocumentChanged);
      _lastText = widget.controller.text;
      _matches = const <RegExpMatch>[];
      _current = -1;
      _error = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _recompute(jump: true);
        }
      });
    }
    if (oldWidget.focusRequest != widget.focusRequest) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _findFocus.requestFocus();
        }
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleDocumentChanged);
    _findController.dispose();
    _replaceController.dispose();
    _findFocus.dispose();
    super.dispose();
  }

  void _prefillFromSelection() {
    final selection = widget.controller.selection;
    if (!selection.isValid || selection.isCollapsed) {
      return;
    }
    final selected = widget.controller.text.substring(
      selection.start.clamp(0, widget.controller.text.length).toInt(),
      selection.end.clamp(0, widget.controller.text.length).toInt(),
    );
    if (selected.isNotEmpty &&
        !selected.contains('\n') &&
        selected.length <= 120) {
      _findController.text = selected;
      _findController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: selected.length,
      );
    }
  }

  void _handleDocumentChanged() {
    if (widget.controller.text == _lastText) {
      return;
    }
    _lastText = widget.controller.text;
    if (_bulkReplacing) {
      return;
    }
    _recompute(jump: false);
  }

  void _recompute({required bool jump}) {
    if (!mounted) {
      return;
    }

    final text = widget.controller.text;
    _lastText = text;
    final query = _findController.text;

    RegExp? pattern;
    String? error;
    if (query.isNotEmpty) {
      try {
        pattern = RegExp(
          _regex ? query : RegExp.escape(query),
          caseSensitive: _caseSensitive,
        );
      } on FormatException {
        error = context.tr('Pola regex tidak valid');
      }
    }

    final matches = pattern == null
        ? const <RegExpMatch>[]
        : pattern.allMatches(text).take(5000).toList(growable: false);

    var current = _current;
    if (matches.isEmpty) {
      current = -1;
    } else if (current < 0 || current >= matches.length) {
      current = _firstAtOrAfter(matches, widget.controller.selection.start);
    }

    setState(() {
      _matches = matches;
      _current = current;
      _error = error;
    });

    if (jump && current >= 0) {
      _select(current);
    }
  }

  int _firstAtOrAfter(List<RegExpMatch> matches, int offset) {
    if (offset < 0) {
      return 0;
    }
    for (var i = 0; i < matches.length; i++) {
      if (matches[i].start >= offset) {
        return i;
      }
    }
    return 0;
  }

  void _select(int index) {
    if (index < 0 || index >= _matches.length) {
      return;
    }
    final match = _matches[index];
    widget.controller.selection = TextSelection(
      baseOffset: match.start,
      extentOffset: match.end,
    );
    if (mounted) {
      setState(() => _current = index);
    }
  }

  /// Memilih kemunculan berikutnya (dipakai tombol dan F3).
  void nextMatch() {
    if (_matches.isEmpty) {
      return;
    }
    _select((_current + 1) % _matches.length);
  }

  /// Memilih kemunculan sebelumnya (dipakai tombol dan Shift+F3).
  void previousMatch() {
    if (_matches.isEmpty) {
      return;
    }
    _select((_current - 1 + _matches.length) % _matches.length);
  }

  String _expandReplacement(Match match, String template) {
    if (!_regex) {
      return template;
    }
    return expandRegexReplacement(match, template);
  }

  void _replaceCurrent() {
    if (_matches.isEmpty || _current < 0 || _current >= _matches.length) {
      return;
    }
    final match = _matches[_current];
    widget.controller.selection = TextSelection(
      baseOffset: match.start,
      extentOffset: match.end,
    );
    widget.controller.insertStr(
      _expandReplacement(match, _replaceController.text),
    );
    _recompute(jump: true);
  }

  void _replaceAll() {
    if (_matches.isEmpty) {
      return;
    }
    _bulkReplacing = true;
    try {
      for (final match in _matches.reversed) {
        widget.controller.selection = TextSelection(
          baseOffset: match.start,
          extentOffset: match.end,
        );
        widget.controller.insertStr(
          _expandReplacement(match, _replaceController.text),
        );
      }
    } finally {
      _bulkReplacing = false;
      _lastText = widget.controller.text;
    }
    _recompute(jump: false);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = _matches.length;
    final position = _current >= 0 ? _current + 1 : 0;

    return Material(
      color: scheme.surfaceContainerHigh,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: scheme.outlineVariant, width: 0.6),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(8, 4, 4, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.search, size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(
                  child: _field(
                    controller: _findController,
                    hint: context.tr('Cari di file...'),
                    onChanged: (_) => _recompute(jump: true),
                    onSubmitted: (_) => nextMatch(),
                  ),
                ),
                SizedBox(
                  width: 52,
                  child: Text(
                    '$position/$total',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: _error == null
                          ? scheme.onSurfaceVariant
                          : scheme.error,
                    ),
                  ),
                ),
                _iconButton(
                  icon: Icons.keyboard_arrow_up,
                  tooltip: context.tr('Hasil sebelumnya'),
                  onPressed: previousMatch,
                ),
                _iconButton(
                  icon: Icons.keyboard_arrow_down,
                  tooltip: context.tr('Hasil berikutnya'),
                  onPressed: nextMatch,
                ),
                _iconButton(
                  icon: Icons.close,
                  tooltip: context.tr('Tutup pencarian'),
                  onPressed: widget.onClose,
                ),
              ],
            ),
            Row(
              children: [
                Icon(
                  Icons.find_replace_outlined,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _field(
                    controller: _replaceController,
                    hint: context.tr('Ganti dengan...'),
                    onSubmitted: (_) => _replaceCurrent(),
                  ),
                ),
                TextButton(
                  onPressed: _matches.isEmpty ? null : _replaceCurrent,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(context.tr('Ganti')),
                ),
                TextButton(
                  onPressed: _matches.isEmpty ? null : _replaceAll,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(context.tr('Semua')),
                ),
                _toggle(
                  label: 'Aa',
                  tooltip: context.tr('Bedakan huruf besar/kecil'),
                  active: _caseSensitive,
                  onPressed: () {
                    setState(() => _caseSensitive = !_caseSensitive);
                    _recompute(jump: true);
                  },
                ),
                _toggle(
                  label: '.*',
                  tooltip: context.tr('Mode regex'),
                  active: _regex,
                  onPressed: () {
                    setState(() => _regex = !_regex);
                    _recompute(jump: true);
                  },
                ),
              ],
            ),
            if (_error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 26, top: 2),
                  child: Text(
                    _error!,
                    style: TextStyle(fontSize: 11, color: scheme.error),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String hint,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      focusNode: controller == _findController ? _findFocus : null,
      autofocus: controller == _findController,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 6),
      ),
    );
  }

  Widget _iconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 19),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
    );
  }

  Widget _toggle({
    required String label,
    required String tooltip,
    required bool active,
    required VoidCallback onPressed,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          margin: const EdgeInsets.only(left: 2),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            color: active ? scheme.primary.withAlpha(38) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: active ? scheme.primary : scheme.outlineVariant,
              width: 0.8,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
