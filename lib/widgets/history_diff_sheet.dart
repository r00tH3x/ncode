import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/text_diff.dart';

/// Menampilkan perbandingan antara snapshot riwayat dan isi editor sekarang.
/// Mengembalikan `true` kalau pengguna memilih memulihkan snapshot.
Future<bool?> showHistoryDiffSheet(
  BuildContext context, {
  required String title,
  required DateTime snapshotTime,
  required String oldText,
  required String newText,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final height = MediaQuery.sizeOf(sheetContext).height * 0.92;
      return SizedBox(
        height: height,
        child: _HistoryDiffView(
          title: title,
          snapshotTime: snapshotTime,
          oldText: oldText,
          newText: newText,
        ),
      );
    },
  );
}

class _HistoryDiffView extends StatefulWidget {
  const _HistoryDiffView({
    required this.title,
    required this.snapshotTime,
    required this.oldText,
    required this.newText,
  });

  final String title;
  final DateTime snapshotTime;
  final String oldText;
  final String newText;

  @override
  State<_HistoryDiffView> createState() => _HistoryDiffViewState();
}

class _HistoryDiffViewState extends State<_HistoryDiffView> {
  late final List<DiffLine> _diff;
  late final DiffStats _stats;
  late final List<DiffRow> _rows;

  @override
  void initState() {
    super.initState();
    _diff = computeLineDiff(widget.oldText, widget.newText);
    _stats = computeDiffStats(_diff);
    _rows = foldDiff(_diff);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stats = _stats;
    final rows = _rows;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
          child: Row(
            children: [
              Icon(Icons.difference_outlined, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Bandingkan snapshot'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.tr('{title} · {time} → sekarang', {
                        'title': widget.title,
                        'time': _formatTime(widget.snapshotTime),
                      }),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _DiffLegend(stats: stats),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.tr('Tutup'),
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: rows.isEmpty
              ? _NoChanges()
              : ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    if (row.isGap) {
                      return _GapRow(count: row.skipped);
                    }
                    return _DiffLineRow(line: row.line!);
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border(
                top: BorderSide(color: scheme.outlineVariant),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr(
                      'Pulihkan akan mengganti isi editor dengan snapshot ini. '
                      'Perubahan masih bisa di-undo.',
                    ),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(true),
                  icon: const Icon(Icons.restore, size: 18),
                  label: Text(context.tr('Pulihkan')),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DiffLegend extends StatelessWidget {
  const _DiffLegend({required this.stats});

  final DiffStats stats;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!stats.hasChanges) {
      return Row(
        children: [
          Icon(Icons.check_circle_outline, size: 15, color: scheme.primary),
          const SizedBox(width: 6),
          Text(
            context.tr('Tidak ada perbedaan'),
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        _StatChip(
          label: context.tr('+{count} baris', {'count': stats.added}),
          color: const Color(0xFF2E7D32),
        ),
        _StatChip(
          label: context.tr('−{count} baris', {'count': stats.removed}),
          color: scheme.error,
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _DiffLineRow extends StatelessWidget {
  const _DiffLineRow({required this.line});

  final DiffLine line;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isAdded = line.kind == DiffKind.added;
    final isRemoved = line.kind == DiffKind.removed;

    final background = isAdded
        ? const Color(0xFF2E7D32).withAlpha(28)
        : isRemoved
            ? scheme.error.withAlpha(24)
            : Colors.transparent;
    final sign = isAdded ? '+' : (isRemoved ? '−' : ' ');
    final signColor = isAdded
        ? const Color(0xFF66BB6A)
        : isRemoved
            ? scheme.error
            : Colors.transparent;

    return Container(
      color: background,
      padding: const EdgeInsets.only(right: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LineNumber(value: line.oldLine),
          _LineNumber(value: line.newLine, highlighted: isAdded),
          SizedBox(
            width: 16,
            child: Text(
              sign,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                height: 1.45,
                fontWeight: FontWeight.w700,
                color: signColor,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                line.text.isEmpty ? ' ' : line.text,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  height: 1.45,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LineNumber extends StatelessWidget {
  const _LineNumber({required this.value, this.highlighted = false});

  final int? value;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 36,
      child: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          value?.toString() ?? '',
          textAlign: TextAlign.right,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            height: 1.45,
            color: highlighted
                ? const Color(0xFF66BB6A)
                : scheme.onSurfaceVariant.withAlpha(150),
          ),
        ),
      ),
    );
  }
}

class _GapRow extends StatelessWidget {
  const _GapRow({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Expanded(child: Divider(color: scheme.outlineVariant)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              context.tr('{count} baris sama', {'count': count}),
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Divider(color: scheme.outlineVariant)),
        ],
      ),
    );
  }
}

class _NoChanges extends StatelessWidget {
  const _NoChanges();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline, size: 46, color: scheme.primary),
            const SizedBox(height: 10),
            Text(
              context.tr('Isi editor sama dengan snapshot ini'),
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr('Tidak ada baris yang ditambah atau dihapus.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatTime(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}
