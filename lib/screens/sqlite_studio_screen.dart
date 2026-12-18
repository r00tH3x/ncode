import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/sqlite_studio.dart';
import '../services/sqlite_studio_service.dart';
import '../services/workspace_service.dart';
import 'sqlite_database_screen.dart';

/// Daftar database SQLite di dalam proyek + impor dan pembuatan database baru.
class SqliteStudioScreen extends StatefulWidget {
  const SqliteStudioScreen({
    super.key,
    required this.projectRoot,
    required this.projectName,
  });

  final String projectRoot;
  final String projectName;

  @override
  State<SqliteStudioScreen> createState() => _SqliteStudioScreenState();
}

class _SqliteStudioScreenState extends State<SqliteStudioScreen> {
  List<SqliteDatabaseFile> _databases = const <SqliteDatabaseFile>[];
  bool _loading = true;
  bool _working = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _errorText(Object error) {
    if (error is SqliteStudioException) {
      return context.tr(error.message, error.args);
    }
    return context.tr('Gagal memuat database: {error}', <String, Object?>{
      'error': error,
    });
  }

  void _showSnack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final databases =
          await SqliteStudioService.scanDatabases(widget.projectRoot);
      if (!mounted) {
        return;
      }
      setState(() {
        _databases = databases;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _openDatabase(SqliteDatabaseFile database) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SqliteDatabaseScreen(
          databasePath: database.path,
        ),
      ),
    );
    if (mounted) {
      await _load();
      if (deleted == true) {
        await context.read<WorkspaceService>().refresh();
      }
    }
  }

  Future<String?> _askDatabaseName() async {
    final controller = TextEditingController(text: 'database.db');
    String? errorText;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(dialogContext.tr('Buat database baru')),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: dialogContext.tr('Nama file'),
                      hintText: 'app.db',
                      errorText: errorText,
                    ),
                    onSubmitted: (value) {
                      Navigator.of(dialogContext).pop(value);
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      dialogContext.tr(
                        'File disimpan di folder proyek. Gunakan akhiran '
                        '.db, .sqlite, atau .sqlite3.',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(dialogContext.tr('Batal')),
                ),
                FilledButton(
                  onPressed: () {
                    final name = controller.text.trim();
                    final invalid = name.isEmpty ||
                        name.contains('/') ||
                        name.contains(r'\');
                    if (invalid) {
                      setDialogState(() {
                        errorText = dialogContext.tr('Nama file tidak valid');
                      });
                      return;
                    }
                    Navigator.of(dialogContext).pop(name);
                  },
                  child: Text(dialogContext.tr('Buat')),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
    return result?.trim();
  }

  Future<void> _createDatabase() async {
    if (_working) {
      return;
    }
    final name = await _askDatabaseName();
    if (name == null || !mounted) {
      return;
    }
    final fileName = hasSqliteExtension(name) ? name : '$name.db';
    final path = '${widget.projectRoot}/$fileName';
    if (await File(path).exists()) {
      _showSnack(context.tr('File dengan nama itu sudah ada'));
      return;
    }
    setState(() => _working = true);
    try {
      await SqliteStudioService.createDatabase(path);
      if (!mounted) {
        return;
      }
      await context.read<WorkspaceService>().refresh();
      if (!mounted) {
        return;
      }
      _showSnack(context.tr('Database dibuat'));
      await _load();
      if (!mounted) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SqliteDatabaseScreen(databasePath: path),
        ),
      );
      if (mounted) {
        await _load();
      }
    } catch (error) {
      if (mounted) {
        _showSnack(_errorText(error));
      }
    } finally {
      if (mounted) {
        setState(() => _working = false);
      }
    }
  }

  Future<void> _importDatabase() async {
    if (_working) {
      return;
    }
    try {
      if (widget.projectRoot.trim().isEmpty) {
        _showSnack(
            context.tr('Folder proyek belum siap. Coba buka ulang proyek.'));
        return;
      }
      // Jangan memakai FileType.custom: Android tidak mengenali MIME untuk
      // `.db`/`.sqlite3` di banyak perangkat, sehingga file_picker melempar
      // "Unsupported filter" sebelum picker terbuka. Validasi header SQLite
      // tetap dilakukan setelah file dipilih.
      final picked = await FilePicker.platform.pickFiles(
        dialogTitle: context.tr('Pilih file database SQLite'),
        type: FileType.any,
      );
      if (picked == null || picked.files.isEmpty || !mounted) {
        return;
      }
      final file = picked.files.single;
      final sourcePath = file.path;
      if (sourcePath == null) {
        _showSnack(
          context.tr('File database tidak bisa dibaca dari pemilih file.'),
        );
        return;
      }
      setState(() => _working = true);
      final target = await SqliteStudioService.importDatabase(
        sourcePath: sourcePath,
        targetDir: widget.projectRoot,
      );
      if (!mounted) {
        return;
      }
      await context.read<WorkspaceService>().refresh();
      if (!mounted) {
        return;
      }
      _showSnack(
        context.tr('Database "{name}" diimpor', <String, Object?>{
          'name': baseNameOf(target),
        }),
      );
      await _load();
      if (!mounted) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SqliteDatabaseScreen(databasePath: target),
        ),
      );
      if (mounted) {
        await _load();
      }
    } catch (error) {
      if (mounted) {
        _showSnack(_errorText(error));
      }
    } finally {
      if (mounted) {
        setState(() => _working = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text('SQLite Studio'),
            Text(
              widget.projectName,
              style: Theme.of(context).textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: <Widget>[
          if (_working)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          IconButton(
            tooltip: context.tr('Impor database'),
            onPressed: _working ? null : _importDatabase,
            icon: const Icon(Icons.file_open_outlined),
          ),
          IconButton(
            tooltip: context.tr('Buat database baru'),
            onPressed: _working ? null : _createDatabase,
            icon: const Icon(Icons.add),
          ),
          IconButton(
            tooltip: context.tr('Muat ulang'),
            onPressed: _working ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _buildBody(context, scheme),
      floatingActionButton: _databases.isNotEmpty && !_loading
          ? FloatingActionButton.extended(
              onPressed: _working ? null : _createDatabase,
              icon: const Icon(Icons.add),
              label: Text(context.tr('Database baru')),
            )
          : null,
    );
  }

  Widget _buildBody(BuildContext context, ColorScheme scheme) {
    if (_loading && _databases.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.error_outline, size: 42, color: scheme.error),
              const SizedBox(height: 12),
              Text(_errorText(_error!), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: Text(context.tr('Coba lagi')),
              ),
            ],
          ),
        ),
      );
    }
    if (_databases.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.storage_outlined,
                size: 64,
                color: scheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                context.tr('Belum ada database SQLite'),
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                context.tr(
                  'Letakkan file .db / .sqlite di folder proyek, impor dari '
                  'penyimpanan HP, atau buat database baru. Semua data tetap '
                  'di perangkat ini.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: _working ? null : _createDatabase,
                icon: const Icon(Icons.add),
                label: Text(context.tr('Buat database')),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _working ? null : _importDatabase,
                icon: const Icon(Icons.file_open_outlined),
                label: Text(context.tr('Impor database')),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 88),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              context.tr(
                '{count} database ditemukan. Ketuk untuk membuka tabel dan '
                'menjalankan SQL.',
                <String, Object?>{'count': _databases.length},
              ),
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
          for (final database in _databases)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: scheme.surfaceContainerHighest,
                  child: Icon(
                    Icons.storage_outlined,
                    color: scheme.primary,
                  ),
                ),
                title: Text(
                  database.name,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${database.relativePath} · '
                  '${formatFileSize(database.sizeBytes)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openDatabase(database),
              ),
            ),
        ],
      ),
    );
  }
}
