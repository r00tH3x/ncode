import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/file_icons.dart';
import '../core/file_utils.dart';
import '../core/language_registry.dart';
import '../models/workspace_entry.dart';
import '../services/editor_session.dart';
import '../services/workspace_service.dart';

/// Dipanggil setelah isi file berhasil dibaca.
///
/// Pemanggil yang menentukan mau membuka tab baru atau push halaman editor.
typedef OpenDocumentCallback = Future<void> Function(String path, String text);

/// Pohon file workspace yang bisa dipakai di halaman utama maupun di panel
/// samping editor. Semua aksi (buat, ganti nama, hapus, buka) ada di sini.
class FileExplorer extends StatefulWidget {
  const FileExplorer({
    super.key,
    required this.onOpenDocument,
    this.activePath,
    this.compact = false,
    this.showToolbar = true,
  });

  final OpenDocumentCallback onOpenDocument;

  /// File yang sedang aktif di editor (untuk penanda baris).
  final String? activePath;

  /// Versi rapat untuk drawer / panel samping.
  final bool compact;

  final bool showToolbar;

  @override
  State<FileExplorer> createState() => _FileExplorerState();
}

class _TreeRow {
  const _TreeRow({required this.entry, required this.depth});

  final WorkspaceEntry entry;
  final int depth;
}

class _FileExplorerState extends State<FileExplorer> {
  final Set<String> _expanded = <String>{};
  bool _didExpandInitially = false;

