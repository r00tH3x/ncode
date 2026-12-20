import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/file_icons.dart';
import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/large_file.dart';
import '../core/saf_folder.dart';
import '../services/editor_session.dart';
import '../services/file_open_service.dart';
import '../services/saf_folder_service.dart';
import '../services/saf_import_service.dart';
import '../services/workspace_service.dart';

/// Penjelajah folder eksternal via SAF (baca/tulis lewat content URI).
class SafFolderBrowserScreen extends StatefulWidget {
  const SafFolderBrowserScreen({super.key, required this.folder});

  final SafFolderInfo folder;

  @override
  State<SafFolderBrowserScreen> createState() => _SafFolderBrowserScreenState();
}

class _SafFolderBrowserScreenState extends State<SafFolderBrowserScreen> {
  SafTreeListing? _listing;
  bool _loading = true;
  String? _error;
  String _currentPath = '';
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final service = context.read<SafFolderService>();
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final listing = await service.listFolder(widget.folder);
      if (!mounted || request != _request) {
        return;
      }
      var path = _currentPath;
      if (path.isNotEmpty &&
          !listing.entries.any((entry) => entry.isDir && entry.path == path)) {
        path = '';
      }
      setState(() {
        _listing = listing;
        _currentPath = path;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) {
        return;
      }
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  String? get _currentDocId {
    if (_currentPath.isEmpty) {
      return _listing?.rootDocId;
    }
    for (final entry in _listing?.entries ?? const <SafTreeEntry>[]) {
      if (entry.isDir && entry.path == _currentPath) {
        return entry.docId;
      }
    }
    return null;
  }

  List<SafTreeEntry> get _visibleEntries {
    final entries = (_listing?.entries ?? const <SafTreeEntry>[])
        .where((entry) => safParentPath(entry.path) == _currentPath)
        .toList();
    entries.sort((a, b) {
      if (a.isDir != b.isDir) {
        return a.isDir ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  void _notify(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _showError(BuildContext context, Object error, String fallback) {
    if (error is SafFolderException) {
      _notify(context.tr(error.message));
      return;
    }
    _notify(context.tr(fallback, {'error': error}));
  }

  Future<void> _openEntry(SafTreeEntry entry) async {
    final service = context.read<SafFolderService>();
    final session = context.read<EditorSession>();
    final localPath = safMirrorPath(
      service.mirrorRoot,
      widget.folder.id,
      entry.path,
    );
    if (localPath == null) {
      _notify(context.tr('Path file eksternal tidak valid.'));
      return;
    }
    if (entry.size > SafFolderService.maxFileBytes) {
      _notify(
        context.tr(
          'File terlalu besar untuk dibuka dari folder eksternal (maks. 16 MB).',
        ),
      );
      return;
    }
    final alreadyOpen = session.documents.any((doc) => doc.path == localPath);
    if (!alreadyOpen) {
      try {
        await service.fetchFileToMirror(widget.folder, entry);
      } catch (error) {
        if (mounted) {
          _showError(
            context,
            error,
            'Gagal membuka file eksternal: {error}',
          );
        }
        return;
      }
    }
    if (!mounted) {
      return;
    }
    await FileOpenService.openEditor(context, localPath, pushEditor: true);
  }

  Future<void> _copyToWorkspace(SafTreeEntry entry) async {
    final service = context.read<SafFolderService>();
    final workspace = context.read<WorkspaceService>();
    try {
      final target = await service.importToWorkspace(
        workspace,
        widget.folder,
        entry,
      );
      if (!mounted) {
        return;
      }
      _notify(
        context.tr('Disalin ke proyek: {name}', {
          'name': baseNameOf(target),
        }),
      );
    } catch (error) {
      if (mounted) {
        _showError(context, error, 'Gagal menyalin file: {error}');
      }
    }
  }

  Future<void> _createFile() async {
    final parentDocId = _currentDocId;
    if (parentDocId == null) {
      return;
    }
    final input = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        void submit() {
          if (formKey.currentState?.validate() ?? false) {
            Navigator.of(dialogContext).pop(input.text.trim());
          }
        }

        return AlertDialog(
          title: Text(dialogContext.tr('File baru di folder ini')),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: input,
              autofocus: true,
              decoration: InputDecoration(
                labelText: dialogContext.tr('Nama file'),
                hintText: dialogContext.tr('contoh: app.js'),
              ),
              validator: (value) {
                final trimmed = (value ?? '').trim();
                if (trimmed.isEmpty) {
                  return dialogContext.tr('Nama tidak boleh kosong');
                }
                if (!isValidSafEntryName(trimmed)) {
                  return dialogContext.tr('Nama file tidak valid.');
                }
                return null;
              },
              onFieldSubmitted: (_) => submit(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.tr('Batal')),
            ),
            FilledButton(
              onPressed: submit,
              child: Text(dialogContext.tr('Buat')),
            ),
          ],
        );
      },
    );
    input.dispose();
    if (name == null || !mounted) {
      return;
    }
    final service = context.read<SafFolderService>();
    try {
      await service.createFile(widget.folder, parentDocId, name);
      if (!mounted) {
        return;
      }
      _notify(context.tr('File dibuat: {name}', {'name': name}));
      await _reload();
    } catch (error) {
      if (mounted) {
        _showError(context, error, 'Gagal membuat file: {error}');
      }
    }
  }

  Future<void> _deleteEntry(SafTreeEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          dialogContext.tr('Hapus "{name}"?', {'name': entry.name}),
        ),
        content: Text(
          dialogContext.tr(
            'Item di folder eksternal akan dihapus permanen.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final service = context.read<SafFolderService>();
    final session = context.read<EditorSession>();
    final localPath = safMirrorPath(
      service.mirrorRoot,
      widget.folder.id,
      entry.path,
    );
    if (localPath != null) {
      // Tutup tab terkait tanpa menyimpan balik ke file yang akan dihapus.
      session.handlePathDeleted(localPath);
    }
    try {
      await service.deleteEntry(widget.folder, entry);
      if (!mounted) {
        return;
      }
      _notify(context.tr('Dihapus: {name}', {'name': entry.name}));
      await _reload();
    } catch (error) {
      if (mounted) {
        _showError(context, error, 'Gagal menghapus: {error}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = _visibleEntries;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr(widget.folder.name)),
            Text(
              _currentPath.isEmpty ? '/' : '/$_currentPath',
              style: Theme.of(context).textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Muat ulang'),
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _reload,
          ),
          IconButton(
            tooltip: context.tr('File baru di folder ini'),
            icon: const Icon(Icons.note_add_outlined),
            onPressed: _loading || _currentDocId == null ? null : _createFile,
          ),
        ],
      ),
      body: _loading && _listing == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _listing == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.folder_off_outlined,
                          size: 48,
                          color: scheme.error,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          context
                              .tr('Gagal membuka folder eksternal: {error}', {
                            'error': _error,
                          }),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _reload,
                          child: Text(context.tr('Coba lagi')),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.tr(
                                'File dibuka lewat salinan kerja lokal lalu '
                                'disimpan balik ke folder ini. Terminal, Git, '
                                'dan Dev Server tetap memakai proyek internal.',
                              ),
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_listing?.truncated == true)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                        child: Text(
                          context.tr(
                            'Sebagian isi folder tidak ditampilkan (batas daftar).',
                          ),
                          style: TextStyle(
                            color: scheme.error,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    if (_currentPath.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () {
                              setState(() {
                                _currentPath = safParentPath(_currentPath);
                              });
                            },
                            icon: const Icon(Icons.arrow_upward),
                            label: Text(context.tr('Folder induk')),
                          ),
                        ),
                      ),
                    const Divider(height: 1),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _reload,
                        child: entries.isEmpty
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                children: [
                                  const SizedBox(height: 80),
                                  Center(
                                    child: Text(
                                      context.tr('Folder kosong'),
                                    ),
                                  ),
                                ],
                              )
                            : ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                itemCount: entries.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (context, index) =>
                                    _buildEntry(context, entries[index]),
                              ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildEntry(BuildContext context, SafTreeEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    if (entry.isDir) {
      final icon = folderTypeIcon(expanded: false);
      return ListTile(
        leading: Icon(icon.icon, color: icon.color),
        title: Text(entry.name, overflow: TextOverflow.ellipsis),
        subtitle: Text(context.tr('Folder')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => setState(() => _currentPath = entry.path),
      );
    }
    final icon = fileTypeIconForPath(
      entry.path,
      fallbackColor: scheme.onSurfaceVariant,
    );
    return ListTile(
      leading: Icon(icon.icon, color: icon.color),
      title: Text(entry.name, overflow: TextOverflow.ellipsis),
      subtitle: entry.size > 0 ? Text(formatByteSize(entry.size)) : null,
      onTap: () => _openEntry(entry),
      trailing: PopupMenuButton<String>(
        onSelected: (value) {
          if (value == 'open') {
            _openEntry(entry);
          } else if (value == 'copy') {
            _copyToWorkspace(entry);
          } else if (value == 'delete') {
            _deleteEntry(entry);
          }
        },
        itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: 'open',
            child: Text(menuContext.tr('Buka')),
          ),
          PopupMenuItem<String>(
            value: 'copy',
            child: Text(menuContext.tr('Salin ke proyek aktif')),
          ),
          PopupMenuItem<String>(
            value: 'delete',
            child: Text(menuContext.tr('Hapus')),
          ),
        ],
      ),
    );
  }
}
