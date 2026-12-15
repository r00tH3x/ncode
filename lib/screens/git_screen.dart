import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/git_repository.dart';
import '../core/i18n.dart';
import '../core/recent_files.dart';
import '../core/text_diff.dart';
import '../services/editor_session.dart';
import '../services/workspace_service.dart';
import '../widgets/import_progress_dialog.dart';

/// Layar Git lokal: status, commit semua perubahan, diff, dan riwayat.
class GitScreen extends StatefulWidget {
  const GitScreen({super.key});

  @override
  State<GitScreen> createState() => _GitScreenState();
}

class _GitScreenState extends State<GitScreen> {
  String? _rootPath;
  GitStatus? _status;
  List<GitCommitInfo> _log = const <GitCommitInfo>[];
  bool _loading = true;
  bool _initialized = false;
  String? _error;
  final TextEditingController _message = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final path = context.read<WorkspaceService>().rootPath;
    if (_rootPath == path) {
      return;
    }
    _rootPath = path;
    _reload();
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  GitRepository get _repo => GitRepository(_rootPath!);

  Future<void> _reload() async {
    final path = _rootPath;
    if (path == null) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = GitRepository(path);
      final initialized = await repo.isInitialized();
      GitStatus? status;
      List<GitCommitInfo> log = const <GitCommitInfo>[];
      if (initialized) {
        status = await Isolate.run(() => repo.status());
        log = await Isolate.run(() => repo.log(limit: 60));
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _initialized = initialized;
        _status = status;
        _log = log;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  Future<void> _init() async {
    final repo = _repo;
    try {
      await Isolate.run(() => repo.init());
      await _reload();
    } catch (error) {
      _showError(context.tr('Gagal menginisialisasi Git: {error}', {
        'error': error,
      }));
    }
  }

  Future<void> _commit() async {
    final message = _message.text.trim();
    if (message.isEmpty) {
      _showError(context.tr('Pesan commit masih kosong'));
      return;
    }
    final session = context.read<EditorSession>();
    final messenger = ScaffoldMessenger.of(context);
    final repo = _repo;
    try {
      final commit = await ImportProgress.run<GitCommitInfo>(
        context,
        context.tr('Menyimpan commit…'),
        () async {
          await session.saveAll();
          return Isolate.run(() => repo.commitAll(message));
        },
      );
      if (!mounted) {
        return;
      }
      _message.clear();
      await _reload();
      if (!mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Commit {hash} dibuat', {'hash': commit.shortHash}),
          ),
        ),
      );
    } on GitNothingToCommit {
      if (!mounted) {
        return;
      }
      _showError(context.tr('Tidak ada perubahan untuk di-commit'));
      await _reload();
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(context.tr('Gagal membuat commit: {error}', {
        'error': error,
      }));
    }
  }