  @override
  Widget build(BuildContext context) {
    final workspace = context.watch<WorkspaceService>();
    final tree = workspace.tree;

    if (!_didExpandInitially && tree != null) {
      _didExpandInitially = true;
      final initialTree = tree;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        setState(() {
          for (final entry in initialTree.children) {
            if (entry.isDirectory) {
              _expanded.add(entry.path);
            }
          }
        });
      });
    }

    final content = RefreshIndicator(
      onRefresh: workspace.refresh,
      child: _buildBody(context, workspace),
    );

    if (!widget.showToolbar) {
      return content;
    }

    return Column(
      children: [
        _buildToolbar(context, workspace),
        const Divider(height: 1),
        Expanded(child: content),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context, WorkspaceService workspace) {
    final scheme = Theme.of(context).colorScheme;

    if (widget.compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          children: [
            IconButton(
              tooltip: 'File baru',
              icon: const Icon(Icons.note_add_outlined, size: 20),
              onPressed: () => _createEntry(workspace, folder: false),
            ),
            IconButton(
              tooltip: 'Folder baru',
              icon: const Icon(Icons.create_new_folder_outlined, size: 20),
              onPressed: () => _createEntry(workspace, folder: true),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Muat ulang',
              icon: const Icon(Icons.refresh, size: 20),
              onPressed: workspace.refresh,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: () => _createEntry(workspace, folder: false),
            icon: const Icon(Icons.note_add_outlined, size: 18),
            label: const Text('File baru'),
          ),
          const SizedBox(width: 4),
          TextButton.icon(
            onPressed: () => _createEntry(workspace, folder: true),
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
            label: const Text('Folder baru'),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: workspace.refresh,
            icon: Icon(Icons.refresh, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, WorkspaceService workspace) {
    final tree = workspace.tree;

    if (workspace.isBusy && tree == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (tree == null || tree.children.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: widget.compact ? 40 : 90),
          ..._emptyState(context, workspace),
        ],
      );
    }

    final rows = _flatten(tree.children, 0);
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index];
        return _EntryTile(
          entry: row.entry,
          depth: row.depth,
          expanded: _expanded.contains(row.entry.path),
          selected: widget.activePath == row.entry.path,
          compact: widget.compact,
          onTap: () => _handleTap(workspace, row.entry),
          onLongPress: () => _showEntryActions(workspace, row.entry),
        );
      },
    );
  }

  List<Widget> _emptyState(BuildContext context, WorkspaceService workspace) {
    final scheme = Theme.of(context).colorScheme;
    return [
      Icon(
        Icons.folder_off_outlined,
        size: widget.compact ? 40 : 56,
        color: scheme.outline,
      ),
      const SizedBox(height: 12),
      Center(
        child: Text(
          'Belum ada file di workspace',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
        ),
      ),
      const SizedBox(height: 16),
      Center(
        child: FilledButton.icon(
          onPressed: () => workspace.createSampleProject(),
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: const Text('Buat proyek contoh'),
        ),
      ),
    ];
  }

  List<_TreeRow> _flatten(List<WorkspaceEntry> entries, int depth) {
    final rows = <_TreeRow>[];
    for (final entry in entries) {
      rows.add(_TreeRow(entry: entry, depth: depth));
      if (entry.isDirectory && _expanded.contains(entry.path)) {
        rows.addAll(_flatten(entry.children, depth + 1));
      }
    }
    return rows;
  }

  Future<void> _handleTap(
    WorkspaceService workspace,
    WorkspaceEntry entry,
  ) async {
    if (entry.isDirectory) {
      setState(() {
        if (!_expanded.remove(entry.path)) {
          _expanded.add(entry.path);
        }
      });
      return;
    }
    await _openFile(workspace, entry);
  }

  Future<void> _openFile(
    WorkspaceService workspace,
    WorkspaceEntry entry,
  ) async {
    if (isBinaryFile(entry.path)) {
      _snack('File biner belum bisa dibuka di editor');
      return;
    }

    if (entry.size > 2 * 1024 * 1024) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('File besar'),
          content: Text(
            'Ukuran file ${formatFileSize(entry.size)}. '
            'Editor bisa terasa lambat. Tetap buka?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Buka'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) {
        return;
      }
    }

    try {
      final text = await workspace.readText(entry.path);
      if (!mounted) {
        return;
      }
      await widget.onOpenDocument(entry.path, text);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _snack('Gagal membuka file: $error');
    }
  }

  Future<void> _createEntry(
    WorkspaceService workspace, {
    required bool folder,
    String? parentPath,
  }) async {
    final name = await _askName(
      title: folder ? 'Folder baru' : 'File baru',
      initial: folder ? 'Folder Baru' : 'index.html',
      hint: folder ? 'Nama folder' : 'contoh: app.js',
    );
    if (name == null || !mounted) {
      return;
    }

    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      _snack('Nama tidak boleh kosong');
      return;
    }

    try {
      final directory = parentPath ?? workspace.rootPath;
      if (folder) {
        await workspace.createFolder(directory, trimmed);
      } else {
        await workspace.createFile(directory, trimmed);
      }
      if (!mounted) {
        return;
      }
      if (parentPath != null) {
        setState(() => _expanded.add(parentPath));
      }
      _snack(folder ? 'Folder dibuat' : 'File dibuat');
    } catch (error) {
      if (!mounted) {
        return;
      }
      _snack('Gagal membuat: $error');
    }
  }

  Future<void> _showEntryActions(
    WorkspaceService workspace,
    WorkspaceEntry entry,
  ) async {
    final scheme = Theme.of(context).colorScheme;
    final icon = entry.isDirectory
        ? folderTypeIcon(expanded: false)
        : fileTypeIconForPath(entry.path, fallbackColor: scheme.primary);

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(icon.icon, color: icon.color),
              title: Text(
                entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                entry.relativePath,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('Ganti nama'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _rename(workspace, entry);
              },
            ),
            if (entry.isDirectory) ...[
              ListTile(
                leading: const Icon(Icons.note_add_outlined),
                title: const Text('File baru di folder ini'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _createEntry(
                    workspace,
                    folder: false,
                    parentPath: entry.path,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.create_new_folder_outlined),
                title: const Text('Folder baru di folder ini'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _createEntry(
                    workspace,
                    folder: true,
                    parentPath: entry.path,
                  );
                },
              ),
            ],
            ListTile(
              leading: Icon(Icons.delete_outline, color: scheme.error),
              title: Text('Hapus', style: TextStyle(color: scheme.error)),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _delete(workspace, entry);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _rename(
    WorkspaceService workspace,
    WorkspaceEntry entry,
  ) async {
    final name = await _askName(
      title: 'Ganti nama',
      initial: entry.name,
      hint: 'Nama baru',
    );
    if (name == null || !mounted) {
      return;
    }

    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return;
    }

    try {
      final newPath = await workspace.renameEntry(entry.path, trimmed);
      if (!mounted) {
        return;
      }
      context.read<EditorSession>().handlePathRenamed(entry.path, newPath);
      setState(() {
        _expanded.removeWhere(
          (path) => path == entry.path || path.startsWith('${entry.path}/'),
        );
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      _snack('Gagal mengganti nama: $error');
    }
  }

  Future<void> _delete(
    WorkspaceService workspace,
    WorkspaceEntry entry,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus item?'),
        content: Text('"${entry.name}" akan dihapus permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (ok != true) {
      return;
    }

    try {
      await workspace.deleteEntry(entry.path);
      if (!mounted) {
        return;
      }
      context.read<EditorSession>().handlePathDeleted(entry.path);
      setState(() {
        _expanded.removeWhere(
          (path) => path == entry.path || path.startsWith('${entry.path}/'),
        );
      });
      _snack('Dihapus: ${entry.name}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      _snack('Gagal menghapus: $error');
    }
  }

  Future<String?> _askName({
    required String title,
    required String initial,
    required String hint,
  }) async {
    final controller = TextEditingController(text: initial);
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: initial.length,
    );

    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: hint,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: const Text('Simpan'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  void _snack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.entry,
    required this.depth,
    required this.expanded,
    required this.selected,
    required this.compact,
    required this.onTap,
    required this.onLongPress,
  });

  final WorkspaceEntry entry;
  final int depth;
  final bool expanded;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = entry.isDirectory
        ? folderTypeIcon(expanded: expanded)
        : fileTypeIconForPath(entry.path, fallbackColor: scheme.primary);

    return Material(
      color: selected ? scheme.primary.withAlpha(28) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: EdgeInsets.only(
            left: 10 + depth * 16,
            right: 10,
            top: compact ? 8 : 11,
            bottom: compact ? 8 : 11,
          ),
          child: Row(
            children: [
              Icon(
                icon.icon,
                size: compact ? 18 : 20,
                color: icon.color,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 13 : 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (!entry.isDirectory) ...[
                const SizedBox(width: 8),
                Text(
                  formatFileSize(entry.size),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ] else
                Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
