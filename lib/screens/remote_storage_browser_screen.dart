import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/remote_storage.dart';
import '../core/remote_storage_client.dart';
import '../services/workspace_service.dart';

/// Penjelajah file remote untuk satu profil FTP/FTPS/WebDAV.
///
/// Koneksi dibuka saat layar ini dibuka dan ditutup saat layar ditutup.
/// Semua transfer hanya berjalan dari aksi eksplisit pengguna.
class RemoteStorageBrowserScreen extends StatefulWidget {
  const RemoteStorageBrowserScreen({
    super.key,
    required this.profile,
    this.passwordOverride,
  });

  final RemoteStorageProfile profile;

  /// Kata sandi sementara bila profil tidak menyimpan kata sandi.
  final String? passwordOverride;

  @override
  State<RemoteStorageBrowserScreen> createState() =>
      _RemoteStorageBrowserScreenState();
}

class _RemoteStorageBrowserScreenState
    extends State<RemoteStorageBrowserScreen> {
  RemoteStorageClient? _client;
  List<RemoteEntry> _entries = <RemoteEntry>[];
  String _path = '/';
  bool _connecting = true;
  bool _busy = false;
  String? _error;

  RemoteStorageProfile get _profile {
    final override = widget.passwordOverride;
    if (override == null) {
      return widget.profile;
    }
    return widget.profile.copyWith(password: override);
  }

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void dispose() {
    unawaited(_client?.close());
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _connecting = true;
      _error = null;
    });
    RemoteStorageClient? client;
    try {
      client = await connectRemoteStorage(_profile);
      if (!mounted) {
        await client.close();
        return;
      }
      _client = client;
      final initialPath =
          _profile.kind.isFtp ? _profile.normalizedBasePath : '/';
      final entries = await client.list(initialPath);
      if (!mounted) {
        return;
      }
      setState(() {
        _path = initialPath;
        _entries = entries;
        _connecting = false;
        _error = null;
      });
    } catch (error) {
      try {
        await client?.close();
      } catch (_) {
        // Abaikan.
      }
      _client = null;
      if (!mounted) {
        return;
      }
      setState(() {
        _connecting = false;
        _error = _describeError(error);
      });
    }
  }

  String _describeError(Object error) {
    if (error is RemoteStorageException) {
      return context.tr(error.message, error.args);
    }
    return context.tr('Terjadi kesalahan: {error}', {'error': error});
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _navigate(String path) async {
    final client = _client;
    if (client == null || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final entries = await client.list(path);
      if (!mounted) {
        return;
      }
      setState(() {
        _path = path;
        _entries = entries;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      _showMessage(
        context.tr('Gagal memuat folder: {error}', {
          'error': _describeError(error),
        }),
      );
    }
  }

  Future<void> _refresh() async {
    final client = _client;
    if (client == null || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final entries = await client.list(_path);
      if (!mounted) {
        return;
      }
      setState(() {
        _entries = entries;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        if (_entries.isEmpty) {
          _error = _describeError(error);
        }
      });
      if (_entries.isNotEmpty) {
        _showMessage(
          context.tr('Gagal memuat folder: {error}', {
            'error': _describeError(error),
          }),
        );
      }
    }
  }

  void _goUp() {
    if (_path == '/') {
      return;
    }
    _navigate(remoteParentPath(_path));
  }

  Future<String?> _askName({
    required String title,
    required String initial,
    required String confirmLabel,
  }) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: context.tr('Nama')),
          onSubmitted: (text) => Navigator.of(dialogContext).pop(text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(context.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  bool _nameExists(String name, {String? exceptPath}) {
    for (final entry in _entries) {
      if (entry.path == exceptPath) {
        continue;
      }
      if (entry.name.toLowerCase() == name.toLowerCase()) {
        return true;
      }
    }
    return false;
  }

  Future<void> _newFolder() async {
    final raw = await _askName(
      title: context.tr('Folder baru'),
      initial: '',
      confirmLabel: context.tr('Buat'),
    );
    if (raw == null || !mounted) {
      return;
    }
    final name = raw.trim();
    final invalid = validateRemoteEntryName(name);
    if (invalid != null) {
      _showMessage(context.tr(invalid));
      return;
    }
    if (_nameExists(name)) {
      _showMessage(context.tr('Nama sudah dipakai di folder ini.'));
      return;
    }
    final client = _client;
    if (client == null || _busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await client.createDirectory(joinRemotePath(_path, name));
      await _reloadAfterChange();
      _showMessage(context.tr('Folder dibuat.'));
    } catch (error) {
      if (mounted) {
        _showMessage(
          context.tr('Gagal membuat folder: {error}', {
            'error': _describeError(error),
          }),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _upload() async {
    if (_busy) {
      return;
    }
    Uint8List? bytes;
    String? name;
    try {
      final picked = await FilePicker.platform.pickFiles(withData: true);
      if (picked == null || picked.files.isEmpty) {
        return;
      }
      final file = picked.files.single;
      name = file.name;
      if (file.bytes != null) {
        bytes = file.bytes;
      } else if (file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
    } catch (error) {
      _showMessage(
        context.tr('Gagal membaca file: {error}', {
          'error': _describeError(error),
        }),
      );
      return;
    }
    if (bytes == null || !mounted) {
      return;
    }
    final invalid = validateRemoteEntryName(name);
    if (invalid != null) {
      _showMessage(context.tr(invalid));
      return;
    }
    if (bytes.length > kRemoteStorageMaxFileBytes) {
      _showMessage(
        context.tr('Ukuran file melebihi batas {limit}', {
          'limit': formatFileSize(kRemoteStorageMaxFileBytes),
        }),
      );
      return;
    }
    final exists = _entries.any(
      (entry) =>
          !entry.isDirectory && entry.name.toLowerCase() == name!.toLowerCase(),
    );
    if (exists) {
      final overwrite = await _confirm(
        title: context.tr('File "{name}" sudah ada di server. Timpa?', {
          'name': name,
        }),
        message: context.tr('File lama di server akan diganti.'),
        confirmLabel: context.tr('Timpa'),
      );
      if (overwrite != true || !mounted) {
        return;
      }
    }
    final client = _client;
    if (client == null || _busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      final target = joinRemotePath(_path, name);
      await client.upload(target, bytes);
      await _reloadAfterChange();
      _showMessage(
        context.tr('File diunggah ke {path}', {'path': target}),
      );
    } catch (error) {
      if (mounted) {
        _showMessage(
          context.tr('Gagal mengunggah: {error}', {
            'error': _describeError(error),
          }),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<bool?> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _reloadAfterChange() async {
    final client = _client;
    if (client == null) {
      return;
    }
    final entries = await client.list(_path);
    if (!mounted) {
      return;
    }
    setState(() => _entries = entries);
  }

  Future<void> _download(RemoteEntry entry) async {
    if (_busy) {
      return;
    }
    final workspace = context.read<WorkspaceService>();
    final root = workspace.rootDirectory;
    if (root == null) {
      _showMessage(context.tr('Workspace belum siap'));
      return;
    }
    final invalid = validateRemoteEntryName(entry.name);
    if (invalid != null) {
      _showMessage(context.tr(invalid));
      return;
    }
    final client = _client;
    if (client == null) {
      return;
    }
    setState(() => _busy = true);
    String? savedName;
    try {
      final bytes = await client.download(entry.path);
      if (!mounted) {
        return;
      }
      final destination = _uniqueLocalFile(root.path, entry.name);
      await destination.writeAsBytes(bytes, flush: true);
      savedName = baseNameOf(destination.path);
      await workspace.refresh();
    } catch (error) {
      if (mounted) {
        _showMessage(
          context.tr('Gagal mengunduh: {error}', {
            'error': _describeError(error),
          }),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    if (savedName != null && mounted) {
      _showMessage(
        context.tr('File diunduh ke {name}', {'name': savedName}),
      );
    }
  }

  File _uniqueLocalFile(String rootPath, String name) {
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final extension = dot > 0 ? name.substring(dot) : '';
    var counter = 0;
    while (true) {
      final candidateName = counter == 0 ? name : '$base($counter)$extension';
      final candidate = File('$rootPath/$candidateName');
      final occupied = FileSystemEntity.typeSync(
            candidate.path,
            followLinks: false,
          ) !=
          FileSystemEntityType.notFound;
      if (!occupied) {
        return candidate;
      }
      counter++;
    }
  }

  Future<void> _rename(RemoteEntry entry) async {
    final raw = await _askName(
      title: context.tr('Ubah nama'),
      initial: entry.name,
      confirmLabel: context.tr('Simpan'),
    );
    if (raw == null || !mounted) {
      return;
    }
    final name = raw.trim();
    if (name == entry.name) {
      return;
    }
    final invalid = validateRemoteEntryName(name);
    if (invalid != null) {
      _showMessage(context.tr(invalid));
      return;
    }
    if (_nameExists(name, exceptPath: entry.path)) {
      _showMessage(context.tr('Nama sudah dipakai di folder ini.'));
      return;
    }
    final client = _client;
    if (client == null || _busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await client.rename(
        entry.path,
        joinRemotePath(_path, name),
        isDirectory: entry.isDirectory,
      );
      await _reloadAfterChange();
      _showMessage(context.tr('Nama diubah.'));
    } catch (error) {
      if (mounted) {
        _showMessage(
          context.tr('Gagal mengubah nama: {error}', {
            'error': _describeError(error),
          }),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _delete(RemoteEntry entry) async {
    final confirmed = await _confirm(
      title: context.tr('Hapus "{name}"?', {'name': entry.name}),
      message: entry.isDirectory
          ? context.tr(
              'Folder beserta isinya di server remote akan dihapus permanen.',
            )
          : context.tr('File di server remote akan dihapus permanen.'),
      confirmLabel: context.tr('Hapus'),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final client = _client;
    if (client == null || _busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await client.delete(entry.path, isDirectory: entry.isDirectory);
      await _reloadAfterChange();
      _showMessage(context.tr('Item dihapus.'));
    } catch (error) {
      if (mounted) {
        _showMessage(
          context.tr('Gagal menghapus: {error}', {
            'error': _describeError(error),
          }),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _showActions(RemoteEntry entry) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                entry.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                entry.isDirectory
                    ? sheetContext.tr('Folder')
                    : _entrySubtitle(sheetContext, entry),
              ),
            ),
            const Divider(height: 1),
            if (!entry.isDirectory)
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: Text(sheetContext.tr('Unduh ke proyek')),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _download(entry);
                },
              ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: Text(sheetContext.tr('Ubah nama')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _rename(entry);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(sheetContext).colorScheme.error,
              ),
              title: Text(
                sheetContext.tr('Hapus'),
                style: TextStyle(
                  color: Theme.of(sheetContext).colorScheme.error,
                ),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _delete(entry);
              },
            ),
          ],
        ),
      ),
    );
  }

  String _entrySubtitle(BuildContext context, RemoteEntry entry) {
    final parts = <String>[];
    if (entry.size != null) {
      parts.add(formatFileSize(entry.size!));
    }
    final modified = entry.modified;
    if (modified != null) {
      final local = modified.toLocal();
      String two(int value) => value.toString().padLeft(2, '0');
      parts.add(
        '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}',
      );
    }
    return parts.isEmpty ? context.tr('File') : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = _profile;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          profile.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Muat ulang'),
            onPressed: _connecting || _busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            tooltip: context.tr('Aksi folder'),
            enabled: !_connecting && _client != null,
            onSelected: (value) {
              if (value == 'folder') {
                _newFolder();
              } else if (value == 'upload') {
                _upload();
              }
            },
            itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'folder',
                child: Text(menuContext.tr('Folder baru')),
              ),
              PopupMenuItem<String>(
                value: 'upload',
                child: Text(menuContext.tr('Unggah file')),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: theme.colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.fromLTRB(4, 2, 12, 2),
            child: Row(
              children: [
                IconButton(
                  tooltip: context.tr('Folder induk'),
                  onPressed:
                      _connecting || _busy || _path == '/' ? null : _goUp,
                  icon: const Icon(Icons.arrow_upward),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(
                      _path,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_busy || _connecting) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _buildBody(theme)),
        ],
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_connecting) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                context.tr('Menghubungkan ke {target}…', {
                  'target': _profile.target,
                }),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    if (_error != null && _entries.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_outlined,
                size: 52,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.error),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _client == null ? _connect : _refresh,
                icon: const Icon(Icons.refresh),
                label: Text(context.tr('Coba lagi')),
              ),
            ],
          ),
        ),
      );
    }
    if (_entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.folder_open_outlined,
              size: 52,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(context.tr('Folder kosong')),
          ],
        ),
      );
    }
    final sorted = List<RemoteEntry>.of(_entries)
      ..sort((a, b) {
        if (a.isDirectory != b.isDirectory) {
          return a.isDirectory ? -1 : 1;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: sorted.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final entry = sorted[index];
        return ListTile(
          leading: Icon(
            entry.isDirectory
                ? Icons.folder_outlined
                : Icons.insert_drive_file_outlined,
            color: entry.isDirectory ? theme.colorScheme.primary : null,
          ),
          title: Text(
            entry.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            entry.isDirectory
                ? context.tr('Folder')
                : _entrySubtitle(context, entry),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () {
            if (entry.isDirectory) {
              _navigate(entry.path);
            } else {
              _showActions(entry);
            }
          },
          trailing: IconButton(
            tooltip: context.tr('Aksi item'),
            onPressed: () => _showActions(entry),
            icon: const Icon(Icons.more_vert),
          ),
        );
      },
    );
  }
}
