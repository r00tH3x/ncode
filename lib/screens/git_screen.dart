import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/git_graph.dart';
import '../core/git_lfs.dart';
import '../core/git_lfs_client.dart' show GitLfsLock;
import '../core/git_pull_request.dart';
import '../core/git_remote.dart';
import '../core/git_repository.dart';
import '../core/i18n.dart';
import '../core/recent_files.dart';
import '../core/ssh_profile.dart';
import '../core/text_diff.dart';
import '../core/workspace_registry.dart';
import '../services/editor_session.dart';
import '../services/git_credentials_service.dart';
import '../services/git_worker.dart';
import '../services/ssh_service.dart';
import '../services/workspace_service.dart';
import '../widgets/import_progress_dialog.dart';
import '../widgets/remote_form_dialog.dart';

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
  List<GitTagInfo> _tags = const <GitTagInfo>[];
  Map<String, String> _remoteBranches = const <String, String>{};
  List<String> _shallowCommits = const <String>[];
  GitMergeState? _mergeState;
  List<GitStashEntry> _stashes = const <GitStashEntry>[];
  GitGraphLayout? _graphLayout;
  List<String> _lfsPaths = const <String>[];
  ({String name, String email})? _user;
  bool _loading = true;
  bool _working = false;
  bool _initialized = false;
  String? _error;
  String? _remoteUrl;
  GitRemoteCredentials _credentials = const GitRemoteCredentials();
  final TextEditingController _message = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final path = Provider.of<WorkspaceService>(context).rootPath;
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
      List<GitTagInfo> tags = const <GitTagInfo>[];
      Map<String, String> remoteBranches = const <String, String>{};
      List<String> shallowCommits = const <String>[];
      GitMergeState? mergeState;
      List<GitStashEntry> stashes = const <GitStashEntry>[];
      List<GitCommitInfo> graphLog = const <GitCommitInfo>[];
      List<String> lfsPaths = const <String>[];
      ({String name, String email})? user;
      String? remoteUrl;
      var credentials = const GitRemoteCredentials();
      if (initialized) {
        try {
          status = await GitWorker.status(path).timeout(
            const Duration(seconds: 60),
          );
        } on TimeoutException {
          throw const GitObjectException(
            'Memuat status Git terlalu lama. Coba muat ulang.',
          );
        }
        log = await _optional(
          () => GitWorker.log(path, limit: 80),
          const <GitCommitInfo>[],
        );
        branches = await _optional(
          () => GitWorker.branches(path),
          const <GitBranchInfo>[],
        );
        tags = await _optional(
          () => GitWorker.tags(path),
          const <GitTagInfo>[],
        );
        mergeState = await _optional<GitMergeState?>(
          () => GitWorker.mergeState(path),
          null,
        );
        remoteBranches = await _optional(
          () => GitWorker.remoteBranches(path),
          const <String, String>{},
        );
        shallowCommits = await _optional(
          () => GitWorker.shallowCommits(path),
          const <String>[],
        );
        stashes = await _optional(
          () => GitWorker.stashList(path),
          const <GitStashEntry>[],
        );
        graphLog = await _optional(
          () => GitWorker.logGraph(path, limit: 80),
          const <GitCommitInfo>[],
        );
        lfsPaths = await _optional(
          () => GitWorker.lfsTrackedPaths(path),
          const <String>[],
        );
        user = await _optional<({String name, String email})?>(
          () => GitWorker.user(path),
          null,
        );
        remoteUrl = await repo.remoteUrl();
        if (remoteUrl != null) {
          credentials = await GitCredentialsService.loadForUrl(remoteUrl);
        }
      }
      if (!mounted) {
        return;
      }
      if (mergeState != null && _message.text.trim().isEmpty) {
        _message.text = mergeState.message;
      }
      setState(() {
        _initialized = initialized;
        _status = status;
        _log = log;
        _branches = branches;
        _tags = tags;
        _remoteBranches = remoteBranches;
        _shallowCommits = shallowCommits;
        _mergeState = mergeState;
        _stashes = stashes;
        _graphLayout =
            graphLog.isEmpty ? null : GitGraphLayout.fromCommits(graphLog);
        _lfsPaths = lfsPaths;
        _user = user;
        _remoteUrl = remoteUrl;
        _credentials = credentials;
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

  /// Memakai nilai cadangan kalau bagian opsional (mis. daftar branch
  /// remote) gagal dibaca. Bagian inti seperti status tetap wajib berhasil
  /// supaya error tidak tersembunyi.
  Future<T> _optional<T>(Future<T> Function() action, T fallback) async {
    try {
      return await action().timeout(const Duration(seconds: 30));
    } catch (error) {
      debugPrint('Git: bagian opsional gagal dibaca: $error');
      return fallback;
    }
  }

  Future<void> _init() async {
    if (_working) {
      return;
    }
    final repo = _repo;
    setState(() => _working = true);
    try {
      // init hanya menulis beberapa file kecil. Jalankan langsung supaya
      // tidak bergantung pada pengiriman closure/receiver ke isolate lain.
      await repo.init();
      if (!mounted) {
        return;
      }
      await _reload();
    } catch (error) {
      if (mounted) {
        _showError(context.tr('Gagal menginisialisasi Git: {error}', {
          'error': error,
        }));
      }
    } finally {
      if (mounted) {
        setState(() => _working = false);
      }
    }
  }

  Future<T?> _run<T>(
    Future<T> Function() task, {
    bool progress = false,
    String? progressLabel,
  }) async {
    if (_working || !mounted) {
      return null;
    }
    setState(() => _working = true);
    try {
      final T result;
      if (progress) {
        result = await ImportProgress.run<T>(
          context,
          progressLabel ?? context.tr('Memproses Git…'),
          () async {
            await context.read<EditorSession>().saveAll();
            return task();
          },
        );
      } else {
        result = await task();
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
    if (error is GitRemoteException) {
      return context.tr(error.message, error.args);
    }
    if (error is GitWorkingTreeDirty) {
      return context.tr(error.message, error.args);
    }
    if (error is GitBranchNotMerged) {
      return context.tr(error.message, error.args);
    }
    if (error is GitMergeConflictPending) {
      return context.tr(error.message, error.args);
    }
    if (error is GitObjectException) {
      return context.tr(error.message, error.args);
    }
    if (error is GitNothingToCommit) {
      return context.tr('Tidak ada perubahan untuk di-commit');
    }
    return '$error';
  }

  Future<void> _stage(GitStatusEntry entry) async {
    if (entry.unstaged == GitChangeKind.renamed && entry.oldPath != null) {
      await _stagePath(entry.oldPath!);
    }
    await _stagePath(entry.path);
  }

  Future<void> _stagePath(String entryPath) async {
    final path = _rootPath!;
    await _run(() => GitWorker.stageFile(path, entryPath));
  }

  Future<void> _unstage(GitStatusEntry entry) async {
    final path = _rootPath!;
    if (entry.staged == GitChangeKind.renamed && entry.oldPath != null) {
      await _run(() => GitWorker.unstageFile(path, entry.oldPath!));
    }
    await _run(() => GitWorker.unstageFile(path, entry.path));
  }

  Future<void> _stageAll() async {
    final path = _rootPath!;
    await _run(
      () => GitWorker.stageAll(path),
      progress: true,
      progressLabel: context.tr('Men-stage semua file…'),
    );
  }

  Future<void> _unstageAll() async {
    final path = _rootPath!;
    await _run(() => GitWorker.unstageAll(path));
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
    final path = _rootPath!;
    if (entry.unstaged == GitChangeKind.renamed && entry.oldPath != null) {
      await _run(
        () => GitWorker.discardWorkingFile(path, entry.oldPath!),
      );
    }
    await _run(() => GitWorker.discardWorkingFile(path, entry.path));
  }

  Future<void> _commit() async {
    final message = _message.text.trim();
    if (message.isEmpty) {
      _showError(context.tr('Pesan commit masih kosong'));
      return;
    }
    if (_mergeState?.conflicts.isNotEmpty == true) {
      _showError(
        context.tr(
          'Masih ada {count} file konflik. Selesaikan lalu stage file tersebut dulu.',
          {'count': _mergeState!.conflicts.length},
        ),
      );
      return;
    }
    final staged = _status?.staged.length ?? 0;
    if (staged == 0 && _mergeState == null) {
      _showError(context.tr('Stage dulu file yang ingin di-commit'));
      return;
    }
    final path = _rootPath!;
    final commit = await _run(
      () => GitWorker.commitStaged(path, message),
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
    final path = _rootPath!;
    final commit = await _run(() => GitWorker.amendCommit(path, message));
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
    final path = _rootPath!;
    await _run(() => GitWorker.undoLastCommit(path));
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
    final path = _rootPath!;
    final saved = await _run<bool>(() async {
      await GitWorker.setUser(path, values.name, values.email);
      return true;
    });
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Identitas Git disimpan'))),
      );
    }
  }

  bool get _canCreatePullRequest {
    final url = _remoteUrl;
    return url != null &&
        _credentials.hasToken &&
        _status?.hasCommit == true &&
        GitPullRequestTarget.tryParse(url) != null;
  }

  String _defaultBaseBranch(String head) {
    if (_remoteBranches.containsKey('main')) {
      return 'main';
    }
    if (_remoteBranches.containsKey('master')) {
      return 'master';
    }
    return head == 'main' ? 'master' : 'main';
  }

  Future<void> _stashChanges() async {
    final status = _status;
    if (status == null || !mounted) {
      return;
    }
    var message = '';
    var includeUntracked = false;
    final untrackedCount = status.untracked.length;
    final values = await showDialog<({String message, bool includeUntracked})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(dialogContext.tr('Simpan ke stash')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                dialogContext.tr(
                  'Perubahan yang disimpan akan dikembalikan ke kondisi '
                  'commit terakhir.',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                autofocus: true,
                onChanged: (value) => message = value,
                decoration: InputDecoration(
                  labelText: dialogContext.tr('Pesan stash (opsional)'),
                  border: const OutlineInputBorder(),
                ),
              ),
              if (untrackedCount > 0)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: includeUntracked,
                  onChanged: (value) => setDialogState(
                    () => includeUntracked = value ?? false,
                  ),
                  title: Text(
                    dialogContext.tr(
                      'Ikut sertakan {count} file belum dilacak',
                      {'count': untrackedCount},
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
              onPressed: () => Navigator.of(dialogContext).pop(
                (message: message, includeUntracked: includeUntracked),
              ),
              child: Text(dialogContext.tr('Simpan')),
            ),
          ],
        ),
      ),
    );
    if (values == null || !mounted) {
      return;
    }
    await context.read<EditorSession>().saveAll();
    if (!mounted) {
      return;
    }
    final path = _rootPath!;
    final saved = await _run<bool>(() async {
      await GitWorker.createStash(
        path,
        message: values.message,
        includeUntracked: values.includeUntracked,
      );
      return true;
    });
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Perubahan disimpan ke stash'))),
      );
    }
  }

  Future<void> _openStashSheet() async {
    if (_stashes.isEmpty || !mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.inventory_2_outlined),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      sheetContext.tr('Stash ({count})', {
                        'count': _stashes.length,
                      }),
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _clearStashes();
                    },
                    child: Text(sheetContext.tr('Hapus semua')),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final entry in _stashes)
                    ListTile(
                      title: Text(
                        entry.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        'stash@{${entry.index}} • ${entry.shortHash} • '
                        '${formatRelativeTime(entry.time, languageCode: AppStrings.current.languageCode)}',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          Navigator.of(sheetContext).pop();
                          switch (value) {
                            case 'apply':
                              _applyStashEntry(entry, pop: false);
                            case 'pop':
                              _applyStashEntry(entry, pop: true);
                            case 'drop':
                              _dropStash(entry);
                          }
                        },
                        itemBuilder: (_) => <PopupMenuEntry<String>>[
                          PopupMenuItem<String>(
                            value: 'apply',
                            child: Text(sheetContext.tr('Terapkan')),
                          ),
                          PopupMenuItem<String>(
                            value: 'pop',
                            child: Text(
                              sheetContext.tr('Terapkan & hapus (pop)'),
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'drop',
                            child: Text(sheetContext.tr('Hapus stash')),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _applyStashEntry(
    GitStashEntry entry, {
    required bool pop,
  }) async {
    final path = _rootPath!;
    final applied = await _run<bool>(() async {
      await context.read<EditorSession>().saveAll();
      if (pop) {
        await GitWorker.popStash(path, entry.index);
      } else {
        await GitWorker.applyStash(path, entry.index);
      }
      return true;
    });
    if (applied != true || !mounted) {
      return;
    }
    await context.read<EditorSession>().closeAll();
    if (!mounted) {
      return;
    }
    await _reload(silent: true);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          pop
              ? context.tr('Stash diterapkan dan dihapus')
              : context.tr('Stash diterapkan'),
        ),
      ),
    );
  }

  Future<void> _dropStash(GitStashEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Hapus stash?')),
        content: Text(
          dialogContext.tr(
            'Entri stash "{message}" akan dihapus dan tidak bisa diterapkan '
            'lagi lewat stash.',
            {'message': entry.message},
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Hapus stash')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final path = _rootPath!;
    final dropped = await _run<bool>(() async {
      await GitWorker.dropStash(path, entry.index);
      return true;
    });
    if (dropped == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Stash dihapus'))),
      );
    }
  }

  Future<void> _clearStashes() async {
    if (_stashes.isEmpty || !mounted) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Hapus semua stash?')),
        content: Text(
          dialogContext.tr(
            '{count} entri stash akan dihapus dan tidak bisa diterapkan lagi '
            'lewat stash.',
            {'count': _stashes.length},
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Hapus semua')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final path = _rootPath!;
    final cleared = await _run<bool>(() async {
      await GitWorker.clearStashes(path);
      return true;
    });
    if (cleared == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Semua stash dihapus'))),
      );
    }
  }

  Future<void> _createPullRequest() async {
    final url = _remoteUrl;
    if (url == null || !mounted) {
      return;
    }
    final target = GitPullRequestTarget.tryParse(url);
    if (target == null) {
      return;
    }
    if (!_credentials.hasToken) {
      _showError(
        context.tr('Token GitHub/GitLab belum diatur untuk remote ini.'),
      );
      return;
    }
    final isGitLab = target.provider == GitPullRequestProvider.gitlab;
    final head = _status?.branch ?? '';
    final lastMessage = _log.isNotEmpty ? _log.first.message : '';
    final firstLine = lastMessage.split('\n').first;
    final rest = lastMessage.contains('\n')
        ? lastMessage.substring(lastMessage.indexOf('\n') + 1).trim()
        : '';
    final titleController = TextEditingController(text: firstLine);
    final bodyController = TextEditingController(text: rest);
    final baseController = TextEditingController(
      text: _defaultBaseBranch(head),
    );
    var draft = false;
    final values = await showDialog<
        ({String title, String body, String base, String head, bool draft})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            dialogContext.tr(
              isGitLab
                  ? 'Buat Merge Request {provider}'
                  : 'Buat Pull Request {provider}',
              {'provider': target.providerName},
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  dialogContext.tr(
                    'Permintaan dikirim lewat API {provider} memakai token '
                    'tersimpan. Pastikan branch {head} sudah di-push.',
                    {'provider': target.providerName, 'head': head},
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleController,
                  decoration: InputDecoration(
                    labelText: dialogContext.tr('Judul'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: dialogContext.tr('Deskripsi'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: baseController,
                  decoration: InputDecoration(
                    labelText: dialogContext.tr('Branch tujuan (base)'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  dialogContext.tr('Branch sumber: {head}', {'head': head}),
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
                if (!isGitLab)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: draft,
                    onChanged: (value) => setDialogState(
                      () => draft = value ?? false,
                    ),
                    title: Text(dialogContext.tr('Draft')),
                  ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.tr('Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop((
                title: titleController.text,
                body: bodyController.text,
                base: baseController.text,
                head: head,
                draft: draft,
              )),
              child: Text(dialogContext.tr('Kirim')),
            ),
          ],
        ),
      ),
    );
    titleController.dispose();
    bodyController.dispose();
    baseController.dispose();
    if (values == null || !mounted) {
      return;
    }
    try {
      final result = await _runRemote(
        () => GitWorker.createPullRequest(
          url,
          _credentials,
          title: values.title,
          body: values.body,
          base: values.base,
          head: values.head,
          draft: values.draft,
        ),
        progressLabel: context.tr(
          'Mengirim Pull Request ke {provider}…',
          {'provider': target.providerName},
        ),
      );
      if (result == null || !mounted) {
        return;
      }
      await _showPullRequestResult(result);
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
    }
  }

  Future<void> _showPullRequestResult(GitPullRequestResult result) async {
    final isGitLab = result.provider == GitPullRequestProvider.gitlab;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          dialogContext.tr(
            isGitLab ? 'Merge Request dibuat' : 'Pull Request dibuat',
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              dialogContext.tr(
                'Permintaan #{number} dibuat di {provider}.',
                {
                  'number': result.number,
                  'provider': isGitLab ? 'GitLab' : 'GitHub',
                },
              ),
            ),
            const SizedBox(height: 10),
            SelectableText(result.url),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: result.url));
              Navigator.of(dialogContext).pop();
            },
            child: Text(dialogContext.tr('Salin tautan')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(dialogContext.tr('Tutup')),
          ),
        ],
      ),
    );
  }

  Future<void> _lockLfsFile() async {
    if (_lfsPaths.isEmpty || !mounted) {
      return;
    }
    final path = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.lock_outline),
                  const SizedBox(width: 8),
                  Text(
                    sheetContext.tr('Kunci file LFS'),
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final file in _lfsPaths)
                    ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: Text(file),
                      onTap: () => Navigator.of(sheetContext).pop(file),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (path == null || !mounted) {
      return;
    }
    try {
      final lock = await _runRemote(
        () => GitWorker.lfsLock(_rootPath!, _credentials, path),
        progressLabel: context.tr('Mengunci file LFS…'),
      );
      if (lock == null || !mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('File {path} dikunci di remote', {'path': lock.path}),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
    }
  }

  Future<void> _manageLfsLocks() async {
    final List<GitLfsLock>? locks;
    try {
      locks = await _runRemote(
        () => GitWorker.lfsLocks(_rootPath!, _credentials),
        progressLabel: context.tr('Memuat kunci LFS…'),
      );
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
      return;
    }
    if (locks == null || !mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.lock_outline, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        sheetContext.tr('Kunci LFS di remote ({count})', {
                          'count': locks!.length,
                        }),
                        style: Theme.of(sheetContext).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
              if (locks.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    sheetContext.tr('Tidak ada kunci LFS di remote'),
                  ),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: <Widget>[
                      for (final lock in locks)
                        ListTile(
                          leading: Icon(Icons.lock, color: scheme.primary),
                          title: Text(lock.path),
                          subtitle: Text(
                            <String>[
                              'ID ${lock.id}',
                              if (lock.owner.isNotEmpty)
                                sheetContext.tr('Pemilik: {owner}', {
                                  'owner': lock.owner,
                                }),
                            ].join(' • '),
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) {
                              Navigator.of(sheetContext).pop();
                              _unlockLfsLock(
                                lock,
                                force: value == 'force',
                              );
                            },
                            itemBuilder: (_) => <PopupMenuEntry<String>>[
                              PopupMenuItem<String>(
                                value: 'unlock',
                                child: Text(
                                  sheetContext.tr('Buka kunci'),
                                ),
                              ),
                              PopupMenuItem<String>(
                                value: 'force',
                                child: Text(
                                  sheetContext.tr('Buka paksa'),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _unlockLfsLock(
    GitLfsLock lock, {
    required bool force,
  }) async {
    if (force) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(dialogContext.tr('Buka paksa kunci LFS?')),
          content: Text(
            dialogContext.tr(
              'Kunci file "{path}" milik {owner} akan dibuka paksa. '
              'Perubahan orang lain bisa tertimpa bila mereka mengunggah file '
              'yang sama.',
              {
                'path': lock.path,
                'owner': lock.owner.isEmpty ? '-' : lock.owner,
              },
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.tr('Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(dialogContext.tr('Buka paksa')),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) {
        return;
      }
    }
    try {
      final done = await _runRemote(
        () async {
          await GitWorker.lfsUnlock(
            _rootPath!,
            _credentials,
            lock.id,
            force: force,
          );
          return true;
        },
        progressLabel: context.tr('Membuka kunci LFS…'),
      );
      if (done != true || !mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Kunci {path} dibuka', {'path': lock.path}),
          ),
        ),
      );
      if (mounted) {
        await _manageLfsLocks();
      }
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
    }
  }

  Future<void> _pruneLfsObjects() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Bersihkan objek LFS lokal?')),
        content: Text(
          dialogContext.tr(
            'Objek LFS yang tidak lagi dirujuk riwayat branch/tag atau file '
            'ter-stage akan dihapus dari penyimpanan lokal. Isi file di '
            'working tree tidak berubah.',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Bersihkan')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final result = await _run<GitLfsPruneResult>(
      () => GitWorker.pruneLfsObjects(_rootPath!),
      progress: true,
      progressLabel: context.tr('Membersihkan objek LFS lokal…'),
    );
    if (result == null || !mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Objek LFS dihapus: {count} ({bytes} byte)', {
            'count': result.removed,
            'bytes': result.bytesFreed,
          }),
        ),
      ),
    );
  }

  Future<T?> _runRemote<T>(
    Future<T> Function() task, {
    required String progressLabel,
  }) async {
    if (_working || !mounted) {
      return null;
    }
    setState(() => _working = true);
    try {
      final result = await ImportProgress.run<T>(
        context,
        progressLabel,
        () async {
          await context.read<EditorSession>().saveAll();
          return task();
        },
      );
      if (!mounted) {
        return result;
      }
      await _reload(silent: true);
      return result;
    } catch (error) {
      if (mounted) {
        await _reload(silent: true);
      }
      rethrow;
    } finally {
      if (mounted) {
        setState(() => _working = false);
      }
    }
  }

  ({SshProfile? sshProfile, Map<String, String> knownHosts}) _remoteSsh() {
    final ssh = context.read<SshService>();
    final id = _credentials.sshProfileId.trim();
    final knownHosts = Map<String, String>.of(ssh.knownHosts);
    if (id.isEmpty) {
      return (sshProfile: null, knownHosts: knownHosts);
    }
    final profile = ssh.profileById(id);
    if (profile == null) {
      throw const GitRemoteException(
        'Profil SSH untuk remote ini tidak ditemukan. Atur ulang remote dan '
        'pilih profil SSH.',
      );
    }
    return (sshProfile: profile, knownHosts: knownHosts);
  }

  Future<void> _pushTag(String name) async {
    ({SshProfile? sshProfile, Map<String, String> knownHosts})? ssh;
    try {
      ssh = _remoteSsh();
      final result = await _runRemote(
        () => GitWorker.pushTag(
          _rootPath!,
          _credentials,
          name,
          sshProfile: ssh!.sshProfile,
          knownHosts: ssh.knownHosts,
        ),
        progressLabel: context.tr('Mengirim tag ke remote…'),
      );
      if (result == null || !mounted) {
        return;
      }
      final message = result.alreadyUpToDate
          ? context.tr('Tag {name} sudah ada di remote', {'name': result.tag})
          : context.tr('Tag {name} berhasil di-push ({count} objek)', {
                'name': result.tag,
                'count': result.sentObjects,
              }) +
              _lfsUploadSuffix(result.uploadedLfsObjects);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
    }
  }

  Future<void> _mergeBranch(String branchName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Gabungkan branch?')),
        content: Text(
          dialogContext.tr(
            'Branch "{name}" akan digabung ke branch aktif. Konflik (bila ada) ditandai agar bisa diselesaikan manual.',
            {'name': branchName},
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Gabungkan')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final session = context.read<EditorSession>();
    final result = await _run(
      () => GitWorker.mergeBranch(_rootPath!, branchName),
      progress: true,
      progressLabel: context.tr('Menggabungkan branch {name}…', {
        'name': branchName,
      }),
    );
    if (result == null || !mounted) {
      return;
    }
    if (result.conflicted) {
      await session.closeAll();
      if (!mounted) {
        return;
      }
      await _reload(silent: true);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Merge menghasilkan konflik di {count} file. Selesaikan penanda konflik lalu commit.',
              {'count': result.conflicts.length},
            ),
          ),
        ),
      );
      return;
    }
    if (result.merged || result.fastForwarded) {
      await session.closeAll();
      if (!mounted) {
        return;
      }
      await _reload(silent: true);
      if (!mounted) {
        return;
      }
      final hash = (result.commitHash ?? '').length >= 7
          ? result.commitHash!.substring(0, 7)
          : result.commitHash ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Branch {name} digabung ke branch aktif ({hash})', {
              'name': branchName,
              'hash': hash,
            }),
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Branch {name} sudah tergabung', {'name': branchName}),
        ),
      ),
    );
  }

  Future<void> _abortMerge() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Batalkan merge?')),
        content: Text(
          dialogContext.tr(
            'Semua perubahan hasil merge dan konflik akan dibuang. File kembali ke commit terakhir.',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Tidak')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Batalkan merge')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await context.read<EditorSession>().closeAll();
    final path = _rootPath!;
    final aborted = await _run<bool>(() async {
      await GitWorker.abortMerge(path);
      return true;
    });
    if (aborted == true && mounted) {
      _message.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Merge dibatalkan'))),
      );
    }
  }

  Future<void> _editRemote() async {
    final result = await showRemoteFormDialog(
      context,
      cloneMode: false,
      initialUrl: _remoteUrl ?? '',
      initialUsername: _credentials.username,
      initialToken: _credentials.token,
      initialSshProfileId: _credentials.sshProfileId,
    );
    if (result == null || !mounted) {
      return;
    }
    final path = _rootPath!;
    setState(() => _working = true);
    try {
      await GitWorker.setRemoteUrl(path, result.url);
      await GitCredentialsService.saveForUrl(
        result.url,
        username: result.username,
        token: result.token,
        sshProfileId: result.sshProfileId,
      );
      if (!mounted) {
        return;
      }
      await _reload(silent: true);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Remote disimpan'))),
      );
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
    } finally {
      if (mounted) {
        setState(() => _working = false);
      }
    }
  }

  Future<void> _fetch() async {
    try {
      final ssh = _remoteSsh();
      final result = await _runRemote(
        () => GitWorker.fetch(
          _rootPath!,
          _credentials,
          sshProfile: ssh.sshProfile,
          knownHosts: ssh.knownHosts,
        ),
        progressLabel: context.tr('Mengambil data dari remote…'),
      );
      if (result == null || !mounted) {
        return;
      }
      final message = result.receivedObjects == 0 && result.newTags.isEmpty
          ? context.tr('Remote sudah sinkron dengan perangkat ini')
          : result.receivedObjects == 0
              ? context.tr('Fetch selesai: tag baru {names}', {
                  'names': result.newTags.join(', '),
                })
              : result.newTags.isEmpty
                  ? context
                      .tr('Fetch selesai: {count} objek baru dari remote', {
                      'count': result.receivedObjects,
                    })
                  : context.tr(
                      'Fetch selesai: {count} objek baru, tag baru {names}',
                      {
                        'count': result.receivedObjects,
                        'names': result.newTags.join(', '),
                      },
                    );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
    }
  }

  Future<void> _fetchFullHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Ambil riwayat penuh?')),
        content: Text(
          dialogContext.tr(
            'Ncode akan mengunduh commit dan file di balik batas clone '
            'dangkal. Riwayat proyek akan menjadi lengkap.',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Ambil')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      final ssh = _remoteSsh();
      final result = await _runRemote(
        () => GitWorker.fetch(
          _rootPath!,
          _credentials,
          sshProfile: ssh.sshProfile,
          knownHosts: ssh.knownHosts,
          unshallow: true,
        ),
        progressLabel: context.tr('Mengambil riwayat penuh…'),
      );
      if (result == null || !mounted) {
        return;
      }
      final message = result.isShallow
          ? context.tr('Riwayat diperdalam: {count} batas dangkal tersisa', {
              'count': result.shallow.length,
            })
          : context.tr('Riwayat penuh diambil: {count} objek baru', {
              'count': result.receivedObjects,
            });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
    }
  }

  Future<void> _pull() async {
    final session = context.read<EditorSession>();
    try {
      final ssh = _remoteSsh();
      final result = await _runRemote(
        () => GitWorker.pull(
          _rootPath!,
          _credentials,
          sshProfile: ssh.sshProfile,
          knownHosts: ssh.knownHosts,
        ),
        progressLabel: context.tr('Menarik perubahan dari remote…'),
      );
      if (result == null || !mounted) {
        return;
      }
      final lfsNotice = _pullLfsNotice(result);
      if (result.conflicted) {
        await session.closeAll();
        if (!mounted) {
          return;
        }
        await _reload(silent: true);
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                    'Pull menghasilkan konflik di {count} file. Selesaikan '
                    'penanda konflik lalu commit.',
                    {'count': result.conflicts.length},
                  ) +
                  lfsNotice,
            ),
          ),
        );
      } else if (result.merged) {
        await session.closeAll();
        if (!mounted) {
          return;
        }
        await _reload(silent: true);
        if (!mounted) {
          return;
        }
        final mergedHash =
            (result.commitHash ?? result.newHash).substring(0, 7);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('Pull selesai: merge commit {hash} dibuat', {
                    'hash': mergedHash,
                  }) +
                  lfsNotice,
            ),
          ),
        );
      } else if (result.fastForwarded) {
        await session.closeAll();
        if (!mounted) {
          return;
        }
        await _reload(silent: true);
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('Pull selesai: branch {branch} maju ke {hash}', {
                    'branch': result.branch,
                    'hash': result.newHash.substring(0, 7),
                  }) +
                  lfsNotice,
            ),
          ),
        );
      } else if (result.alreadyUpToDate) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('Branch sudah paling baru') + lfsNotice,
            ),
          ),
        );
      } else if (result.localAhead) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                    'Branch lokal lebih maju dari remote. Gunakan Push untuk '
                    'mengirim commit.',
                  ) +
                  lfsNotice,
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        _showError(_friendlyError(error));
      }
    }
  }

  Future<void> _push() async {
    ({SshProfile? sshProfile, Map<String, String> knownHosts})? ssh;
    try {
      ssh = _remoteSsh();
      final result = await _runRemote(
        () => GitWorker.push(
          _rootPath!,
          _credentials,
          sshProfile: ssh!.sshProfile,
          knownHosts: ssh.knownHosts,
        ),
        progressLabel: context.tr('Mengirim commit ke remote…'),
      );
      if (result == null || !mounted) {
        return;
      }
      _showPushResult(result, forced: false);
    } on GitNonFastForward catch (error) {
      if (!mounted) {
        return;
      }
      final confirmed = await _confirmForcePush(error);
      if (confirmed != true || !mounted) {
        return;
      }
      try {
        final result = await _runRemote(
          () => GitWorker.push(
            _rootPath!,
            _credentials,
            sshProfile: ssh!.sshProfile,
            knownHosts: ssh.knownHosts,
            force: true,
          ),
          progressLabel: context.tr('Push paksa ke remote…'),
        );
        if (result == null || !mounted) {
          return;
        }
        _showPushResult(result, forced: true);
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

  Future<bool?> _confirmForcePush(GitNonFastForward error) {
    final branch = _status?.branch ?? '';
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Push paksa?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(dialogContext.tr(error.message, error.args)),
            const SizedBox(height: 10),
            Text(
              dialogContext.tr(
                'Push paksa akan menimpa riwayat branch "{branch}" di remote '
                'dengan commit lokal. Perubahan remote yang belum ditarik '
                'bisa hilang.',
                {'branch': branch},
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Push paksa')),
          ),
        ],
      ),
    );
  }

  String _lfsUploadSuffix(int count) {
    if (count <= 0) {
      return '';
    }
    return context.tr(', {count} objek LFS diunggah', {'count': count});
  }

  String _pullLfsNotice(GitPullResult result) {
    final parts = <String>[];
    if (result.downloadedLfsObjects > 0) {
      parts.add(
        context.tr(', {count} objek LFS diunduh', {
          'count': result.downloadedLfsObjects,
        }),
      );
    }
    final warning = result.lfsError?.trim();
    if (warning != null && warning.isNotEmpty) {
      parts.add(context.tr(' · peringatan LFS: {error}', {'error': warning}));
    }
    return parts.join();
  }

  void _showPushResult(GitPushResult result, {required bool forced}) {
    if (!mounted) {
      return;
    }
    final lfs = _lfsUploadSuffix(result.uploadedLfsObjects);
    final String message;
    if (result.alreadyUpToDate) {
      message = context.tr('Remote sudah paling baru');
    } else if (result.createdBranch) {
      message = context.tr(
            'Branch {branch} dibuat di remote ({count} objek dikirim)',
            {
              'branch': result.branch,
              'count': result.sentObjects,
            },
          ) +
          lfs;
    } else if (forced) {
      message = context.tr('Push paksa selesai: {count} objek dikirim', {
            'count': result.sentObjects,
          }) +
          lfs;
    } else {
      message = context.tr('Push selesai: {count} objek dikirim', {
            'count': result.sentObjects,
          }) +
          lfs;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _cloneFromRemote() async {
    final result = await showRemoteFormDialog(context, cloneMode: true);
    if (result == null || !mounted) {
      return;
    }
    final service = context.read<WorkspaceService>();
    final session = context.read<EditorSession>();
    try {
      final ssh = context.read<SshService>();
      final sshProfile = result.sshProfileId.trim().isEmpty
          ? null
          : ssh.profileById(result.sshProfileId.trim());
      if (result.sshProfileId.trim().isNotEmpty && sshProfile == null) {
        throw const GitRemoteException(
          'Profil SSH untuk remote ini tidak ditemukan. Atur ulang remote dan '
          'pilih profil SSH.',
        );
      }
      final knownHosts = Map<String, String>.of(ssh.knownHosts);
      final workspace = await ImportProgress.run<WorkspaceInfo>(
        context,
        context.tr('Meng-clone repositori…'),
        () async {
          await session.saveAll();
          return service.createClonedWorkspace(
            name: result.projectName,
            url: result.url,
            credentials: GitRemoteCredentials(
              username: result.username,
              token: result.token,
              sshProfileId: result.sshProfileId,
            ),
            sshProfile: sshProfile,
            knownHosts: knownHosts,
            depth: result.cloneDepth,
          );
        },
      );
      if (!mounted) {
        return;
      }
      await GitCredentialsService.saveForUrl(
        result.url,
        username: result.username,
        token: result.token,
        sshProfileId: result.sshProfileId,
      );
      await _reload();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Proyek "{name}" di-clone dari remote',
              {'name': workspace.name},
            ),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(
        context.tr('Gagal clone dari remote: {error}', {
          'error': _friendlyError(error),
        }),
      );
    }
  }

  Future<void> _createTag({String? targetHash}) async {
    final nameController = TextEditingController();
    final messageController = TextEditingController();
    final result = await showDialog<(String, String)?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Buat tag')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                targetHash == null
                    ? dialogContext.tr(
                        'Tag dibuat di commit terakhir branch aktif.',
                      )
                    : dialogContext.tr(
                        'Tag dibuat di commit {hash}.',
                        {'hash': targetHash.substring(0, 7)},
                      ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameController,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: dialogContext.tr('Nama tag'),
                  hintText: dialogContext.tr('Contoh: v1.0.0'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: messageController,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: dialogContext.tr('Pesan tag (opsional)'),
                  helperText: dialogContext.tr(
                    'Isi pesan untuk membuat tag beranotasi.',
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () {
              final name = nameController.text.trim();
              if (name.isEmpty) {
                return;
              }
              Navigator.of(dialogContext).pop(
                (name, messageController.text.trim()),
              );
            },
            child: Text(dialogContext.tr('Buat')),
          ),
        ],
      ),
    );
    nameController.dispose();
    messageController.dispose();
    if (result == null || !mounted) {
      return;
    }
    final path = _rootPath!;
    final created = await _run(
      () => GitWorker.createTag(
        path,
        result.$1,
        targetHash: targetHash,
        message: result.$2.isEmpty ? null : result.$2,
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('Tag "{name}" dibuat', {
            'name': created.name,
          })),
        ),
      );
    }
  }

  Future<void> _deleteTag(String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Hapus tag?')),
        content: Text(
          dialogContext.tr('Tag "{name}" akan dihapus dari repositori lokal.', {
            'name': name,
          }),
        ),
        actions: <Widget>[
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
    final path = _rootPath!;
    await _run(() => GitWorker.deleteTag(path, name));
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
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            IconButton(
                              tooltip: context.tr('Gabungkan ke branch aktif'),
                              icon: const Icon(Icons.merge_type),
                              onPressed: () {
                                Navigator.of(sheetContext).pop();
                                _mergeBranch(branch.name);
                              },
                            ),
                            IconButton(
                              tooltip: context.tr('Hapus branch'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () {
                                Navigator.of(sheetContext).pop();
                                _deleteBranch(branch.name);
                              },
                            ),
                          ],
                        ),
                ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.sell_outlined),
                title: Text(context.tr('Tag')),
                subtitle: Text(
                  context.tr('Tag lokal di proyek ini'),
                ),
                trailing: IconButton(
                  tooltip: context.tr('Tag baru'),
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _createTag();
                  },
                ),
              ),
              if (_tags.isEmpty)
                ListTile(title: Text(context.tr('Belum ada tag')))
              else
                for (final tag in _tags)
                  ListTile(
                    leading: const Icon(Icons.sell),
                    title: Text(tag.name),
                    subtitle: Text(
                      '${tag.shortHash} • '
                      '${tag.isAnnotated ? context.tr('Beranotasi') : context.tr('Ringan')}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        IconButton(
                          tooltip: context.tr('Push tag ke remote'),
                          icon: const Icon(Icons.cloud_upload_outlined),
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            _pushTag(tag.name);
                          },
                        ),
                        IconButton(
                          tooltip: context.tr('Hapus tag'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            _deleteTag(tag.name);
                          },
                        ),
                      ],
                    ),
                  ),
              const Divider(height: 1),
              ..._buildRemoteBranchTiles(sheetContext),
              ListTile(
                leading: const Icon(Icons.cloud_outlined),
                title: Text(context.tr('Remote Git')),
                subtitle: Text(
                  _remoteUrl ?? context.tr('Belum diatur'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: context.tr('Pengaturan remote'),
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _editRemote();
                  },
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _editRemote();
                },
              ),
              if (_remoteUrl != null) ...<Widget>[
                ListTile(
                  leading: const Icon(Icons.cloud_download_outlined),
                  title: Text(context.tr('Fetch dari remote')),
                  subtitle: Text(
                    context.tr('Ambil commit dan branch tanpa mengubah file'),
                  ),
                  onTap: _working
                      ? null
                      : () {
                          Navigator.of(sheetContext).pop();
                          _fetch();
                        },
                ),
                if (_shallowCommits.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.history_toggle_off),
                    title: Text(context.tr('Ambil riwayat penuh')),
                    subtitle: Text(
                      context.tr(
                        'Lengkapi riwayat clone dangkal ({count} batas)',
                        {'count': _shallowCommits.length},
                      ),
                    ),
                    onTap: _working
                        ? null
                        : () {
                            Navigator.of(sheetContext).pop();
                            _fetchFullHistory();
                          },
                  ),
                ListTile(
                  leading: const Icon(Icons.call_received),
                  title: Text(context.tr('Pull dari remote')),
                  subtitle: Text(
                    context.tr(
                      'Tarik perubahan; konflik ditandai untuk diselesaikan',
                    ),
                  ),
                  onTap: _working
                      ? null
                      : () {
                          Navigator.of(sheetContext).pop();
                          _pull();
                        },
                ),
                ListTile(
                  leading: const Icon(Icons.cloud_upload_outlined),
                  title: Text(context.tr('Push ke remote')),
                  subtitle: Text(
                    context.tr('Kirim commit branch aktif ke remote'),
                  ),
                  onTap: _working
                      ? null
                      : () {
                          Navigator.of(sheetContext).pop();
                          _push();
                        },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildRemoteBranchTiles(BuildContext sheetContext) {
    final localNames = _branches.map((branch) => branch.name).toSet();
    final entries = _remoteBranches.entries
        .where((entry) => !localNames.contains(entry.key))
        .toList();
    if (entries.isEmpty) {
      return const <Widget>[];
    }
    return <Widget>[
      ListTile(
        dense: true,
        leading: const Icon(Icons.cloud_queue),
        title: Text(sheetContext.tr('Branch remote')),
        subtitle: Text(
          sheetContext.tr('Ketuk untuk mengambil dan berpindah ke branch'),
        ),
      ),
      for (final entry in entries)
        ListTile(
          leading: const Icon(Icons.cloud_download_outlined),
          title: Text(entry.key),
          subtitle: Text(entry.value.substring(0, 7)),
          onTap: _working
              ? null
              : () {
                  Navigator.of(sheetContext).pop();
                  _checkoutRemoteBranch(entry.key);
                },
        ),
      const Divider(height: 1),
    ];
  }

  Future<void> _checkoutRemoteBranch(String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Pindah ke branch remote?')),
        content: Text(
          dialogContext.tr(
            'Branch "{branch}" akan dibuat sebagai branch lokal lalu proyek '
            'dipindah ke sana. Tab editor yang terbuka akan ditutup.',
            {'branch': name},
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Ambil branch')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final session = context.read<EditorSession>();
    final path = _rootPath!;
    final switched = await _run<bool>(
      () async {
        await GitWorker.checkoutRemoteBranch(path, name);
        return true;
      },
      progress: true,
      progressLabel: context.tr('Berpindah ke branch remote…'),
    );
    if (switched != true) {
      return;
    }
    await session.closeAll();
    await _reload(silent: true);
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
        'error': context.tr(error),
      }));
      return;
    }
    final path = _rootPath!;
    final created = await _run<bool>(() async {
      await GitWorker.createBranch(path, name.trim(), checkout: checkout);
      return true;
    });
    if (created == true && checkout && mounted) {
      await context.read<EditorSession>().closeAll();
      await _reload(silent: true);
    }
  }

  Future<void> _switchBranch(String name) async {
    final session = context.read<EditorSession>();
    final path = _rootPath!;
    final switched = await _run<bool>(
      () async {
        await GitWorker.switchBranch(path, name);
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
      final path = _rootPath!;
      await GitWorker.deleteBranch(path, name);
      await _reload(silent: true);
    } on GitBranchNotMerged {
      if (!mounted) {
        return;
      }
      confirmed = await _confirmDeleteBranch(name, force: true);
      if (!confirmed || !mounted) {
        return;
      }
      final path = _rootPath!;
      try {
        await GitWorker.deleteBranch(path, name, force: true);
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
    final path = _rootPath!;
    final restored = await _run(
      () => GitWorker.restoreProjectFromCommit(path, commit.hash),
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
      final beforePath = entry.oldPath ?? entry.path;
      if (staged) {
        final head = await repo.headCommit();
        before =
            head == null ? null : await repo.fileAtCommit(head, beforePath);
        after = await repo.fileAtIndex(entry.path);
      } else {
        before = await repo.fileAtIndex(beforePath);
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _createTag(targetHash: commit.hash);
                  },
                  icon: const Icon(Icons.sell_outlined),
                  label: Text(context.tr('Buat tag di commit ini')),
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
                  subtitle: Text(
                    _statusLabel(
                      context,
                      change.kind,
                      oldPath: change.oldPath,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final parent = commit.parent;
                    final before = parent == null
                        ? null
                        : await repo.fileAtCommit(
                            parent,
                            change.oldPath ?? change.path,
                          );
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
    final lfsPointer =
        parseGitLfsPointer(oldText) ?? parseGitLfsPointer(newText);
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
              if (lfsPointer != null)
                Container(
                  color: scheme.tertiaryContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.link_off,
                        size: 17,
                        color: scheme.onTertiaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          sheetContext.tr(
                            'Diff ini memuat pointer Git LFS, bukan isi file '
                            'asli. Unduh isi LFS dari editor atau clone/pull '
                            'ulang untuk mengambil objeknya.',
                          ),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onTertiaryContainer,
                          ),
                        ),
                      ),
                    ],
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
                    case 'stash':
                      _stashChanges();
                    case 'stashes':
                      _openStashSheet();
                    case 'pull_request':
                      _createPullRequest();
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
                    enabled: _log.isNotEmpty && _mergeState == null,
                    child: Text(menuContext.tr('Amend commit terakhir')),
                  ),
                  PopupMenuItem<String>(
                    value: 'undo',
                    enabled: _log.isNotEmpty && _mergeState == null,
                    child: Text(menuContext.tr('Batalkan commit terakhir')),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'stash',
                    enabled: status != null &&
                        !status.isClean &&
                        _mergeState == null,
                    child: Text(menuContext.tr('Simpan ke stash…')),
                  ),
                  PopupMenuItem<String>(
                    value: 'stashes',
                    enabled: _stashes.isNotEmpty,
                    child: Text(
                      menuContext.tr('Daftar stash ({count})', {
                        'count': _stashes.length,
                      }),
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'pull_request',
                    enabled: _canCreatePullRequest,
                    child: Text(menuContext.tr('Buat Pull Request…')),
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
      return _GitIntro(onInit: _init, onClone: _cloneFromRemote);
    }
    return TabBarView(
      children: <Widget>[
        _buildChanges(context, _status!),
        _buildHistory(context),
      ],
    );
  }

  Widget _buildRemoteCard(BuildContext context) {
    final url = _remoteUrl;
    final scheme = Theme.of(context).colorScheme;
    final enabled = !_working && url != null;
    final sshProfileName = _credentials.sshProfileId.trim().isEmpty
        ? null
        : context
            .read<SshService>()
            .profileById(_credentials.sshProfileId.trim())
            ?.name;
    const buttonPadding = EdgeInsets.symmetric(horizontal: 8);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.cloud_outlined,
                  color: url != null ? scheme.primary : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        context.tr('Remote Git'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        url ?? context.tr('Belum diatur'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (url != null) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          _credentials.hasToken
                              ? context.tr('Token tersimpan di perangkat')
                              : sshProfileName != null
                                  ? context.tr('Profil SSH: {name}', {
                                      'name': sshProfileName,
                                    })
                                  : context.tr('Tanpa kredensial'),
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Pengaturan remote'),
                  onPressed: _working ? null : _editRemote,
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: buttonPadding,
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: enabled ? _fetch : null,
                      child: Text(context.tr('Fetch')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: buttonPadding,
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: enabled ? _pull : null,
                      child: Text(context.tr('Pull')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        padding: buttonPadding,
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: enabled ? _push : null,
                      child: Text(context.tr('Push')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShallowCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.compress_outlined, color: scheme.tertiary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr('Clone dangkal'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(
                'Riwayat lama dibatasi di {count} commit batas. Ambil riwayat '
                'penuh untuk melihat dan menggabungkan riwayat sebelumnya.',
                {'count': _shallowCommits.length},
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _working ? null : _fetchFullHistory,
              icon: const Icon(Icons.history),
              label: Text(context.tr('Ambil riwayat penuh')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLfsCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final paths = _lfsPaths;
    final canLock = !_working &&
        _credentials.hasToken &&
        _remoteUrl != null &&
        paths.isNotEmpty;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.lock_outline, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr('Git LFS'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Text(
                  context.tr('{count} file dilacak', {'count': paths.length}),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              paths.isEmpty
                  ? context.tr(
                      'Belum ada file LFS di commit terakhir. Tandai pola di '
                      '.gitattributes dan commit file untuk memakai LFS.',
                    )
                  : context.tr(
                      'Kunci file di remote agar tidak ditimpa orang lain, '
                      'lalu bersihkan objek lokal yang tidak lagi dirujuk.',
                    ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: canLock ? _lockLfsFile : null,
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: Text(context.tr('Kunci file LFS')),
                ),
                OutlinedButton.icon(
                  onPressed:
                      _working || !_credentials.hasToken || _remoteUrl == null
                          ? null
                          : _manageLfsLocks,
                  icon: const Icon(Icons.key_outlined, size: 18),
                  label: Text(context.tr('Kunci di remote')),
                ),
                OutlinedButton.icon(
                  onPressed: _working ? null : _pruneLfsObjects,
                  icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                  label: Text(context.tr('Bersihkan objek LFS')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMergeCard(BuildContext context, GitMergeState state) {
    final scheme = Theme.of(context).colorScheme;
    final conflicts = state.conflicts;
    final hasConflicts = conflicts.isNotEmpty;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.merge_type,
                  color: hasConflicts ? scheme.error : scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr('Merge belum selesai'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              conflicts.isEmpty
                  ? context.tr(
                      'Semua konflik sudah di-stage. Commit untuk menyelesaikan merge.',
                    )
                  : context.tr(
                      '{count} file konflik perlu diselesaikan. Edit file bertanda <<<<<<< / ======= / >>>>>>>, lalu stage file tersebut.',
                      {'count': conflicts.length},
                    ),
            ),
            if (hasConflicts) ...<Widget>[
              const SizedBox(height: 6),
              for (final path in conflicts)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '• $path',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _working ? null : () => _stagePath(path),
                      icon: const Icon(Icons.done, size: 16),
                      label: Text(context.tr('Tandai selesai')),
                    ),
                  ],
                ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                if (conflicts.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: _working ? null : _stageAll,
                    icon: const Icon(Icons.done_all),
                    label: Text(
                      context.tr('Stage semua & tandai selesai'),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: _working ? null : _abortMerge,
                  icon: const Icon(Icons.close),
                  label: Text(context.tr('Batalkan merge')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChanges(BuildContext context, GitStatus status) {
    final staged = status.staged;
    final unstaged = status.unstaged;
    final untracked = status.untracked;
    final mergeState = _mergeState;
    final conflictPaths = mergeState?.conflicts.toSet() ?? const <String>{};
    return RefreshIndicator(
      onRefresh: () => _reload(silent: true),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: <Widget>[
          _buildRemoteCard(context),
          if (_shallowCommits.isNotEmpty) _buildShallowCard(context),
          if (mergeState != null) _buildMergeCard(context, mergeState),
          _buildLfsCard(context),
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
                        ? mergeState != null
                            ? context.tr('Merge menunggu diselesaikan')
                            : context.tr('Tidak ada perubahan')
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
                    onPressed: _working ||
                            (_mergeState?.conflicts.isNotEmpty == true) ||
                            (staged.isEmpty && _mergeState == null)
                        ? null
                        : _commit,
                    icon: const Icon(Icons.commit),
                    label: Text(
                      _mergeState != null && staged.isEmpty
                          ? context.tr('Selesaikan merge')
                          : staged.isEmpty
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
                    'state': _statusLabel(
                      context,
                      entry.staged!,
                      oldPath: entry.oldPath,
                    ),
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
                leading: conflictPaths.contains(entry.path)
                    ? Icon(
                        Icons.warning_amber,
                        color: Theme.of(context).colorScheme.error,
                      )
                    : _changeIcon(entry.unstaged!),
                title: Text(entry.path),
                subtitle: Text(
                  conflictPaths.contains(entry.path)
                      ? context.tr('Konflik — selesaikan lalu stage')
                      : _statusLabel(
                          context,
                          entry.unstaged!,
                          oldPath: entry.oldPath,
                        ),
                ),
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
                leading: conflictPaths.contains(entry.path)
                    ? Icon(
                        Icons.warning_amber,
                        color: Theme.of(context).colorScheme.error,
                      )
                    : _changeIcon(GitChangeKind.added),
                title: Text(entry.path),
                subtitle: Text(
                  conflictPaths.contains(entry.path)
                      ? context.tr('Konflik — selesaikan lalu stage')
                      : context.tr('File baru'),
                ),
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
          if (status.isClean && mergeState == null)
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
    final layout = _graphLayout;
    final laneCount = layout?.laneCount ?? 1;
    final gutterWidth = 12.0 + laneCount * 10.0;
    final scheme = Theme.of(context).colorScheme;
    final palette = <Color>[
      scheme.primary,
      scheme.tertiary,
      Colors.orange.shade600,
      Colors.green.shade600,
      scheme.secondary,
      Colors.purple.shade400,
    ];
    return RefreshIndicator(
      onRefresh: () => _reload(silent: true),
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 28),
        itemCount: _log.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final commit = _log[index];
          final row = layout != null && index < layout.rows.length
              ? layout.rows[index]
              : null;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              if (row != null)
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: SizedBox(
                    width: gutterWidth,
                    height: 64,
                    child: CustomPaint(
                      painter: _HistoryGraphPainter(
                        row: row,
                        colors: palette,
                        lineColor: scheme.outlineVariant,
                      ),
                      size: Size(gutterWidth, 64),
                    ),
                  ),
                ),
              Expanded(
                child: ListTile(
                  contentPadding: EdgeInsets.only(
                    left: row != null ? 4 : 16,
                    right: 12,
                  ),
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
                    '${formatRelativeTime(commit.time, languageCode: AppStrings.current.languageCode)}'
                    '${_tagsForCommit(commit.hash).isEmpty ? '' : '\n${context.tr('Tag: {names}', {
                            'names': _tagsForCommit(commit.hash)
                                .map((tag) => tag.name)
                                .join(', ')
                          })}'}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openHistory(commit),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<GitTagInfo> _tagsForCommit(String hash) {
    return _tags.where((tag) => tag.targetHash == hash).toList();
  }

  Widget _changeIcon(GitChangeKind kind) {
    switch (kind) {
      case GitChangeKind.added:
        return const Icon(Icons.add_circle_outline, color: Colors.green);
      case GitChangeKind.modified:
        return const Icon(Icons.edit_outlined, color: Colors.orange);
      case GitChangeKind.deleted:
        return const Icon(Icons.delete_outline, color: Colors.red);
      case GitChangeKind.renamed:
        return const Icon(Icons.drive_file_rename_outline, color: Colors.blue);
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
      case GitChangeKind.renamed:
        return context.tr('Diganti nama');
    }
  }

  String _statusLabel(
    BuildContext context,
    GitChangeKind kind, {
    String? oldPath,
  }) {
    final label = _changeLabel(context, kind);
    if (oldPath == null) {
      return label;
    }
    return context.tr('{state} · dari {path}', {
      'state': label,
      'path': oldPath,
    });
  }
}

class _HistoryGraphPainter extends CustomPainter {
  const _HistoryGraphPainter({
    required this.row,
    required this.colors,
    required this.lineColor,
  });

  final GitGraphRow row;
  final List<Color> colors;
  final Color lineColor;

  static const double _laneWidth = 10;

  Offset _point(int lane, double y) {
    return Offset(
      8 + lane * _laneWidth,
      y,
    );
  }

  Color _colorFor(int lane) => colors[lane % colors.length];

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    const topY = 4.0;
    final bottomY = size.height - 4;
    final commitPaint = Paint()
      ..color = _colorFor(row.lane)
      ..style = PaintingStyle.fill;

    for (final lane in row.activeLanes) {
      if (lane == row.lane) {
        continue;
      }
      canvas.drawLine(
        _point(lane, topY),
        _point(lane, bottomY),
        Paint()
          ..color = _colorFor(lane)
          ..strokeWidth = 1.8
          ..style = PaintingStyle.stroke,
      );
    }
    if (row.lane >= 0) {
      canvas.drawLine(
        _point(row.lane, topY),
        _point(row.lane, midY),
        Paint()
          ..color = _colorFor(row.lane)
          ..strokeWidth = 1.8
          ..style = PaintingStyle.stroke,
      );
    }

    if (row.edges.isEmpty) {
      canvas.drawLine(
        _point(row.lane, midY),
        _point(row.lane, bottomY),
        Paint()
          ..color = lineColor
          ..strokeWidth = 1.4
          ..style = PaintingStyle.stroke,
      );
    } else {
      for (final edge in row.edges) {
        final paint = Paint()
          ..color = _colorFor(edge.toLane)
          ..strokeWidth = 1.8
          ..style = PaintingStyle.stroke;
        final start = _point(row.lane, midY);
        final end = _point(edge.toLane, bottomY);
        if (edge.fromLane == edge.toLane) {
          canvas.drawLine(start, end, paint);
        } else {
          final path = Path()
            ..moveTo(start.dx, start.dy)
            ..cubicTo(
              start.dx,
              start.dy + (end.dy - start.dy) * 0.45,
              end.dx,
              end.dy - (end.dy - start.dy) * 0.45,
              end.dx,
              end.dy,
            );
          canvas.drawPath(path, paint);
        }
      }
    }

    canvas.drawCircle(
      _point(row.lane, midY),
      3.4,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      _point(row.lane, midY),
      2.4,
      commitPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _HistoryGraphPainter oldDelegate) {
    return oldDelegate.row != row ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.colors != colors;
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
  const _GitIntro({required this.onInit, required this.onClone});

  final VoidCallback onInit;
  final VoidCallback onClone;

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
                'Git lokal berjalan offline di dalam proyek. Stage file, buat '
                'commit, pindah branch, dan pulihkan versi lama tanpa akun '
                'atau server. Untuk sinkronisasi, atur remote HTTPS atau SSH '
                'setelah inisialisasi.',
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onInit,
              icon: const Icon(Icons.account_tree),
              label: Text(context.tr('Inisialisasi Git')),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onClone,
              icon: const Icon(Icons.cloud_download_outlined),
              label: Text(context.tr('Clone dari remote')),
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
