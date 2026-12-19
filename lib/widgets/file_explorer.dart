import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/file_icons.dart';
import '../core/file_tree_ops.dart';
import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../models/workspace_entry.dart';
import '../services/editor_session.dart';
import '../services/workspace_service.dart';

/// Dipanggil saat sebuah file diketuk di pohon proyek.
///
/// Pemanggil yang menentukan cara membuka (editor, mode ringan, atau
/// penampil file besar).
typedef OpenDocumentCallback = Future<void> Function(String path);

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

class _CreateRequest {
  const _CreateRequest({required this.name, required this.parentPath});

  final String name;
  final String parentPath;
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
              tooltip: context.tr('File baru'),
              icon: const Icon(Icons.note_add_outlined, size: 20),
              onPressed: () => _createEntry(workspace, folder: false),
            ),
            IconButton(
              tooltip: context.tr('Folder baru'),
              icon: const Icon(Icons.create_new_folder_outlined, size: 20),
              onPressed: () => _createEntry(workspace, folder: true),
            ),
            const Spacer(),
            IconButton(
              tooltip: context.tr('Muat ulang'),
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
            label: Text(context.tr('File baru')),
          ),
          const SizedBox(width: 4),
          TextButton.icon(
            onPressed: () => _createEntry(workspace, folder: true),
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
            label: Text(context.tr('Folder baru')),
          ),
          const Spacer(),
          IconButton(
            tooltip: context.tr('Muat ulang'),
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
          onMenu: () => _showEntryActions(workspace, row.entry),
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
          context.tr('Belum ada file di workspace'),
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
        ),
      ),
      const SizedBox(height: 16),
      Center(
        child: FilledButton.icon(
          onPressed: () => workspace.createSampleProject(),
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: Text(context.tr('Buat proyek contoh')),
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
    await _openFile(entry);
  }

  Future<void> _openFile(WorkspaceEntry entry) async {
    await widget.onOpenDocument(entry.path);
  }

  Future<void> _createEntry(
    WorkspaceService workspace, {
    required bool folder,
    String? parentPath,
  }) async {
    final choices = buildFolderChoices(
      rootPath: workspace.rootPath,
      tree: workspace.tree,
    );
    if (choices.isEmpty) {
      _snack(context.tr('Folder tujuan tidak ditemukan'));
      return;
    }

    final requested = await _askCreateEntry(
      folder: folder,
      choices: choices,
      initialParent: parentPath ?? workspace.rootPath,
    );
    if (requested == null || !mounted) {
      return;
    }

    final trimmed = requested.name.trim();
    if (trimmed.isEmpty) {
      _snack(context.tr('Nama tidak boleh kosong'));
      return;
    }

    final directory = requested.parentPath;
    try {
      final createdPath = folder
          ? await workspace.createFolder(directory, trimmed)
          : await workspace.createFile(directory, trimmed);
      if (!mounted) {
        return;
      }
      setState(() {
        _expanded.add(directory);
        if (folder) {
          _expanded.add(createdPath);
        }
      });
      _snack(
        context.tr(
          folder ? 'Folder dibuat: {folder}' : 'File dibuat: {folder}',
          {'folder': _destinationLabel(workspace, directory)},
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _snack(
        context.tr(
          'Gagal membuat: {error}',
          {'error': _describeError(error)},
        ),
      );
    }
  }

  Future<_CreateRequest?> _askCreateEntry({
    required bool folder,
    required List<FolderDestination> choices,
    required String initialParent,
  }) async {
    final controller = TextEditingController(
      text: folder ? context.tr('Folder Baru') : 'index.html',
    );
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );
    var selectedFolder = choices.any((choice) => choice.path == initialParent)
        ? initialParent
        : choices.first.path;

    try {
      return await showDialog<_CreateRequest>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(
              folder ? context.tr('Folder baru') : context.tr('File baru'),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: folder
                          ? context.tr('Nama folder')
                          : context.tr('Nama file'),
                      hintText: folder
                          ? context.tr('contoh: komponen')
                          : context.tr('contoh: app.js'),
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (value) => Navigator.of(dialogContext).pop(
                      _CreateRequest(
                        name: value,
                        parentPath: selectedFolder,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey<String>('create-destination'),
                    value: selectedFolder,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: context.tr('Folder tujuan'),
                      helperText: context.tr(
                        'Item baru dibuat di dalam folder ini.',
                      ),
                      helperMaxLines: 2,
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      for (final choice in choices)
                        DropdownMenuItem<String>(
                          value: choice.path,
                          child: Row(
                            children: [
                              Icon(
                                choice.isRoot
                                    ? Icons.home_outlined
                                    : Icons.folder_outlined,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  choice.isRoot
                                      ? context.tr('Akar proyek')
                                      : choice.relativePath,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }
                      setDialogState(() => selectedFolder = value);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(context.tr('Batal')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(
                  _CreateRequest(
                    name: controller.text,
                    parentPath: selectedFolder,
                  ),
                ),
                child: Text(context.tr('Simpan')),
              ),
            ],
          ),
        ),
      );
    } finally {
      controller.dispose();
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
              title: Text(sheetContext.tr('Ganti nama')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _rename(workspace, entry);
              },
            ),
            if (entry.isDirectory) ...[
              ListTile(
                leading: const Icon(Icons.note_add_outlined),
                title: Text(sheetContext.tr('File baru di folder ini')),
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
                title: Text(sheetContext.tr('Folder baru di folder ini')),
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
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.drive_file_move_outline),
              title: Text(sheetContext.tr('Pindah ke…')),
              subtitle: Text(
                sheetContext.tr('Pilih folder tujuan di proyek ini'),
                style: const TextStyle(fontSize: 11.5),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _moveEntry(workspace, entry);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_all_outlined),
              title: Text(sheetContext.tr('Salin ke…')),
              subtitle: Text(
                sheetContext.tr('Buat salinan di folder lain atau folder ini'),
                style: const TextStyle(fontSize: 11.5),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _copyEntry(workspace, entry);
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(Icons.delete_outline, color: scheme.error),
              title: Text(
                sheetContext.tr('Hapus'),
                style: TextStyle(color: scheme.error),
              ),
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

  String _destinationLabel(WorkspaceService workspace, String dirPath) {
    final root = workspace.rootPath;
    if (dirPath == root) {
      return context.tr('Akar proyek');
    }
    if (root.isNotEmpty && dirPath.startsWith('$root/')) {
      return dirPath.substring(root.length + 1);
    }
    return baseNameOf(dirPath);
  }

  String _describeError(Object error) {
    if (error is WorkspaceOperationException) {
      return context.tr(error.message);
    }
    return '$error';
  }

  Future<String?> _pickDestination(
    WorkspaceService workspace,
    WorkspaceEntry entry, {
    required bool forMove,
  }) async {
    final choices = buildFolderDestinations(
      rootPath: workspace.rootPath,
      tree: workspace.tree,
      sourcePath: entry.path,
      sourceIsDirectory: entry.isDirectory,
      forMove: forMove,
    );
    if (choices.isEmpty) {
      _snack(context.tr('Tidak ada folder tujuan lain.'));
      return null;
    }
    final scheme = Theme.of(context).colorScheme;
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.72;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(
                  title: Text(
                    forMove
                        ? sheetContext.tr('Pindah "{name}" ke…', {
                            'name': entry.name,
                          })
                        : sheetContext.tr('Salin "{name}" ke…', {
                            'name': entry.name,
                          }),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    forMove
                        ? sheetContext.tr(
                            'Tab yang terbuka ikut dipindahkan ke path baru.',
                          )
                        : sheetContext.tr(
                            'Kalau nama sudah ada, salinan diberi akhiran unik.',
                          ),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: choices.length,
                    itemBuilder: (context, index) {
                      final choice = choices[index];
                      return ListTile(
                        contentPadding: EdgeInsets.only(
                          left: 16 + choice.depth * 16,
                          right: 16,
                        ),
                        leading: Icon(
                          choice.isRoot
                              ? Icons.home_outlined
                              : Icons.folder_outlined,
                          color: scheme.primary,
                        ),
                        title: Text(
                          choice.isRoot
                              ? context.tr('Akar proyek')
                              : baseNameOf(choice.path),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: choice.isRoot
                            ? null
                            : Text(
                                choice.relativePath,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                        onTap: () =>
                            Navigator.of(sheetContext).pop(choice.path),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _moveEntry(
    WorkspaceService workspace,
    WorkspaceEntry entry,
  ) async {
    final destination = await _pickDestination(
      workspace,
      entry,
      forMove: true,
    );
    if (destination == null || !mounted) {
      return;
    }
    try {
      final oldPath = entry.path;
      final newPath = await workspace.moveEntry(oldPath, destination);
      if (!mounted) {
        return;
      }
      if (newPath != oldPath) {
        context.read<EditorSession>().handlePathRenamed(oldPath, newPath);
        setState(() {
          final nextExpanded = <String>{};
          for (final path in _expanded) {
            if (path == oldPath || path.startsWith('$oldPath/')) {
              nextExpanded.add('$newPath${path.substring(oldPath.length)}');
            } else {
              nextExpanded.add(path);
            }
          }
          if (entry.isDirectory) {
            nextExpanded.add(newPath);
          }
          nextExpanded.add(destination);
          _expanded
            ..clear()
            ..addAll(nextExpanded);
        });
      }
      _snack(
        context.tr('Dipindahkan ke {folder}', {
          'folder': _destinationLabel(workspace, destination),
        }),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _snack(
        context.tr('Gagal memindahkan: {error}', {
          'error': _describeError(error),
        }),
      );
    }
  }

  Future<void> _copyEntry(
    WorkspaceService workspace,
    WorkspaceEntry entry,
  ) async {
    final destination = await _pickDestination(
      workspace,
      entry,
      forMove: false,
    );
    if (destination == null || !mounted) {
      return;
    }
    try {
      final newPath = await workspace.copyEntry(entry.path, destination);
      if (!mounted) {
        return;
      }
      setState(() {
        _expanded.add(destination);
        if (entry.isDirectory) {
          _expanded.add(newPath);
        }
      });
      _snack(
        context.tr('Disalin ke {folder}', {
          'folder': _destinationLabel(workspace, destination),
        }),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _snack(
        context.tr('Gagal menyalin: {error}', {
          'error': _describeError(error),
        }),
      );
    }
  }

  Future<void> _rename(
    WorkspaceService workspace,
    WorkspaceEntry entry,
  ) async {
    final name = await _askName(
      title: context.tr('Ganti nama'),
      initial: entry.name,
      hint: context.tr('Nama baru'),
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
      _snack(
        context.tr('Gagal mengganti nama: {error}', {
          'error': _describeError(error),
        }),
      );
    }
  }

  Future<void> _delete(
    WorkspaceService workspace,
    WorkspaceEntry entry,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Hapus item?')),
        content: Text(
          dialogContext.tr('"{name}" akan dihapus permanen.', {
            'name': entry.name,
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Hapus')),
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
      _snack(context.tr('Dihapus: {name}', {'name': entry.name}));
    } catch (error) {
      if (!mounted) {
        return;
      }
      _snack(context.tr('Gagal menghapus: {error}', {'error': error}));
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
              child: Text(dialogContext.tr('Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: Text(dialogContext.tr('Simpan')),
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
    required this.onMenu,
  });

  final WorkspaceEntry entry;
  final int depth;
  final bool expanded;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onMenu;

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
              const SizedBox(width: 2),
              IconButton(
                tooltip: context.tr('Aksi item'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
                iconSize: 18,
                onPressed: onMenu,
                icon: Icon(
                  Icons.more_vert,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
