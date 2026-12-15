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

/// Layar Git lokal: staging, commit, branch, diff, riwayat, dan restore.
class GitScreen extends StatefulWidget {
  const GitScreen({super.key});

  @override
  State<GitScreen> createState() => _GitScreenState();
}

class _GitScreenState extends State<GitScreen> {
  String? _rootPath;
  GitStatus? _status;
  List<GitCommitInfo> _log = const <GitCommitInfo>[];
  List<GitBranchInfo> _branches = const <GitBranchInfo>[];
  ({String name, String email})? _user;
  bool _loading = true;
  bool _working = false;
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

  Future<void> _reload({bool silent = false}) async {
    final path = _rootPath;
    if (path == null) {
      return;
    }
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final repo = GitRepository(path);
      final initialized = await repo.isInitialized();
      GitStatus? status;
      List<GitCommitInfo> log = const <GitCommitInfo>[];
      List<GitBranchInfo> branches = const <GitBranchInfo>[];
      ({String name, String email})? user;
      if (initialized) {
        status = await Isolate.run(() => repo.status());
        log = await Isolate.run(() => repo.log(limit: 80));
        branches = await Isolate.run(() => repo.branches());
        user = await Isolate.run(() => repo.user());
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _initialized = initialized;
        _status = status;
        _log = log;
        _branches = branches;
        _user = user;
        _loading = false;
        _error = null;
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
      await Isolate.run(repo.init);
      await _reload();
    } catch (error) {
      _showError(context.tr('Gagal menginisialisasi Git: {error}', {
        'error': error,
      }));
    }
  }

  Future<T?> _run<T>(
    Future<T> Function(GitRepository repo) action, {
    bool progress = false,
    String? progressLabel,
  }) async {
    if (_working || !mounted) {
      return null;
    }
    final repo = _repo;
    setState(() => _working = true);
    try {
      final T result;
      if (progress) {
        result = await ImportProgress.run<T>(
          context,
          progressLabel ?? context.tr('Memproses Git…'),
          () async {
            await context.read<EditorSession>().saveAll();
            return Isolate.run(() => action(repo));
          },
        );
      } else {
        result = await Isolate.run(() => action(repo));
      }
      await _reload(silent: true);
      return result;
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
      return null;
    } finally {
      if (mounted) {
        setState(() => _working = false);
      }
    }
  }

  String _friendlyError(Object error) {
    if (error is GitWorkingTreeDirty) {
      return context.tr(
        'Working tree masih kotor. Commit atau buang perubahan dulu.',
      );
    }
    if (error is GitBranchNotMerged) {
      return context.tr(
        'Branch itu punya commit yang belum digabung ke branch aktif.',
      );
    }
    if (error is GitNothingToCommit) {
      return context.tr('Tidak ada perubahan untuk di-commit');
    }
    return '$error';
  }

  Future<void> _stage(GitStatusEntry entry) async {
    await _run((repo) => repo.stageFile(entry.path));
  }

  Future<void> _unstage(GitStatusEntry entry) async {
    await _run((repo) => repo.unstageFile(entry.path));
  }

  Future<void> _stageAll() async {
    await _run(
      (repo) => repo.stageAll(),
      progress: true,
      progressLabel: context.tr('Men-stage semua file…'),
    );
  }

  Future<void> _unstageAll() async {
    await _run((repo) => repo.unstageAll());
  }

