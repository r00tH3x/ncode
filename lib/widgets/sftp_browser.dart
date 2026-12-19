import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/language_registry.dart';
import '../core/remote_file.dart';
import '../core/sftp_path.dart';
import '../core/ssh_profile.dart';
import '../services/file_open_service.dart';
import '../services/remote_edit_service.dart';

/// Browser file remote lewat SFTP: jelajah folder, unduh ke proyek, unggah,
/// ganti nama, dan hapus.
class SftpBrowser extends StatefulWidget {
  const SftpBrowser({
    super.key,
    required this.sftp,
    required this.profile,
    required this.projectRoot,
    required this.projectName,
  });

  final SftpClient sftp;
  final SshProfile profile;
  final String projectRoot;
  final String projectName;

  @override
  State<SftpBrowser> createState() => _SftpBrowserState();
}

class _SftpBrowserState extends State<SftpBrowser> {
  static const int _maxTransferBytes = 64 * 1024 * 1024;

  SftpClient? _sftp;
  String _path = '/';
  List<SftpName> _entries = <SftpName>[];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final home = await widget.sftp.absolute('.');
      _sftp = widget.sftp;
      await _load(home);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = context.tr('Gagal membuka SFTP: {error}', {
          'error': error,
        });
      });
    }
  }

  Future<void> _load(String path) async {
    final sftp = _sftp;
    if (sftp == null) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final normalized = normalizeSftpPath(path);
    try {
      final entries = await sftp.listdir(normalized);
      entries.sort((a, b) {
        final aDir = a.attr.isDirectory;
        final bDir = b.attr.isDirectory;
        if (aDir != bDir) {
          return aDir ? -1 : 1;
        }
        return a.filename.toLowerCase().compareTo(b.filename.toLowerCase());
      });
      if (!mounted) {
        return;
      }
      setState(() {
        _path = normalized;
        _entries = entries
            .where((entry) => entry.filename != '.' && entry.filename != '..')
            .toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = context.tr('Gagal membaca folder: {error}', {
          'error': error,
        });
      });
    }
  }

  void _showMessage(String message, {SnackBarAction? action}) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  Future<void> _runBusy(Future<void> Function() action) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        _showMessage(
          context.tr('Operasi SFTP gagal: {error}', {'error': error}),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<String?> _askText({
    required String title,
    required String label,
    String initial = '',
    String? hint,
    String? confirmLabel,
  }) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
          ),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(context.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(confirmLabel ?? context.tr('Lanjut')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null) {
      return null;
    }
    final trimmed = result.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  bool _isSafeLocalName(String name) {
    if (name.startsWith('/') || name.contains('\\')) {
      return false;
    }
    return !name
        .split('/')
        .any((segment) => segment == '..' || segment.isEmpty);
  }

  Future<void> _openInEditor(SftpName entry) async {
    final remotePath = joinSftpPath(_path, entry.filename);
    final viewerCandidate = isBinaryFile(remotePath);
    final size = entry.attr.size ?? 0;
    final limit = viewerCandidate
        ? RemoteEditService.maxViewerBytes
        : RemoteEditService.maxEditBytes;
    if (size > limit) {
      _showMessage(
        viewerCandidate
            ? context.tr(
                'File terlalu besar untuk dilihat langsung (maksimal 32 MB).',
              )
            : context.tr(
                'File terlalu besar untuk diedit langsung (maksimal 2 MB).',
              ),
      );
      return;
    }
    final remote = context.read<RemoteEditService>();
    final ref = RemoteFileRef(
      profileId: widget.profile.id,
      remotePath: remotePath,
      host: widget.profile.host,
      username: widget.profile.username,
      port: widget.profile.port,
      profileName: widget.profile.name,
    );
    await _runBusy(() async {
      final bytes = viewerCandidate
          ? await remote.readViewerFile(ref)
          : await remote.readFile(ref);
      if (!mounted) {
        return;
      }
      await FileOpenService.openRemoteFile(
        context,
        ref: ref,
        bytes: bytes,
        pushEditor: true,
      );
    });
  }

  Future<void> _download(SftpName entry) async {
    final sftp = _sftp;
    if (sftp == null) {
      return;
    }
    final size = entry.attr.size ?? 0;
    if (size > _maxTransferBytes) {
      _showMessage(
        context.tr(
          'File terlalu besar untuk diunduh di HP (maksimal 64 MB).',
        ),
      );
      return;
    }

    final destName = await _askText(
      title: context.tr('Unduh ke proyek'),
      label: context.tr('Nama file di proyek'),
      initial: entry.filename,
      confirmLabel: context.tr('Unduh'),
    );
    if (destName == null) {
      return;
    }
    if (!_isSafeLocalName(destName)) {
      _showMessage(context.tr('Nama file tidak valid.'));
      return;
    }

    if (widget.projectRoot.trim().isEmpty) {
      _showMessage(context.tr('Folder proyek tidak tersedia.'));
      return;
    }

    final localPath = '${widget.projectRoot}/$destName';
    final localFile = File(localPath);
    if (await localFile.exists()) {
      if (!mounted) {
        return;
      }
      final overwrite = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.tr('Timpa file?')),
          content: Text(
            context.tr('File "{name}" sudah ada di proyek.', {
              'name': destName,
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(context.tr('Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(context.tr('Timpa')),
            ),
          ],
        ),
      );
      if (overwrite != true) {
        return;
      }
    }

    await _runBusy(() async {
      final remotePath = joinSftpPath(_path, entry.filename);
      final file = await sftp.open(remotePath);
      final bytes = await file.readBytes();
      await file.close();

      await localFile.parent.create(recursive: true);
      await localFile.writeAsBytes(bytes, flush: true);

      if (!mounted) {
        return;
      }
      _showMessage(
        context.tr('Diunduh ke {path}', {'path': destName}),
        action: SnackBarAction(
          label: context.tr('Buka'),
          onPressed: () {
            FileOpenService.openEditor(context, localPath, pushEditor: true);
          },
        ),
      );
    });
  }

  Future<void> _upload() async {
    final sftp = _sftp;
    if (sftp == null) {
      return;
    }
    final picked = await FilePicker.platform.pickFiles(withData: true);
    if (picked == null || picked.files.isEmpty) {
      return;
    }
    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null) {
      _showMessage(context.tr('File tidak bisa dibaca dari penyimpanan.'));
      return;
    }
    if (bytes.length > _maxTransferBytes) {
      _showMessage(
        context.tr('File terlalu besar untuk diunggah (maksimal 64 MB).'),
      );
      return;
    }

    final exists = _entries.any((entry) => entry.filename == file.name);
    if (exists) {
      if (!mounted) {
        return;
      }
      final overwrite = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.tr('Timpa file remote?')),
          content: Text(
            context.tr('"{name}" sudah ada di folder ini.', {
              'name': file.name,
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(context.tr('Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(context.tr('Timpa')),
            ),
          ],
        ),
      );
      if (overwrite != true) {
        return;
      }
    }

    await _runBusy(() async {
      final remotePath = joinSftpPath(_path, file.name);
      final remote = await sftp.open(
        remotePath,
        mode: SftpFileOpenMode.write |
            SftpFileOpenMode.create |
            SftpFileOpenMode.truncate,
      );
      await remote.writeBytes(bytes);
      await remote.close();
      await _load(_path);
      _showMessage(
        context.tr('Diunggah: {name}', {'name': file.name}),
      );
    });
  }

  Future<void> _createFolder() async {
    final sftp = _sftp;
    if (sftp == null) {
      return;
    }
    final name = await _askText(
      title: context.tr('Folder baru'),
      label: context.tr('Nama folder'),
      confirmLabel: context.tr('Buat'),
    );
    if (name == null) {
      return;
    }
    await _runBusy(() async {
      await sftp.mkdir(joinSftpPath(_path, name));
      await _load(_path);
      _showMessage(context.tr('Folder dibuat: {name}', {'name': name}));
    });
  }

  Future<void> _goToPath() async {
    final path = await _askText(
      title: context.tr('Lompat ke folder'),
      label: context.tr('Path remote'),
      initial: _path,
      confirmLabel: context.tr('Buka'),
    );
    if (path != null) {
      await _load(path);
    }
  }

  Future<void> _rename(SftpName entry) async {
    final sftp = _sftp;
    if (sftp == null) {
      return;
    }
    final name = await _askText(
      title: context.tr('Ganti nama'),
      label: context.tr('Nama baru'),
      initial: entry.filename,
      confirmLabel: context.tr('Simpan'),
    );
    if (name == null || name == entry.filename) {
      return;
    }
    await _runBusy(() async {
      await sftp.rename(
        joinSftpPath(_path, entry.filename),
        joinSftpPath(_path, name),
      );
      await _load(_path);
      _showMessage(context.tr('Nama diubah menjadi {name}', {'name': name}));
    });
  }

  Future<void> _delete(SftpName entry) async {
    final sftp = _sftp;
    if (sftp == null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('Hapus "{name}"?', {'name': entry.filename})),
        content: Text(
          entry.attr.isDirectory
              ? context.tr('Folder harus kosong untuk bisa dihapus.')
              : context.tr('File remote akan dihapus permanen.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.tr('Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await _runBusy(() async {
      final path = joinSftpPath(_path, entry.filename);
      if (entry.attr.isDirectory) {
        await sftp.rmdir(path);
      } else {
        await sftp.remove(path);
      }
      await _load(_path);
      _showMessage(
        context.tr('Dihapus: {name}', {'name': entry.filename}),
      );
    });
  }

  Future<void> _showInfo(SftpName entry) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(entry.filename),
        content: SelectableText(
          <String>[
            context.tr('Path: {path}', {
              'path': joinSftpPath(_path, entry.filename),
            }),
            context.tr('Ukuran: {size}', {
              'size': formatFileSize(entry.attr.size ?? 0),
            }),
            if ((entry.attr.modifyTime ?? 0) > 0)
              context.tr('Diubah: {time}', {
                'time': _formatRemoteTime(entry.attr.modifyTime),
              }),
            context.tr('Izin: {mode}', {
              'mode': entry.attr.mode == null
                  ? '-'
                  : '0${entry.attr.mode!.value.toRadixString(8)}',
            }),
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(context.tr('Tutup')),
          ),
        ],
      ),
    );
  }

  String _formatRemoteTime(int? seconds) {
    if (seconds == null || seconds <= 0) {
      return '-';
    }
    final date = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Material(
          color: theme.colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
            child: Row(
              children: [
                IconButton(
                  tooltip: context.tr('Folder induk'),
                  onPressed:
                      _path == '/' ? null : () => _load(parentSftpPath(_path)),
                  icon: const Icon(Icons.arrow_upward),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Text(
                      _path,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Muat ulang'),
                  onPressed: _loading ? null : () => _load(_path),
                  icon: const Icon(Icons.refresh),
                ),
                PopupMenuButton<String>(
                  tooltip: context.tr('Aksi SFTP'),
                  onSelected: (value) {
                    if (value == 'upload') {
                      _upload();
                    } else if (value == 'mkdir') {
                      _createFolder();
                    } else if (value == 'goto') {
                      _goToPath();
                    }
                  },
                  itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'upload',
                      child: Text(menuContext.tr('Unggah file')),
                    ),
                    PopupMenuItem<String>(
                      value: 'mkdir',
                      child: Text(menuContext.tr('Folder baru')),
                    ),
                    PopupMenuItem<String>(
                      value: 'goto',
                      child: Text(menuContext.tr('Lompat ke folder')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _initialize,
                  icon: const Icon(Icons.refresh),
                  label: Text(context.tr('Coba lagi')),
                ),
              ],
            ),
          )
        else if (_entries.isEmpty && !_loading)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  context.tr('Folder kosong.'),
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              itemCount: _entries.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final entry = _entries[index];
                final isDir = entry.attr.isDirectory;
                return ListTile(
                  leading: Icon(
                    isDir ? Icons.folder : Icons.insert_drive_file_outlined,
                    color: isDir ? theme.colorScheme.primary : null,
                  ),
                  title: Text(
                    entry.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    <String>[
                      if (!isDir) formatFileSize(entry.attr.size ?? 0),
                      if ((entry.attr.modifyTime ?? 0) > 0)
                        _formatRemoteTime(entry.attr.modifyTime),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: isDir
                      ? () => _load(joinSftpPath(_path, entry.filename))
                      : () => _showFileActions(entry),
                  trailing: PopupMenuButton<String>(
                    tooltip: context.tr('Aksi file'),
                    onSelected: (value) {
                      if (value == 'open_remote') {
                        _openInEditor(entry);
                      } else if (value == 'download') {
                        _download(entry);
                      } else if (value == 'rename') {
                        _rename(entry);
                      } else if (value == 'delete') {
                        _delete(entry);
                      } else if (value == 'info') {
                        _showInfo(entry);
                      }
                    },
                    itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                      if (!isDir)
                        PopupMenuItem<String>(
                          value: 'open_remote',
                          child: Text(
                            isBinaryFile(entry.filename)
                                ? menuContext.tr('Buka di penampil')
                                : menuContext.tr('Buka di editor'),
                          ),
                        ),
                      if (!isDir)
                        PopupMenuItem<String>(
                          value: 'download',
                          child: Text(menuContext.tr('Unduh ke proyek')),
                        ),
                      PopupMenuItem<String>(
                        value: 'rename',
                        child: Text(menuContext.tr('Ganti nama')),
                      ),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text(menuContext.tr('Hapus')),
                      ),
                      PopupMenuItem<String>(
                        value: 'info',
                        child: Text(menuContext.tr('Info')),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Future<void> _showFileActions(SftpName entry) async {
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                Icons.insert_drive_file_outlined,
                color: theme.colorScheme.primary,
              ),
              title: Text(entry.filename),
              subtitle: Text(formatFileSize(entry.attr.size ?? 0)),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(
                isBinaryFile(entry.filename)
                    ? Icons.visibility_outlined
                    : Icons.edit_outlined,
              ),
              title: Text(
                isBinaryFile(entry.filename)
                    ? sheetContext.tr('Buka di penampil')
                    : sheetContext.tr('Buka di editor'),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _openInEditor(entry);
              },
            ),
            ListTile(
              leading: const Icon(Icons.download),
              title: Text(sheetContext.tr('Unduh ke proyek')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _download(entry);
              },
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: Text(sheetContext.tr('Ganti nama')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _rename(entry);
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(sheetContext.tr('Info')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _showInfo(entry);
              },
            ),
            ListTile(
              leading:
                  Icon(Icons.delete_outline, color: theme.colorScheme.error),
              title: Text(
                sheetContext.tr('Hapus'),
                style: TextStyle(color: theme.colorScheme.error),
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
}