  Future<void> _restore(GitChange change) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Kembalikan file?')),
        content: Text(
          dialogContext.tr(
            'Perubahan pada "{path}" akan dibuang dan diganti isi dari '
            'commit terakhir.',
            {'path': change.path},
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Kembalikan')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final repo = _repo;
    try {
      await Isolate.run(() => repo.restoreFile(change.path));
      await context.read<EditorSession>().reloadFromDisk(change.path);
      if (!mounted) {
        return;
      }
      await _reload();
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(context.tr('Gagal mengembalikan file: {error}', {
        'error': error,
      }));
    }
  }

  Future<void> _showWorkingDiff(GitChange change) async {
    final repo = _repo;
    try {
      final before = await repo.fileAtHead(change.path);
      final file = File('${repo.rootPath}/${change.path}');
      final after = await file.exists() ? await file.readAsBytes() : null;
      if (!mounted) {
        return;
      }
      final title = change.path.split('/').last;
      final oldText = _decode(before);
      final newText = _decode(after);
      if (oldText == null || newText == null) {
        _showError(context.tr('File biner — pratinjau teks tidak tersedia'));
        return;
      }
      await _openDiff(title, oldText, newText);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(context.tr('Gagal membaca diff: {error}', {'error': error}));
    }
  }

  Future<void> _openHistory(GitCommitInfo commit) async {
    final repo = _repo;
    List<GitChange> changes;
    try {
      changes = await repo.changesInCommit(commit.hash);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(context.tr('Gagal membaca commit: {error}', {
        'error': error,
      }));
      return;
    }
    if (!mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.92,
          builder: (context, controller) => ListView(
            controller: controller,
            children: <Widget>[
              ListTile(
                title: Text(commit.message.split('\n').first),
                subtitle: Text(
                  '${commit.shortHash} • ${commit.author} • '
                  '${formatRelativeTime(commit.time, languageCode: AppStrings.current.languageCode)}',
                ),
              ),
              const Divider(height: 1),
              if (changes.isEmpty)
                ListTile(
                  title: Text(context.tr('Commit ini tidak mengubah file')),
                ),
              for (final change in changes)
                ListTile(
                  leading: _changeIcon(change.kind),
                  title: Text(change.path),
                  subtitle: Text(_changeLabel(context, change.kind)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final parent = commit.parent;
                    final before = parent == null
                        ? null
                        : await repo.fileAtCommit(parent, change.path);
                    final after = await repo.fileAtCommit(
                      commit.hash,
                      change.path,
                    );
                    if (!sheetContext.mounted) {
                      return;
                    }
                    final oldText = _decode(before);
                    final newText = _decode(after);
                    if (oldText == null || newText == null) {
                      _showError(
                        context
                            .tr('File biner — pratinjau teks tidak tersedia'),
                      );
                      return;
                    }
                    await _openDiff(
                      change.path.split('/').last,
                      oldText,
                      newText,
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openDiff(
    String title,
    String oldText,
    String newText,
  ) async {
    final rows = foldDiff(computeLineDiff(oldText, newText));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.9,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ListTile(
                title: Text(title),
                subtitle: Text(
                  sheetContext.tr('Diff Git'),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: rows.isEmpty
                    ? Center(
                        child: Text(sheetContext.tr('Tidak ada perbedaan')),
                      )
                    : ListView.builder(
                        itemCount: rows.length,
                        itemBuilder: (context, index) {
                          final row = rows[index];
                          if (row.isGap) {
                            return Container(
                              color: scheme.surfaceContainerHighest,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              child: Text(
                                context.tr('… {count} baris sama', {
                                  'count': row.skipped,
                                }),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            );
                          }
                          final line = row.line!;
                          final color = switch (line.kind) {
                            DiffKind.added => Colors.green.withOpacity(0.18),
                            DiffKind.removed => Colors.red.withOpacity(0.18),
                            DiffKind.equal => Colors.transparent,
                          };
                          final marker = switch (line.kind) {
                            DiffKind.added => '+',
                            DiffKind.removed => '-',
                            DiffKind.equal => ' ',
                          };
                          return Container(
                            color: color,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            child: Text(
                              '$marker ${line.text}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12.5,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  String? _decode(Uint8List? bytes) {
    if (bytes == null) {
      return '';
    }
    if (bytes.contains(0)) {
      return null;
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text('Git'),
              if (_initialized && status != null)
                Text(
                  status.branch,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
          actions: <Widget>[
            IconButton(
              tooltip: context.tr('Muat ulang'),
              onPressed: _loading ? null : _reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: _initialized
              ? TabBar(
                  tabs: <Widget>[
                    Tab(text: context.tr('Perubahan')),
                    Tab(text: context.tr('Riwayat')),
                  ],
                )
              : null,
        ),
        body: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            context.tr('Gagal membuka Git: {error}', {'error': _error}),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (!_initialized) {
      return _GitIntro(onInit: _init);
    }
    final status = _status!;
    return TabBarView(
      children: <Widget>[
        _buildChanges(context, status),
        _buildHistory(context),
      ],
    );
  }

  Widget _buildChanges(BuildContext context, GitStatus status) {
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: <Widget>[
                Icon(
                  status.isClean ? Icons.check_circle : Icons.edit_note,
                  color: status.isClean
                      ? Colors.green
                      : Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status.isClean
                        ? context.tr('Tidak ada perubahan')
                        : context.tr('{count} file berubah', {
                            'count': status.changes.length,
                          }),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _message,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                labelText: context.tr('Pesan commit'),
                hintText: context.tr('Ringkas perubahan yang dibuat'),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: FilledButton.icon(
              onPressed: status.isClean ? null : _commit,
              icon: const Icon(Icons.commit),
              label: Text(context.tr('Commit semua perubahan')),
            ),
          ),
          if (status.changes.isNotEmpty) const Divider(),
          for (final change in status.changes)
            ListTile(
              leading: _changeIcon(change.kind),
              title: Text(change.path),
              subtitle: Text(_changeLabel(context, change.kind)),
              trailing: change.kind == GitChangeKind.added
                  ? const Icon(Icons.chevron_right)
                  : IconButton(
                      tooltip: context.tr('Kembalikan dari commit terakhir'),
                      icon: const Icon(Icons.restore),
                      onPressed: () => _restore(change),
                    ),
              onTap: () => _showWorkingDiff(change),
            ),
          if (status.isClean)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
              child: Text(
                context.tr(
                  'Working tree bersih. Semua perubahan sudah tersimpan '
                  'di commit terakhir.',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHistory(BuildContext context) {
    if (_log.isEmpty) {
      return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(28),
              child: Text(
                context.tr('Belum ada commit'),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 28),
        itemCount: _log.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final commit = _log[index];
          return ListTile(
            leading: CircleAvatar(
              radius: 16,
              child: Text(
                '${_log.length - index}',
                style: const TextStyle(fontSize: 11),
              ),
            ),
            title: Text(
              commit.message.split('\n').first,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${commit.shortHash} • ${commit.author} • '
              '${formatRelativeTime(commit.time, languageCode: AppStrings.current.languageCode)}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openHistory(commit),
          );
        },
      ),
    );
  }

  Widget _changeIcon(GitChangeKind kind) {
    switch (kind) {
      case GitChangeKind.added:
        return const Icon(Icons.add_circle_outline, color: Colors.green);
      case GitChangeKind.modified:
        return const Icon(Icons.edit_outlined, color: Colors.orange);
      case GitChangeKind.deleted:
        return const Icon(Icons.delete_outline, color: Colors.red);
    }
  }

  String _changeLabel(BuildContext context, GitChangeKind kind) {
    switch (kind) {
      case GitChangeKind.added:
        return context.tr('File baru');
      case GitChangeKind.modified:
        return context.tr('Diubah');
      case GitChangeKind.deleted:
        return context.tr('Dihapus');
    }
  }
}

class _GitIntro extends StatelessWidget {
  const _GitIntro({required this.onInit});

  final VoidCallback onInit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.account_tree_outlined, size: 64, color: scheme.primary),
            const SizedBox(height: 16),
            Text(
              context.tr('Belum ada repositori Git'),
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              context.tr(
                'Git lokal berjalan sepenuhnya offline di dalam proyek. '
                'Buat commit untuk menyimpan titik pulih, lihat diff, dan '
                'kembalikan file ke versi sebelumnya. Tidak perlu akun.',
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onInit,
              icon: const Icon(Icons.account_tree),
              label: Text(context.tr('Inisialisasi Git')),
            ),
            const SizedBox(height: 12),
            Text(
              context.tr(
                'Repositori dibuat dengan branch main dan commit pertama '
                'berisi seluruh file proyek.',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