  Future<void> _discard(GitStatusEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          dialogContext.tr(
            entry.isUntracked ? 'Hapus file?' : 'Buang perubahan?',
          ),
        ),
        content: Text(
          entry.isUntracked
              ? dialogContext.tr(
                  'File "{path}" belum dilacak Git dan akan dihapus permanen.',
                  {'path': entry.path},
                )
              : dialogContext.tr(
                  'Perubahan pada "{path}" yang belum di-stage akan dibuang.',
                  {'path': entry.path},
                ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              dialogContext.tr(entry.isUntracked ? 'Hapus' : 'Buang'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await _run((repo) => repo.discardWorkingFile(entry.path));
  }

  Future<void> _commit() async {
    final message = _message.text.trim();
    if (message.isEmpty) {
      _showError(context.tr('Pesan commit masih kosong'));
      return;
    }
    final staged = _status?.staged.length ?? 0;
    if (staged == 0) {
      _showError(context.tr('Stage dulu file yang ingin di-commit'));
      return;
    }
    final commit = await _run(
      (repo) => repo.commitStaged(message),
      progress: true,
      progressLabel: context.tr('Menyimpan commit…'),
    );
    if (commit == null || !mounted) {
      return;
    }
    _message.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Commit {hash} dibuat', {'hash': commit.shortHash}),
        ),
      ),
    );
  }

  Future<void> _amend() async {
    if (_log.isEmpty) {
      return;
    }
    final controller = TextEditingController(text: _log.first.message);
    final message = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Amend commit terakhir')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              dialogContext.tr(
                'Isi staging area akan digabung ke commit terakhir. '
                'Riwayat tidak bertambah.',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: dialogContext.tr('Pesan commit'),
                border: const OutlineInputBorder(),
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
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(dialogContext.tr('Amend')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (message == null || !mounted) {
      return;
    }
    final commit = await _run((repo) => repo.amendCommit(message));
    if (commit == null || !mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Commit {hash} diperbarui', {'hash': commit.shortHash}),
        ),
      ),
    );
    _reload(silent: true);
  }

  Future<void> _undoLastCommit() async {
    if (_log.isEmpty) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Batalkan commit terakhir?')),
        content: Text(
          dialogContext.tr(
            'Commit "{message}" akan dihapus dari riwayat. Semua '
            'perubahannya tetap ada di file dan kembali belum di-stage.',
            {'message': _log.first.message.split('\n').first},
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Batalkan commit')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await context.read<EditorSession>().saveAll();
    await _run((repo) => repo.undoLastCommit());
  }

  Future<void> _editIdentity() async {
    final nameController = TextEditingController(text: _user?.name ?? 'Ncode');
    final emailController = TextEditingController(
      text: _user?.email ?? 'ncode@localhost',
    );
    final values = await showDialog<({String name, String email})>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Identitas Git')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              dialogContext.tr(
                'Nama dan email ini dipakai sebagai author pada commit baru. '
                'Disimpan di .git/config proyek.',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: InputDecoration(
                labelText: dialogContext.tr('Nama'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: dialogContext.tr('Email'),
                border: const OutlineInputBorder(),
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
            onPressed: () => Navigator.of(dialogContext).pop(
              (name: nameController.text, email: emailController.text),
            ),
            child: Text(dialogContext.tr('Simpan')),
          ),
        ],
      ),
    );
    nameController.dispose();
    emailController.dispose();
    if (values == null || !mounted) {
      return;
    }
    final saved = await _run<bool>((repo) async {
      await repo.setUser(values.name, values.email);
      return true;
    });
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Identitas Git disimpan'))),
      );
    }
  }

  Future<void> _openBranchSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.5,
          maxChildSize: 0.9,
          builder: (context, controller) => ListView(
            controller: controller,
            children: <Widget>[
              ListTile(
                title: Text(context.tr('Branch')),
                subtitle: Text(context.tr('Branch lokal di proyek ini')),
                trailing: IconButton(
                  tooltip: context.tr('Branch baru'),
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _createBranch();
                  },
                ),
              ),
              const Divider(height: 1),
              if (_branches.isEmpty)
                ListTile(title: Text(context.tr('Belum ada branch'))),
              for (final branch in _branches)
                ListTile(
                  leading: Icon(
                    branch.isCurrent ? Icons.check_circle : Icons.call_split,
                    color: branch.isCurrent
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(branch.name),
                  subtitle: Text(
                    branch.hash == null
                        ? context.tr('Belum ada commit')
                        : branch.hash!.substring(0, 7),
                  ),
                  onTap: branch.isCurrent
                      ? null
                      : () {
                          Navigator.of(sheetContext).pop();
                          _switchBranch(branch.name);
                        },
                  trailing: branch.isCurrent
                      ? null
                      : IconButton(
                          tooltip: context.tr('Hapus branch'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            _deleteBranch(branch.name);
                          },
                        ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _createBranch() async {
    final controller = TextEditingController(text: 'fitur-baru');
    var checkout = true;
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(dialogContext.tr('Branch baru')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: dialogContext.tr('Nama branch'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: checkout,
                  title: Text(dialogContext.tr('Pindah ke branch baru')),
                  onChanged: (value) {
                    setDialogState(() => checkout = value ?? true);
                  },
                ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(dialogContext.tr('Batal')),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(controller.text),
                child: Text(dialogContext.tr('Buat branch')),
              ),
            ],
          ),
        );
      },
    );
    controller.dispose();
    if (name == null || !mounted) {
      return;
    }
    final error = GitRepository.branchNameError(name);
    if (error != null) {
      _showError(context.tr('Nama branch tidak valid: {error}', {
        'error': error,
      }));
      return;
    }
    final created = await _run<bool>((repo) async {
      await repo.createBranch(name.trim(), checkout: checkout);
      return true;
    });
    if (created == true && checkout && mounted) {
      await context.read<EditorSession>().closeAll();
      await _reload(silent: true);
    }
  }

  Future<void> _switchBranch(String name) async {
    final session = context.read<EditorSession>();
    final switched = await _run<bool>(
      (repo) async {
        await repo.switchBranch(name);
        return true;
      },
      progress: true,
      progressLabel: context.tr('Berpindah branch…'),
    );
    if (switched != true) {
      return;
    }
    await session.closeAll();
    await _reload(silent: true);
  }

  Future<void> _deleteBranch(String name) async {
    var confirmed = await _confirmDeleteBranch(name, force: false);
    if (!confirmed || !mounted) {
      return;
    }
    try {
      final repo = _repo;
      await Isolate.run(() => repo.deleteBranch(name));
      await _reload(silent: true);
    } on GitBranchNotMerged {
      if (!mounted) {
        return;
      }
      confirmed = await _confirmDeleteBranch(name, force: true);
      if (!confirmed || !mounted) {
        return;
      }
      final repo = _repo;
      try {
        await Isolate.run(() => repo.deleteBranch(name, force: true));
        await _reload(silent: true);
      } catch (error) {
        if (mounted) {
          _showError(_friendlyError(error));
        }
      }
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
    }
  }

  Future<bool> _confirmDeleteBranch(String name, {required bool force}) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Hapus branch?')),
        content: Text(
          force
              ? dialogContext.tr(
                  'Branch "{name}" punya commit yang belum digabung. '
                  'Menghapusnya bisa membuat commit itu sulit ditemukan.',
                  {'name': name},
                )
              : dialogContext.tr(
                  'Branch "{name}" akan dihapus. Commit di branch lain '
                  'tidak terpengaruh.',
                  {'name': name},
                ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              dialogContext.tr(force ? 'Hapus paksa' : 'Hapus'),
            ),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _restoreProject(GitCommitInfo commit) async {
    final clean = _status?.isClean ?? false;
    if (!clean) {
      _showError(
        context.tr('Commit atau buang perubahan dulu sebelum memulihkan'),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Pulihkan proyek?')),
        content: Text(
          dialogContext.tr(
            'Semua file akan disamakan dengan commit {hash} lalu disimpan '
            'sebagai commit baru. Riwayat lama tetap ada.',
            {'hash': commit.shortHash},
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Pulihkan')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final session = context.read<EditorSession>();
    final restored = await _run(
      (repo) => repo.restoreProjectFromCommit(commit.hash),
      progress: true,
      progressLabel: context.tr('Memulihkan proyek…'),
    );
    if (restored == null) {
      return;
    }
    await session.closeAll();
    await _reload(silent: true);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Proyek dipulihkan ke {hash}', {
            'hash': commit.shortHash,
          }),
        ),
      ),
    );
  }

  Future<void> _showStatusDiff(GitStatusEntry entry,
      {required bool staged}) async {
    final repo = _repo;
    try {
      Uint8List? before;
      Uint8List? after;
      if (staged) {
        final head = await repo.headCommit();
        before =
            head == null ? null : await repo.fileAtCommit(head, entry.path);
        after = await repo.fileAtIndex(entry.path);
      } else {
        before = await repo.fileAtIndex(entry.path);
        final file = File('${repo.rootPath}/${entry.path}');
        if (await file.exists() && await file.length() > _maxDiffBytes) {
          _showError(context.tr('File terlalu besar untuk diff teks'));
          return;
        }
        after = await file.exists() ? await file.readAsBytes() : null;
      }
      if ((before?.length ?? 0) > _maxDiffBytes ||
          (after?.length ?? 0) > _maxDiffBytes) {
        _showError(context.tr('File terlalu besar untuk diff teks'));
        return;
      }
      if (!mounted) {
        return;
      }
      final oldText = _decode(before);
      final newText = _decode(after);
      if (oldText == null || newText == null) {
        _showError(context.tr('File biner — pratinjau teks tidak tersedia'));
        return;
      }
      await _openDiff(
        entry.path.split('/').last,
        oldText,
        newText,
        subtitle: staged
            ? context.tr('Index dibanding commit terakhir')
            : context.tr('File di disk dibanding index'),
      );
    } catch (error) {
      if (mounted) {
        _showError(context.tr('Gagal membaca diff: {error}', {
          'error': error,
        }));
      }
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
    final isHead = _log.isNotEmpty && _log.first.hash == commit.hash;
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
              if (!isHead)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _restoreProject(commit);
                    },
                    icon: const Icon(Icons.settings_backup_restore),
                    label: Text(context.tr('Pulihkan proyek ke commit ini')),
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
                    if ((before?.length ?? 0) > _maxDiffBytes ||
                        (after?.length ?? 0) > _maxDiffBytes) {
                      _showError(
                        context.tr('File terlalu besar untuk diff teks'),
                      );
                      return;
                    }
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
                      subtitle: context.tr('Perubahan pada commit ini'),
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
    String newText, {
    String? subtitle,
  }) async {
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
                subtitle: Text(subtitle ?? sheetContext.tr('Diff Git')),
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

  static const int _maxDiffBytes = 1024 * 1024;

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
                InkWell(
                  onTap: _openBranchSheet,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        status.branch,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_drop_down, size: 16),
                    ],
                  ),
                ),
            ],
          ),
          actions: <Widget>[
            if (_working)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            if (_initialized)
              IconButton(
                tooltip: context.tr('Branch'),
                onPressed: _working ? null : _openBranchSheet,
                icon: const Icon(Icons.call_split),
              ),
            IconButton(
              tooltip: context.tr('Muat ulang'),
              onPressed: _loading || _working ? null : () => _reload(),
              icon: const Icon(Icons.refresh),
            ),
            if (_initialized)
              PopupMenuButton<String>(
                enabled: !_working,
                onSelected: (value) {
                  switch (value) {
                    case 'stage_all':
                      _stageAll();
                    case 'unstage_all':
                      _unstageAll();
                    case 'amend':
                      _amend();
                    case 'undo':
                      _undoLastCommit();
                    case 'identity':
                      _editIdentity();
                  }
                },
                itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(
                    value: 'stage_all',
                    enabled: status != null && !status.isClean,
                    child: Text(menuContext.tr('Stage semua file')),
                  ),
                  PopupMenuItem<String>(
                    value: 'unstage_all',
                    enabled: status != null && status.staged.isNotEmpty,
                    child: Text(menuContext.tr('Unstage semua file')),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'amend',
                    enabled: _log.isNotEmpty,
                    child: Text(menuContext.tr('Amend commit terakhir')),
                  ),
                  PopupMenuItem<String>(
                    value: 'undo',
                    enabled: _log.isNotEmpty,
                    child: Text(menuContext.tr('Batalkan commit terakhir')),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'identity',
                    child: Text(menuContext.tr('Identitas Git')),
                  ),
                ],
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
    return TabBarView(
      children: <Widget>[
        _buildChanges(context, _status!),
        _buildHistory(context),
      ],
    );
  }

  Widget _buildChanges(BuildContext context, GitStatus status) {
    final staged = status.staged;
    final unstaged = status.unstaged;
    final untracked = status.untracked;
    return RefreshIndicator(
      onRefresh: () => _reload(silent: true),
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
                            'count': status.entries.length,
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
            child: Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _working || staged.isEmpty ? null : _commit,
                    icon: const Icon(Icons.commit),
                    label: Text(
                      staged.isEmpty
                          ? context.tr('Commit file ter-stage')
                          : context.tr('Commit {count} file', {
                              'count': staged.length,
                            }),
                    ),
                  ),
                ),
                if (!status.isClean) ...<Widget>[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _working ? null : _stageAll,
                    child: Text(context.tr('Stage semua')),
                  ),
                ],
              ],
            ),
          ),
          if (staged.isNotEmpty) ...<Widget>[
            _SectionHeader(
              title: context.tr('Ter-stage'),
              count: staged.length,
              action: TextButton(
                onPressed: _working ? null : _unstageAll,
                child: Text(context.tr('Unstage semua')),
              ),
            ),
            for (final entry in staged)
              ListTile(
                leading: _changeIcon(entry.staged!),
                title: Text(entry.path),
                subtitle: Text(
                  context.tr('Ter-stage: {state}', {
                    'state': _changeLabel(context, entry.staged!),
                  }),
                ),
                trailing: IconButton(
                  tooltip: context.tr('Keluarkan dari stage'),
                  icon: const Icon(Icons.remove_done),
                  onPressed: _working ? null : () => _unstage(entry),
                ),
                onTap: () => _showStatusDiff(entry, staged: true),
              ),
          ],
          if (unstaged.isNotEmpty) ...<Widget>[
            _SectionHeader(
              title: context.tr('Belum di-stage'),
              count: unstaged.length,
            ),
            for (final entry in unstaged)
              ListTile(
                leading: _changeIcon(entry.unstaged!),
                title: Text(entry.path),
                subtitle: Text(_changeLabel(context, entry.unstaged!)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      tooltip: context.tr('Stage file'),
                      icon: const Icon(Icons.add_task),
                      onPressed: _working ? null : () => _stage(entry),
                    ),
                    IconButton(
                      tooltip: context.tr('Buang perubahan'),
                      icon: const Icon(Icons.undo),
                      onPressed: _working ? null : () => _discard(entry),
                    ),
                  ],
                ),
                onTap: () => _showStatusDiff(entry, staged: false),
              ),
          ],
          if (untracked.isNotEmpty) ...<Widget>[
            _SectionHeader(
              title: context.tr('Belum dilacak'),
              count: untracked.length,
            ),
            for (final entry in untracked)
              ListTile(
                leading: _changeIcon(GitChangeKind.added),
                title: Text(entry.path),
                subtitle: Text(context.tr('File baru')),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      tooltip: context.tr('Stage file'),
                      icon: const Icon(Icons.add_task),
                      onPressed: _working ? null : () => _stage(entry),
                    ),
                    IconButton(
                      tooltip: context.tr('Hapus file'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: _working ? null : () => _discard(entry),
                    ),
                  ],
                ),
                onTap: () => _showStatusDiff(entry, staged: false),
              ),
          ],
          if (status.isClean)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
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
        onRefresh: () => _reload(silent: true),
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
      onRefresh: () => _reload(silent: true),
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    this.action,
  });

  final String title;
  final int count;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 0),
      child: Row(
        children: <Widget>[
          Text(
            '$title ($count)',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const Spacer(),
          if (action != null) action!,
        ],
      ),
    );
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
                'Stage file, buat commit, pindah branch, dan pulihkan versi '
                'lama tanpa akun atau server.',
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
