import 'package:flutter/material.dart';

import '../core/file_icons.dart';
import '../core/i18n.dart';
import '../models/workspace_entry.dart';

/// Membuka pencarian cepat nama file (quick open).
Future<void> showQuickOpenSheet({
  required BuildContext context,
  required List<WorkspaceEntry> files,
  required ValueChanged<WorkspaceEntry> onSelected,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final insets = MediaQuery.viewInsetsOf(sheetContext).bottom;
      final available = MediaQuery.sizeOf(sheetContext).height - insets;
      return Padding(
        padding: EdgeInsets.only(bottom: insets),
        child: SizedBox(
          height: available < 300 ? available : available * 0.78,
          child: _QuickOpenSheet(files: files, onSelected: onSelected),
        ),
      );
    },
  );
}

class _QuickOpenSheet extends StatefulWidget {
  const _QuickOpenSheet({required this.files, required this.onSelected});

  final List<WorkspaceEntry> files;
  final ValueChanged<WorkspaceEntry> onSelected;

  @override
  State<_QuickOpenSheet> createState() => _QuickOpenSheetState();
}

class _QuickOpenSheetState extends State<_QuickOpenSheet> {
  final TextEditingController _queryController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  List<WorkspaceEntry> _filtered() {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) {
      final files = List<WorkspaceEntry>.of(widget.files);
      files.sort(
        (a, b) => a.relativePath.toLowerCase().compareTo(
              b.relativePath.toLowerCase(),
            ),
      );
      return files;
    }

    final scored = <({WorkspaceEntry file, int score})>[];
    for (final file in widget.files) {
      final score = _fuzzyScore(file.relativePath, query);
      if (score >= 0) {
        scored.add((file: file, score: score));
      }
    }
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) {
        return byScore;
      }
      return a.file.relativePath
          .toLowerCase()
          .compareTo(b.file.relativePath.toLowerCase());
    });
    return scored.map((entry) => entry.file).toList(growable: false);
  }

  /// Skor fuzzy sederhana: semua huruf query harus muncul berurutan.
  int _fuzzyScore(String path, String query) {
    final lower = path.toLowerCase();
    var queryIndex = 0;
    var score = 0;
    var streak = 0;

    for (var i = 0; i < lower.length && queryIndex < query.length; i++) {
      if (lower[i] == query[queryIndex]) {
        queryIndex++;
        streak++;
        score += 2 + streak;
        if (i == 0 || lower[i - 1] == '/' || lower[i - 1] == '.') {
          score += 6;
        }
      } else {
        streak = 0;
      }
    }

    if (queryIndex < query.length) {
      return -1;
    }
    return score - (path.length ~/ 5);
  }

  void _choose(WorkspaceEntry entry) {
    Navigator.of(context).pop();
    widget.onSelected(entry);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final files = _filtered();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _queryController,
            autofocus: true,
            onChanged: (value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: context.tr('Cari nama file...'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Text(
                context.tr('{count} file', {'count': files.length}),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              Text(
                context.tr('huruf apa pun, urutan bebas'),
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        const Divider(height: 1),
        Expanded(
          child: files.isEmpty
              ? Center(
                  child: Text(
                    context.tr('Tidak ada file yang cocok'),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              : ListView.builder(
                  itemCount: files.length,
                  itemBuilder: (context, index) {
                    final file = files[index];
                    final icon = fileTypeIconForPath(
                      file.path,
                      fallbackColor: scheme.primary,
                    );
                    return ListTile(
                      dense: true,
                      leading: Icon(icon.icon, size: 20, color: icon.color),
                      title: Text(
                        file.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        file.relativePath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _choose(file),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
