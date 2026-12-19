import 'dart:isolate';

import '../core/git_lfs.dart';
import '../core/git_lfs_client.dart';
import '../core/git_pull_request.dart';
import '../core/git_remote.dart';
import '../core/git_repository.dart';
import '../core/ssh_profile.dart';

/// Operasi Git yang dijalankan di isolate terpisah.
///
/// Semua fungsi di sini statis dan hanya menangkap argumen primitif/sendable,
/// bukan `State`/`BuildContext`. Dengan begitu closure yang dikirim ke isolate
/// tidak ikut membawa `WidgetsFlutterBinding` atau objek Flutter lain yang
/// tidak bisa dikirim antar-isolate.
class GitWorker {
  const GitWorker._();

  static Future<GitStatus> status(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).status());
  }

  static Future<List<GitCommitInfo>> logGraph(
    String rootPath, {
    int limit = 80,
  }) {
    return Isolate.run(
      () => GitRepository(rootPath).logGraph(limit: limit),
    );
  }

  static Future<GitStashEntry> createStash(
    String rootPath, {
    String? message,
    bool includeUntracked = false,
  }) {
    return Isolate.run(
      () => GitRepository(rootPath).createStash(
        message: message,
        includeUntracked: includeUntracked,
      ),
    );
  }

  static Future<List<GitStashEntry>> stashList(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).stashList());
  }

  static Future<void> applyStash(String rootPath, int index) {
    return Isolate.run(() => GitRepository(rootPath).applyStash(index));
  }

  static Future<void> popStash(String rootPath, int index) {
    return Isolate.run(() => GitRepository(rootPath).popStash(index));
  }

  static Future<void> dropStash(String rootPath, int index) {
    return Isolate.run(() => GitRepository(rootPath).dropStash(index));
  }

  static Future<void> clearStashes(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).clearStashes());
  }

  static Future<List<String>> lfsTrackedPaths(String rootPath) {
    return Isolate.run(
      () => GitRepository(rootPath).lfsTrackedPaths(),
    );
  }

  static Future<GitLfsPruneResult> pruneLfsObjects(String rootPath) {
    return Isolate.run(
      () => GitRepository(rootPath).pruneLfsObjects(),
    );
  }

  static Future<List<GitLfsLock>> lfsLocks(
    String rootPath,
    GitRemoteCredentials credentials,
  ) {
    return Isolate.run(() async {
      final repository = GitRepository(rootPath);
      final rawUrl = await repository.remoteUrl();
      if (rawUrl == null || rawUrl.trim().isEmpty) {
        throw const GitRemoteException(
          'Remote Git belum diatur. Atur URL dan token dulu untuk mengelola '
          'kunci LFS.',
        );
      }
      final client = GitLfsClient(
        remoteUrl: normalizeGitRemoteUrl(rawUrl),
        credentials: credentials,
      );
      try {
        return await client.listLocks();
      } finally {
        client.close();
      }
    });
  }

  static Future<GitLfsLock> lfsLock(
    String rootPath,
    GitRemoteCredentials credentials,
    String path,
  ) {
    return Isolate.run(() async {
      final repository = GitRepository(rootPath);
      final rawUrl = await repository.remoteUrl();
      if (rawUrl == null || rawUrl.trim().isEmpty) {
        throw const GitRemoteException(
          'Remote Git belum diatur. Atur URL dan token dulu untuk mengunci '
          'file LFS.',
        );
      }
      final client = GitLfsClient(
        remoteUrl: normalizeGitRemoteUrl(rawUrl),
        credentials: credentials,
      );
      try {
        return await client.createLock(path);
      } finally {
        client.close();
      }
    });
  }

  static Future<void> lfsUnlock(
    String rootPath,
    GitRemoteCredentials credentials,
    String id, {
    bool force = false,
  }) {
    return Isolate.run(() async {
      final repository = GitRepository(rootPath);
      final rawUrl = await repository.remoteUrl();
      if (rawUrl == null || rawUrl.trim().isEmpty) {
        throw const GitRemoteException(
          'Remote Git belum diatur. Atur URL dan token dulu untuk membuka '
          'kunci LFS.',
        );
      }
      final client = GitLfsClient(
        remoteUrl: normalizeGitRemoteUrl(rawUrl),
        credentials: credentials,
      );
      try {
        await client.unlock(id, force: force);
      } finally {
        client.close();
      }
    });
  }

  static Future<GitPullRequestResult> createPullRequest(
    String remoteUrl,
    GitRemoteCredentials credentials, {
    required String title,
    required String body,
    required String base,
    required String head,
    bool draft = false,
  }) {
    return Isolate.run(() async {
      final client = GitPullRequestClient(
        remoteUrl: remoteUrl,
        credentials: credentials,
      );
      try {
        return await client.create(
          title: title,
          body: body,
          base: base,
          head: head,
          draft: draft,
        );
      } finally {
        client.close();
      }
    });
  }

  static Future<List<GitCommitInfo>> log(
    String rootPath, {
    int limit = 80,
  }) {
    return Isolate.run(
      () => GitRepository(rootPath).log(limit: limit),
    );
  }

  static Future<List<GitBranchInfo>> branches(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).branches());
  }

  static Future<Map<String, String>> remoteBranches(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).remoteBranches());
  }

  static Future<List<GitTagInfo>> tags(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).tags());
  }

  static Future<GitMergeState?> mergeState(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).mergeState());
  }

  static Future<List<String>> shallowCommits(String rootPath) {
    return Isolate.run(
      () async =>
          (await GitRepository(rootPath).shallowCommits()).toList()..sort(),
    );
  }

  static Future<String?> remoteUrl(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).remoteUrl());
  }

  /// Mengunduh objek LFS untuk satu file (atau semua file di HEAD bila
  /// [path] kosong), lalu mengganti pointer di working tree dengan isi asli.
  static Future<GitLfsTransferSummary> downloadLfs(
    String rootPath,
    GitRemoteCredentials credentials, {
    SshProfile? sshProfile,
    Map<String, String> knownHosts = const <String, String>{},
    String? path,
  }) {
    return Isolate.run(() async {
      final repository = GitRepository(rootPath);
      final rawUrl = await repository.remoteUrl();
      if (rawUrl == null || rawUrl.trim().isEmpty) {
        throw const GitRemoteException(
          'Remote Git belum diatur. Atur URL dan token dulu untuk mengunduh '
          'isi LFS.',
        );
      }
      final normalized = normalizeGitRemoteUrl(rawUrl);
      final head = await repository.headCommit();
      if (head == null) {
        throw const GitRemoteException(
          'Belum ada commit di proyek ini. Tidak ada objek LFS untuk diunduh.',
        );
      }
      final List<GitLfsObjectRef> refs;
      if (path != null) {
        refs = await repository.lfsObjectsForPaths(<String>[path]);
        if (refs.isEmpty) {
          throw const GitRemoteException(
            'File ini bukan file yang dilacak Git LFS di commit terakhir.',
          );
        }
      } else {
        refs = await repository.lfsObjectsInCommit(head);
      }
      final client = GitLfsClient(
        remoteUrl: normalized,
        credentials: credentials,
      );
      try {
        final summary = await client.download(refs, repository.lfsStore);
        await repository.restoreLfsObjects(
          paths: path == null ? null : <String>[path],
        );
        return summary;
      } finally {
        client.close();
      }
    });
  }

  static Future<GitMergeResult> merge(
    String rootPath,
    String otherHash, {
    String? message,
    String otherLabel = 'remote',
  }) {
    return Isolate.run(
      () => GitRepository(rootPath).merge(
        otherHash,
        message: message,
        otherLabel: otherLabel,
      ),
    );
  }

  static Future<GitMergeResult> mergeBranch(
    String rootPath,
    String branchName,
  ) {
    return Isolate.run(() async {
      final repository = GitRepository(rootPath);
      final hash = await repository.refHash('refs/heads/$branchName');
      if (hash == null) {
        throw GitObjectException(
          'Branch "{name}" tidak ditemukan',
          <String, Object?>{'name': branchName},
        );
      }
      final current = await repository.currentBranch();
      return repository.merge(
        hash,
        message: "Merge branch '$branchName' into $current",
        otherLabel: branchName,
      );
    });
  }

  static Future<void> abortMerge(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).abortMerge());
  }

  static Future<GitTagInfo> createTag(
    String rootPath,
    String name, {
    String? targetHash,
    String? message,
  }) {
    return Isolate.run(
      () => GitRepository(rootPath).createTag(
        name,
        targetHash: targetHash,
        message: message,
      ),
    );
  }

  static Future<void> deleteTag(String rootPath, String name) {
    return Isolate.run(() => GitRepository(rootPath).deleteTag(name));
  }

  static Future<({String name, String email})> user(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).user());
  }

  static Future<void> stageFile(String rootPath, String path) {
    return Isolate.run(() => GitRepository(rootPath).stageFile(path));
  }

  static Future<void> unstageFile(String rootPath, String path) {
    return Isolate.run(() => GitRepository(rootPath).unstageFile(path));
  }

  static Future<void> stageAll(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).stageAll());
  }

  static Future<void> unstageAll(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).unstageAll());
  }

  static Future<void> discardWorkingFile(String rootPath, String path) {
    return Isolate.run(
      () => GitRepository(rootPath).discardWorkingFile(path),
    );
  }

  static Future<GitCommitInfo> commitStaged(String rootPath, String message) {
    return Isolate.run(
      () => GitRepository(rootPath).commitStaged(message),
    );
  }

  static Future<GitCommitInfo> amendCommit(String rootPath, String message) {
    return Isolate.run(
      () => GitRepository(rootPath).amendCommit(message),
    );
  }

  static Future<void> undoLastCommit(String rootPath) {
    return Isolate.run(() => GitRepository(rootPath).undoLastCommit());
  }

  static Future<void> setUser(String rootPath, String name, String email) {
    return Isolate.run(() => GitRepository(rootPath).setUser(name, email));
  }

  static Future<void> setRemoteUrl(String rootPath, String url) {
    return Isolate.run(() => GitRepository(rootPath).setRemoteUrl(url));
  }

  static Future<void> deleteBranch(
    String rootPath,
    String name, {
    bool force = false,
  }) {
    return Isolate.run(
      () => GitRepository(rootPath).deleteBranch(name, force: force),
    );
  }

  static Future<void> checkoutRemoteBranch(String rootPath, String name) {
    return Isolate.run(
      () => GitRepository(rootPath).checkoutRemoteBranch(name),
    );
  }

  static Future<void> createBranch(
    String rootPath,
    String name, {
    bool checkout = false,
  }) {
    return Isolate.run(
      () => GitRepository(rootPath).createBranch(name, checkout: checkout),
    );
  }

  static Future<void> switchBranch(String rootPath, String name) {
    return Isolate.run(() => GitRepository(rootPath).switchBranch(name));
  }

  static Future<GitCommitInfo> restoreProjectFromCommit(
    String rootPath,
    String hash,
  ) {
    return Isolate.run(
      () => GitRepository(rootPath).restoreProjectFromCommit(hash),
    );
  }

  static Future<GitFetchResult> fetch(
    String rootPath,
    GitRemoteCredentials credentials, {
    SshProfile? sshProfile,
    Map<String, String> knownHosts = const <String, String>{},
    int? depth,
    bool unshallow = false,
  }) {
    return Isolate.run(
      () => GitRemote(
        GitRepository(rootPath),
        credentials: credentials,
        sshProfile: sshProfile,
        knownHosts: knownHosts,
      ).fetch(depth: depth, unshallow: unshallow),
    );
  }

  static Future<GitPullResult> pull(
    String rootPath,
    GitRemoteCredentials credentials, {
    SshProfile? sshProfile,
    Map<String, String> knownHosts = const <String, String>{},
  }) {
    return Isolate.run(
      () => GitRemote(
        GitRepository(rootPath),
        credentials: credentials,
        sshProfile: sshProfile,
        knownHosts: knownHosts,
      ).pull(),
    );
  }

  static Future<GitPushResult> push(
    String rootPath,
    GitRemoteCredentials credentials, {
    SshProfile? sshProfile,
    Map<String, String> knownHosts = const <String, String>{},
    bool force = false,
  }) {
    return Isolate.run(
      () => GitRemote(
        GitRepository(rootPath),
        credentials: credentials,
        sshProfile: sshProfile,
        knownHosts: knownHosts,
      ).push(force: force),
    );
  }

  static Future<GitTagPushResult> pushTag(
    String rootPath,
    GitRemoteCredentials credentials,
    String tagName, {
    SshProfile? sshProfile,
    Map<String, String> knownHosts = const <String, String>{},
    bool force = false,
  }) {
    return Isolate.run(
      () => GitRemote(
        GitRepository(rootPath),
        credentials: credentials,
        sshProfile: sshProfile,
        knownHosts: knownHosts,
      ).pushTag(tagName, force: force),
    );
  }
}
