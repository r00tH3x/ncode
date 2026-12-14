import 'package:flutter/material.dart';
import 'package:flutter_code_editor/flutter_code_editor.dart';
import 'package:provider/provider.dart';

import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../services/local_history_service.dart';
import 'history_diff_sheet.dart';

/// Menampilkan riwayat simpanan sebuah file dan memungkinkan pemulihan.
Future<void> showFileHistorySheet(
  BuildContext context, {
  required String path,
  required String title,
  required CodeController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final available = MediaQuery.sizeOf(sheetContext).height * 0.8;
      return SafeArea(
        child: SizedBox(
          height: available,
          child: _HistoryView(
            path: path,
            title: title,
            controller: controller,
          ),
        ),
      );
    },
  );
}

class _HistoryView extends StatefulWidget {
  const _HistoryView({
    required this.path,
    required this.title,
    required this.controller,
  });

  final String path;
  final String title;
  final CodeController controller;

  @override
  State<_HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<_HistoryView> {
  late Future<List<HistorySnapshot>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<HistorySnapshot>> _load() {
    return context.read<LocalHistoryService>().list(widget.path);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Riwayat file'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      widget.title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.tr('Hapus riwayat'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  await context.read<LocalHistoryService>().clear(widget.path);
                  if (!mounted) {
                    return;
                  }
                  setState(() => _future = _load());
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: FutureBuilder<List<HistorySnapshot>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final items = snapshot.data ?? const <HistorySnapshot>[];
              if (items.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      context.tr(
                        'Belum ada riwayat. Snapshot dibuat otomatis saat '
                        'file disimpan (maksimal setiap 45 detik).',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }
              return ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return ListTile(
                    leading: const Icon(Icons.history),
                    title: Text(_formatTime(item.createdAt)),
                    subtitle: Text(
                      context.tr('{size} · ketuk untuk bandingkan', {
                        'size': formatFileSize(item.size),
                      }),
                    ),
                    trailing: const Icon(Icons.difference_outlined),
                    onTap: () => _preview(item),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _preview(HistorySnapshot snapshot) async {
    final service = context.read<LocalHistoryService>();
    String content;
    try {
      content = await service.read(snapshot);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal membaca riwayat: {error}', {'error': error}),
          ),
        ),
      );
      return;
    }
    if (!mounted) {
      return;
    }

    final restore = await showHistoryDiffSheet(
      context,
      title: widget.title,
      snapshotTime: snapshot.createdAt,
      oldText: content,
      newText: widget.controller.fullText,
    );

    if (restore != true || !mounted) {
      return;
    }

    final controller = widget.controller;
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );
    controller.insertStr(content);
    controller.setCursor(0);
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('Snapshot dipulihkan'))),
    );
  }

  String _formatTime(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }
}
