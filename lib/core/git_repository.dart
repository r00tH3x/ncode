import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'git_pack.dart';
import 'git_remote_protocol.dart';

/// Nama folder/file yang tidak pernah dianggap bagian dari repositori Git.
const Set<String> kGitIgnoredNames = <String>{
  '.git',
  '.dart_tool',
  '.idea',
  '.vscode',
  '.gradle',
  'node_modules',
  'build',
};

/// Jenis perubahan sebuah file.
///
/// Untuk status yang belum di-stage, [added] berarti file belum dilacak.
enum GitChangeKind { added, modified, deleted }

/// Satu file yang berbeda pada sebuah perbandingan tree.
class GitChange {
  const GitChange({required this.path, required this.kind});

  /// Path relatif terhadap akar proyek, memakai `/` sebagai pemisah.
  final String path;
  final GitChangeKind kind;
}

/// Satu baris status: perubahan ter-stage dan/atau perubahan di working tree.
class GitStatusEntry {
  const GitStatusEntry({
    required this.path,
    this.staged,
    this.unstaged,
  });

  final String path;

  /// Perubahan index dibanding commit terakhir.
  final GitChangeKind? staged;

  /// Perubahan file di disk dibanding index. [GitChangeKind.added] berarti
  /// file belum dilacak.
  final GitChangeKind? unstaged;

  bool get isUntracked => staged == null && unstaged == GitChangeKind.added;
}

/// Ringkasan keadaan repositori saat ini.
class GitStatus {
  const GitStatus({
    required this.branch,
    required this.hasCommit,
    required this.entries,
  });

  final String branch;
  final bool hasCommit;
  final List<GitStatusEntry> entries;

  bool get isClean => entries.isEmpty;

  List<GitStatusEntry> get staged =>
      entries.where((entry) => entry.staged != null).toList();

  List<GitStatusEntry> get unstaged => entries
      .where((entry) => entry.unstaged != null && !entry.isUntracked)
      .toList();

  List<GitStatusEntry> get untracked =>
      entries.where((entry) => entry.isUntracked).toList();
}

/// Satu commit di riwayat.
class GitCommitInfo {
  const GitCommitInfo({
    required this.hash,
    required this.tree,
    required this.message,
    required this.author,
    required this.email,
    required this.time,
    this.parent,
  });

  final String hash;
  final String tree;
  final String message;
  final String author;
  final String email;
  final DateTime time;
  final String? parent;

  String get shortHash => hash.length > 7 ? hash.substring(0, 7) : hash;
}

/// Satu branch lokal.
class GitBranchInfo {
  const GitBranchInfo({
    required this.name,
    required this.isCurrent,
    this.hash,
  });

  final String name;
  final bool isCurrent;
  final String? hash;

  bool get hasCommits => hash != null;
}

/// Repositori Git lokal yang ditulis langsung dengan format objek Git.
///
/// Memakai objek lepas (`loose objects`), index versi 2, dan branch lokal.
/// Tidak butuh binary `git` di Android. Commit tetap bisa dibaca Git biasa;
/// repositori yang sudah di-*pack* belum didukung.
class GitRepository {
  GitRepository(this.rootPath);

  final String rootPath;

  String get gitPath => '$rootPath/.git';

  Future<bool> isInitialized() async {
    if (!await Directory(gitPath).exists()) {
      return false;
    }
    return File('$gitPath/HEAD').exists();
  }

  /// Membuat struktur `.git` minimal dengan branch `main`.
  ///
  /// [writeGitignore] bisa dimatikan saat clone supaya `.gitignore` dari
  /// remote tidak tertimpa file bawaan Ncode.
  Future<void> init({bool writeGitignore = true}) async {
    if (await isInitialized()) {
      return;
    }
    await Directory('$gitPath/objects').create(recursive: true);
    await Directory('$gitPath/refs/heads').create(recursive: true);
    await File('$gitPath/HEAD').writeAsString('ref: refs/heads/main\n');
    await File('$gitPath/config').writeAsString(
      '[core]\n'
      '\trepositoryformatversion = 0\n'
      '\tfilemode = true\n'
      '\tbare = false\n'
      '[user]\n'
      '\tname = Ncode\n'
      '\temail = ncode@localhost\n',
    );
    await File('$gitPath/description').writeAsString('Proyek Ncode\n');
    await Directory('$gitPath/refs/tags').create(recursive: true);
    if (writeGitignore) {
      final ignore = File('$rootPath/.gitignore');
      if (!await ignore.exists()) {
        await ignore.writeAsString(
          '.dart_tool/\n'
          '.idea/\n'
          '.vscode/\n'
          '.gradle/\n'
          'node_modules/\n'
          'build/\n',
        );
      }
    }
  }

  /// Apakah objek [hash] tersedia sebagai objek lepas di repositori ini.
  Future<bool> hasObject(String hash) async {
    if (!_validHash(hash)) {
      return false;
    }
    return File(
      '$gitPath/objects/${hash.substring(0, 2)}/${hash.substring(2)}',
    ).exists();
  }

  /// Membaca objek Git mentah (tipe + isi) beserta hash-nya.
  Future<GitRawObject> readRawObject(String hash) async {
    final object = await _readObject(hash);
    return GitRawObject(type: object.type, data: object.data, hash: hash);
  }

  /// Seperti [readRawObject], tetapi mengembalikan `null` kalau objek tidak ada.
  Future<GitRawObject?> readRawObjectIfExists(String hash) async {
    if (!_validHash(hash)) {
      return null;
    }
    final file = File(
      '$gitPath/objects/${hash.substring(0, 2)}/${hash.substring(2)}',
    );
    if (!await file.exists()) {
      return null;
    }
    return readRawObject(hash);
  }

  /// Menulis objek Git mentah sebagai objek lepas dan mengembalikan hash-nya.
  Future<String> writeRawObject(String type, List<int> body) {
    return _writeObject(type, body);
  }

  Future<String> currentBranch() async {
    final ref = await _headRef();
    if (ref == null) {
      return 'HEAD terlepas';
    }
    return ref.startsWith('refs/heads/') ? ref.substring(11) : ref;
  }

  /// SHA commit terakhir, atau `null` kalau branch belum punya commit.
  Future<String?> headCommit() async {
    final ref = await _headRef();
    if (ref == null) {
      final headFile = File('$gitPath/HEAD');
      if (!await headFile.exists()) {
        return null;
      }
      final value = (await headFile.readAsString()).trim();
      return _validHash(value) ? value : null;
    }
    return _readRef(ref);
  }

  /// Daftar file di commit terakhir beserta hash blob-nya.
  Future<Map<String, String>> headTree() async {
    final head = await headCommit();
    if (head == null) {
      return const <String, String>{};
    }
    return flattenTree((await readCommit(head)).tree);
  }

  /// Isi index (staging area): path relatif → hash blob.
  Future<Map<String, String>> indexTree() async {
    final file = File('$gitPath/index');
    if (!await file.exists()) {
      return <String, String>{};
    }
    final bytes = await file.readAsBytes();
    if (bytes.length < 32) {
      return <String, String>{};
    }
    final data = ByteData.sublistView(bytes);
    if (data.getUint32(0) != 0x44495243) {
      throw const GitObjectException('File index Git rusak');
    }
    final version = data.getUint32(4);
    if (version == 4) {
      throw const GitObjectException(
        'Index Git versi 4 belum didukung; jalankan git reset di repo lain',
      );
    }
    final count = data.getUint32(8);
    final result = <String, String>{};
    var offset = 12;
    final limit = bytes.length - 20;
    for (var entry = 0; entry < count; entry++) {
      if (offset + 62 > limit) {
        break;
      }
      final flags = data.getUint16(offset + 60);
      var nameLength = flags & 0x0FFF;
      final start = offset + 62;
      var end = start + nameLength;
      if (nameLength == 0x0FFF) {
        end = start;
        while (end < limit && bytes[end] != 0) {
          end++;
        }
      }
      if (end > limit) {
        break;
      }
      final path = utf8.decode(bytes.sublist(start, end), allowMalformed: true);
      final hash = _hex(bytes.sublist(offset + 40, offset + 60));
      result[path] = hash;
      final entryLength = (end - offset) + 1;
      offset += (entryLength + 7) & ~7;
    }
    return result;
  }

  Future<GitStatus> status() async {
    final branch = await currentBranch();
    final head = await headCommit();
    final committed =
        head == null ? const <String, String>{} : await headTree();
    final index = await indexTree();
    final working = await _scanWorkingTree(writeObjects: false);

    final paths = <String>{...committed.keys, ...index.keys, ...working.keys};
    final entries = <GitStatusEntry>[];
    for (final path in paths) {
      final headHash = committed[path];
      final indexHash = index[path];
      final workHash = working[path];

      GitChangeKind? staged;
      if (headHash == null && indexHash != null) {
        staged = GitChangeKind.added;
      } else if (headHash != null && indexHash == null) {
        staged = GitChangeKind.deleted;
      } else if (headHash != null &&
          indexHash != null &&
          headHash != indexHash) {
        staged = GitChangeKind.modified;
      }

      GitChangeKind? unstaged;
      if (indexHash == null && workHash != null) {
        unstaged = GitChangeKind.added;
      } else if (indexHash != null && workHash == null) {
        unstaged = GitChangeKind.deleted;
      } else if (indexHash != null &&
          workHash != null &&
          indexHash != workHash) {
        unstaged = GitChangeKind.modified;
      }

      if (staged != null || unstaged != null) {
        entries.add(
          GitStatusEntry(path: path, staged: staged, unstaged: unstaged),
        );
      }
    }
    entries.sort((a, b) => a.path.compareTo(b.path));
    return GitStatus(
      branch: branch,
      hasCommit: head != null,
      entries: entries,
    );
  }

  /// Menandai satu file (atau menghapus tandanya kalau file sudah hilang)
  /// ke staging area.
  Future<void> stageFile(String path) async {
    _validatePath(path);
    final index = await indexTree();
    final file = File('$rootPath/$path');
    if (await file.exists()) {
      index[path] = await _writeObject('blob', await file.readAsBytes());
    } else {
      index.remove(path);
    }
    await _writeIndex(index);
  }

  /// Menandai semua file di working tree, termasuk penghapusan.
  Future<void> stageAll() async {
    final working = await _scanWorkingTree(writeObjects: true);
    await _writeIndex(working);
  }

  /// Mengeluarkan satu file dari staging area (kembali ke versi HEAD).
  Future<void> unstageFile(String path) async {
    _validatePath(path);
    final index = await indexTree();
    final committed = await headTree();
    final headHash = committed[path];
    if (headHash == null) {
      index.remove(path);
    } else {
      index[path] = headHash;
    }
    await _writeIndex(index);
  }

  Future<void> unstageAll() async {
    await _writeIndex(await headTree());
  }

  /// Membuang perubahan yang belum di-stage pada satu file.
  ///
  /// File yang belum dilacak akan dihapus. Perubahan yang sudah di-stage tetap
  /// aman di index.
  Future<void> discardWorkingFile(String path) async {
    _validatePath(path);
    final index = await indexTree();
    final file = File('$rootPath/$path');
    final hash = index[path];
    if (hash == null) {
      if (await file.exists()) {
        await file.delete();
        await _removeEmptyParents(file.parent);
      }
      return;
    }
    final bytes = (await _readObject(hash)).data;
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  /// Menyimpan semua perubahan sebagai satu commit baru.
  ///
  /// Semua file ikut di-stage terlebih dahulu; dipakai oleh alur lama dan tes.
  Future<GitCommitInfo> commitAll(String message) async {
    await stageAll();
    return commitStaged(message);
  }

  /// Membuat commit dari isi staging area saja.
  Future<GitCommitInfo> commitStaged(String message) async {
    final cleanMessage = message.trim();
    if (cleanMessage.isEmpty) {
      throw ArgumentError('Pesan commit tidak boleh kosong');
    }
    final head = await headCommit();
    final index = await indexTree();
    final rootTree = await _writeTree(index);
    if (head != null && rootTree == (await readCommit(head)).tree) {
      throw const GitNothingToCommit();
    }
    if (head == null && index.isEmpty) {
      throw const GitNothingToCommit();
    }

    final user = await _readUser();
    final now = DateTime.now();
    final offset = _formatOffset(now.timeZoneOffset);
    final seconds = now.millisecondsSinceEpoch ~/ 1000;
    final buffer = StringBuffer()..write('tree $rootTree\n');
    if (head != null) {
      buffer.write('parent $head\n');
    }
    buffer
      ..write('author ${user.name} <${user.email}> $seconds $offset\n')
      ..write('committer ${user.name} <${user.email}> $seconds $offset\n')
      ..write('\n')
      ..write(cleanMessage)
      ..write('\n');
    final hash = await _writeObject('commit', utf8.encode(buffer.toString()));
    await _writeHead(hash);
    await _writeIndex(index);
    return GitCommitInfo(
      hash: hash,
      tree: rootTree,
      message: cleanMessage,
      author: user.name,
      email: user.email,
      time: now,
      parent: head,
    );
  }

  /// Mengganti commit terakhir dengan isi staging area saat ini.
  ///
  /// [message] kosong berarti memakai pesan lama. Author dan waktunya
  /// dipertahankan; committer diperbarui seperti `git commit --amend`.
  Future<GitCommitInfo> amendCommit(String message) async {
    final head = await headCommit();
    if (head == null) {
      throw const GitObjectException('Belum ada commit untuk di-amend');
    }
    final previous = await readCommit(head);
    final index = await indexTree();
    final rootTree = await _writeTree(index);
    final cleanMessage =
        message.trim().isEmpty ? previous.message : message.trim();
    if (rootTree == previous.tree && cleanMessage == previous.message) {
      throw const GitNothingToCommit();
    }

    final user = await _readUser();
    final now = DateTime.now();
    final offset = _formatOffset(now.timeZoneOffset);
    final seconds = now.millisecondsSinceEpoch ~/ 1000;
    final authorSeconds = previous.time.millisecondsSinceEpoch ~/ 1000;
    final buffer = StringBuffer()..write('tree $rootTree\n');
    if (previous.parent != null) {
      buffer.write('parent ${previous.parent}\n');
    }
    buffer
      ..write(
        'author ${previous.author} <${previous.email}> '
        '$authorSeconds ${_formatOffset(previous.time.timeZoneOffset)}\n',
      )
      ..write('committer ${user.name} <${user.email}> $seconds $offset\n')
      ..write('\n')
      ..write(cleanMessage)
      ..write('\n');
    final hash = await _writeObject('commit', utf8.encode(buffer.toString()));
    await _writeHead(hash);
    await _writeIndex(index);
    return GitCommitInfo(
      hash: hash,
      tree: rootTree,
      message: cleanMessage,
      author: previous.author,
      email: previous.email,
      time: previous.time,
      parent: previous.parent,
    );
  }

  /// Membatalkan commit terakhir tetapi mempertahankan perubahannya di disk
  /// dan mengosongkan staging area (setara `git reset --mixed HEAD~1`).
  Future<void> undoLastCommit() async {
    final head = await headCommit();
    if (head == null) {
      throw const GitObjectException('Belum ada commit untuk dibatalkan');
    }
    final commit = await readCommit(head);
    final parent = commit.parent;
    await _updateCurrentRef(parent);
    final tree = parent == null
        ? const <String, String>{}
        : await flattenTree((await readCommit(parent)).tree);
    await _writeIndex(tree);
  }

  /// Riwayat commit terbaru, mengikuti rantai `parent`.
  Future<List<GitCommitInfo>> log({int limit = 50}) async {
    final commits = <GitCommitInfo>[];
    var current = await headCommit();
    while (current != null && commits.length < limit) {
      final commit = await readCommit(current);
      commits.add(commit);
      current = commit.parent;
    }
    return commits;
  }

  /// Commit yang mengubah [path], terbaru lebih dulu.
  Future<List<GitCommitInfo>> fileHistory(
    String path, {
    int limit = 50,
  }) async {
    final commits = <GitCommitInfo>[];
    var current = await headCommit();
    while (current != null && commits.length < limit) {
      final commit = await readCommit(current);
      final tree = await flattenTree(commit.tree);
      final parentTree = commit.parent == null
          ? const <String, String>{}
          : await flattenTree((await readCommit(commit.parent!)).tree);
      if (tree[path] != parentTree[path]) {
        commits.add(commit);
      }
      current = commit.parent;
    }
    return commits;
  }

  Future<GitCommitInfo> readCommit(String hash) async {
    final object = await _readObject(hash);
    if (object.type != 'commit') {
      throw GitObjectException('Objek $hash bukan commit');
    }
    final text = utf8.decode(object.data, allowMalformed: true);
    final separator = text.indexOf('\n\n');
    final header = separator < 0 ? text : text.substring(0, separator);
    var message = separator < 0 ? '' : text.substring(separator + 2);
    if (message.endsWith('\n')) {
      message = message.substring(0, message.length - 1);
    }
    String? tree;
    String? parent;
    var author = '';
    String email = '';
    var time = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    for (final line in const LineSplitter().convert(header)) {
      if (line.startsWith('tree ')) {
        tree = line.substring(5).trim();
      } else if (line.startsWith('parent ')) {
        parent ??= line.substring(7).trim();
      } else if (line.startsWith('author ')) {
        final parsed = _parseIdentity(line.substring(7));
        author = parsed.$1;
        email = parsed.$2;
        time = parsed.$3;
      }
    }
    if (tree == null) {
      throw GitObjectException('Commit $hash tidak punya tree');
    }
    return GitCommitInfo(
      hash: hash,
      tree: tree,
      message: message,
      author: author,
      email: email,
      time: time,
      parent: parent,
    );
  }

  /// Semua file (rekursif) pada sebuah tree, path relatif → hash blob.
  Future<Map<String, String>> flattenTree(String tree) async {
    final files = <String, String>{};
    await _flatten(tree, '', files);
    return files;
  }

  /// Isi file pada commit terakhir, atau `null` kalau file belum dilacak.
  Future<Uint8List?> fileAtHead(String path) async {
    final head = await headCommit();
    if (head == null) {
      return null;
    }
    return fileAtCommit(head, path);
  }

  /// Isi file di staging area, atau `null` kalau tidak ada di index.
  Future<Uint8List?> fileAtIndex(String path) async {
    final index = await indexTree();
    final blob = index[path];
    if (blob == null) {
      return null;
    }
    return (await _readObject(blob)).data;
  }

  /// Isi file pada commit tertentu.
  Future<Uint8List?> fileAtCommit(String commitHash, String path) async {
    final commit = await readCommit(commitHash);
    final tree = await flattenTree(commit.tree);
    final blob = tree[path];
    if (blob == null) {
      return null;
    }
    return (await _readObject(blob)).data;
  }

  /// Perubahan yang dibawa sebuah commit dibanding induknya.
  Future<List<GitChange>> changesInCommit(String commitHash) async {
    final commit = await readCommit(commitHash);
    final current = await flattenTree(commit.tree);
    final parentTree = commit.parent == null
        ? const <String, String>{}
        : await flattenTree((await readCommit(commit.parent!)).tree);
    return _compareTrees(parentTree, current);
  }

  /// Daftar branch lokal, branch aktif lebih dulu.
  Future<List<GitBranchInfo>> branches() async {
    final current = await currentBranch();
    final hashes = <String, String?>{};

    final directory = Directory('$gitPath/refs/heads');
    if (await directory.exists()) {
      await for (final entity in directory.list(recursive: true)) {
        if (entity is! File) {
          continue;
        }
        final name = entity.path
            .substring(directory.path.length + 1)
            .replaceAll('\\', '/');
        final value = (await entity.readAsString()).trim();
        hashes[name] = _validHash(value) ? value : null;
      }
    }
    final packed = File('$gitPath/packed-refs');
    if (await packed.exists()) {
      for (final line in await packed.readAsLines()) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('#')) {
          continue;
        }
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length >= 2 &&
            parts[1].startsWith('refs/heads/') &&
            _validHash(parts[0])) {
          hashes.putIfAbsent(parts[1].substring(11), () => parts[0]);
        }
      }
    }
    if (current != 'HEAD terlepas') {
      hashes.putIfAbsent(current, () => null);
    }
    final names = hashes.keys.toList()
      ..sort((a, b) {
        if (a == current) {
          return -1;
        }
        if (b == current) {
          return 1;
        }
        return a.compareTo(b);
      });
    return <GitBranchInfo>[
      for (final name in names)
        GitBranchInfo(
          name: name,
          isCurrent: name == current,
          hash: hashes[name],
        ),
    ];
  }

  /// Membuat branch baru dari commit terakhir.
  Future<void> createBranch(String name, {bool checkout = false}) async {
    final error = branchNameError(name);
    if (error != null) {
      throw GitObjectException(error);
    }
    final existing = await branches();
    if (existing.any((branch) => branch.name == name)) {
      throw GitObjectException('Branch "$name" sudah ada');
    }
    final head = await headCommit();
    if (head == null) {
      throw const GitObjectException(
        'Buat commit pertama dulu sebelum membuat branch',
      );
    }
    await _writeRef('refs/heads/$name', head);
    if (checkout) {
      await switchBranch(name);
    }
  }

  /// Pindah branch. Working tree harus bersih agar tidak ada file hilang.
  Future<void> switchBranch(String name) async {
    final current = await currentBranch();
    if (name == current) {
      return;
    }
    final target = (await branches()).where((branch) => branch.name == name);
    if (target.isEmpty) {
      throw GitObjectException('Branch "$name" tidak ditemukan');
    }
    final hash = target.first.hash;
    final tree = hash == null
        ? const <String, String>{}
        : await flattenTree((await readCommit(hash)).tree);
    await _ensureCheckoutSafe(tree);
    await _checkoutTree(tree);
    await File('$gitPath/HEAD').writeAsString('ref: refs/heads/$name\n');
    await _writeIndex(tree);
  }

  /// Menghapus branch lokal. Branch yang belum digabung butuh [force].
  Future<void> deleteBranch(String name, {bool force = false}) async {
    final current = await currentBranch();
    if (name == current) {
      throw const GitObjectException('Branch aktif tidak bisa dihapus');
    }
    final target = (await branches()).where((branch) => branch.name == name);
    if (target.isEmpty) {
      throw GitObjectException('Branch "$name" tidak ditemukan');
    }
    final tip = target.first.hash;
    if (!force && tip != null) {
      final head = await headCommit();
      if (head == null || !await _isAncestor(tip, head)) {
        throw GitBranchNotMerged(
          'Branch "$name" punya commit yang belum digabung',
        );
      }
    }
    await _deleteRef('refs/heads/$name');
  }

  /// Menulis ulang proyek agar sama persis dengan sebuah commit, lalu
  /// menyimpannya sebagai commit baru di branch aktif.
  ///
  /// Working tree harus bersih supaya perubahan yang belum disimpan tidak
  /// hilang. Riwayat lama tetap utuh (seperti revert seluruh proyek).
  Future<GitCommitInfo> restoreProjectFromCommit(
    String hash, {
    String? message,
  }) async {
    final commit = await readCommit(hash);
    final tree = await flattenTree(commit.tree);
    await _ensureCheckoutSafe(tree);
    await _checkoutTree(tree);
    await _writeIndex(tree);
    final text = message?.trim();
    return commitStaged(
      text == null || text.isEmpty ? 'Pulihkan ke ${commit.shortHash}' : text,
    );
  }

  /// Mengembalikan file ke versi commit terakhir.
  Future<void> restoreFile(String path) async {
    final bytes = await fileAtHead(path);
    if (bytes == null) {
      return;
    }
    final file = File('$rootPath/$path');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  /// Apakah [ancestor] reachable dari [descendant] lewat rantai parentcommit.
  ///
  /// Semua parent commit diperiksa (termasuk merge commit dari remote).
  Future<bool> isAncestor(String ancestor, String descendant) {
    return _isAncestor(ancestor, descendant);
  }

  /// Memajukan branch aktif ke [hash] (fast-forward pull).
  ///
  /// Perubahan pada file terlacak dan file untracked yang akan tertimpa
  /// memblokir operasi; tab editor ditutup oleh pemanggil setelah berhasil.
  Future<void> fastForwardTo(String hash) async {
    final commit = await readCommit(hash);
    final tree = await flattenTree(commit.tree);
    await _ensureCheckoutSafe(tree);
    await _checkoutTree(tree);
    await _writeHead(hash);
    await _writeIndex(tree);
  }

  /// Menyiapkan working tree hasil clone untuk [branch] pada [hash].
  ///
  /// Dipakai hanya pada repositori yang baru diinisialisasi (index kosong).
  Future<void> checkoutCloneBranch(String branch, String hash) async {
    final error = branchNameError(branch);
    if (error != null) {
      throw GitObjectException(error);
    }
    final commit = await readCommit(hash);
    final tree = await flattenTree(commit.tree);
    await _checkoutTree(tree);
    await _writeIndex(tree);
    await File('$gitPath/HEAD').writeAsString('ref: refs/heads/$branch\n');
    await _writeRef('refs/heads/$branch', hash);
  }

  /// Identitas yang dipakai untuk commit berikutnya.
  Future<({String name, String email})> user() async {
    return _readUser();
  }

  /// Menyimpan nama dan email author/committer di `.git/config`.
  Future<void> setUser(String name, String email) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim();
    if (cleanName.isEmpty || cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw const GitObjectException('Nama dan email Git tidak valid');
    }
    final config = File('$gitPath/config');
    final kept = <String>[];
    var inUser = false;
    if (await config.exists()) {
      for (final line in await config.readAsLines()) {
        final trimmed = line.trim();
        if (trimmed.startsWith('[')) {
          inUser = trimmed.toLowerCase() == '[user]';
        }
        if (inUser) {
          continue;
        }
        kept.add(line);
      }
    }
    while (kept.isNotEmpty && kept.last.trim().isEmpty) {
      kept.removeLast();
    }
    kept.addAll(<String>[
      '[user]',
      '\tname = $cleanName',
      '\temail = $cleanEmail',
      '',
    ]);
    await config.writeAsString(kept.join('\n'));
  }

  /// URL remote dari `.git/config` (mis. `[remote "origin"] url = ...`).
  Future<String?> remoteUrl({String name = 'origin'}) async {
    final config = File('$gitPath/config');
    if (!await config.exists()) {
      return null;
    }
    final header = '[remote "$name"]'.toLowerCase();
    var inRemote = false;
    for (final line in await config.readAsLines()) {
      final trimmed = line.trim();
      if (trimmed.startsWith('[')) {
        inRemote = trimmed.toLowerCase() == header;
        continue;
      }
      if (!inRemote || !trimmed.contains('=')) {
        continue;
      }
      final split = trimmed.indexOf('=');
      final key = trimmed.substring(0, split).trim().toLowerCase();
      final value = trimmed.substring(split + 1).trim();
      if (key == 'url' && value.isNotEmpty) {
        return value;
      }
    }
    return null;
  }

  /// Menyimpan URL remote ke `.git/config` beserta refspec fetch standar.
  ///
  /// URL dinormalkan dan tidak boleh memuat token di dalamnya.
  Future<void> setRemoteUrl(String url, {String name = 'origin'}) async {
    if (!RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(name)) {
      throw GitObjectException('Nama remote tidak valid: $name');
    }
    final normalized = normalizeGitRemoteUrl(url);
    final config = File('$gitPath/config');
    final kept = <String>[];
    final headerPattern = RegExp(
      r'^\[remote\s+"([^"]*)"\]$',
      caseSensitive: false,
    );
    var skip = false;
    if (await config.exists()) {
      for (final line in await config.readAsLines()) {
        final trimmed = line.trim();
        if (trimmed.startsWith('[')) {
          final match = headerPattern.firstMatch(trimmed);
          skip = match != null && match.group(1) == name;
          if (skip) {
            continue;
          }
        }
        if (skip) {
          continue;
        }
        kept.add(line);
      }
    }
    while (kept.isNotEmpty && kept.last.trim().isEmpty) {
      kept.removeLast();
    }
    kept.addAll(<String>[
      '[remote "$name"]',
      '\turl = $normalized',
      '\tfetch = +refs/heads/*:refs/remotes/$name/*',
      '',
    ]);
    await config.writeAsString('${kept.join('\n')}\n', flush: true);
  }

  /// Hash yang ditunjuk sebuah ref, atau `null` kalau ref belum ada.
  Future<String?> refHash(String ref) => _readRef(ref);

  /// Menulis ref langsung ke file di bawah `.git/<ref>`.
  Future<void> writeRef(String ref, String hash) async {
    if (!_validHash(hash)) {
      throw GitObjectException('Hash tidak valid: $hash');
    }
    if (!ref.startsWith('refs/')) {
      throw GitObjectException('Nama ref tidak valid: $ref');
    }
    await _writeRef(ref, hash);
  }

  /// Menghapus ref (termasuk entri di `packed-refs`).
  Future<void> deleteRef(String ref) async {
    if (!ref.startsWith('refs/')) {
      throw GitObjectException('Nama ref tidak valid: $ref');
    }
    await _deleteRef(ref);
  }

  /// Semua ref di bawah [prefix] yang menunjuk hash valid (bukan symref).
  Future<List<String>> refsUnder(String prefix) async {
    final result = <String>{};
    final directory = Directory('$gitPath/refs');
    if (await directory.exists()) {
      final base = directory.absolute.path;
      await for (final entity in directory.list(recursive: true)) {
        if (entity is! File) {
          continue;
        }
        final absolute = entity.absolute.path;
        if (!absolute.startsWith('$base/') && !absolute.startsWith('$base\\')) {
          continue;
        }
        final relative =
            absolute.substring(base.length + 1).replaceAll('\\', '/');
        final ref = 'refs/$relative';
        if (!ref.startsWith(prefix)) {
          continue;
        }
        final value = (await entity.readAsString()).trim();
        if (_validHash(value)) {
          result.add(ref);
        }
      }
    }
    final packed = File('$gitPath/packed-refs');
    if (await packed.exists()) {
      for (final line in await packed.readAsLines()) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('#')) {
          continue;
        }
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length >= 2 &&
            parts[1].startsWith(prefix) &&
            _validHash(parts[0])) {
          result.add(parts[1]);
        }
      }
    }
    return result.toList()..sort();
  }

  /// Nama ref yang sedang ditunjuk `HEAD` (mis. `refs/heads/main`), atau
  /// `null` kalau `HEAD` terlepas.
  Future<String?> headRefName() => _headRef();

  /// Mengarahkan `HEAD` ke branch [branch].
  Future<void> setHeadBranch(String branch) async {
    final error = branchNameError(branch);
    if (error != null) {
      throw GitObjectException(error);
    }
    await File('$gitPath/HEAD').writeAsString('ref: refs/heads/$branch\n');
  }

  /// Target symref (isi `ref: ...`), atau `null` kalau bukan symref.
  Future<String?> symbolicRefTarget(String ref) async {
    final file = File('$gitPath/$ref');
    if (!await file.exists()) {
      return null;
    }
    final value = (await file.readAsString()).trim();
    return value.startsWith('ref: ') ? value.substring(5).trim() : null;
  }

  /// Menulis symref (mis. `refs/remotes/origin/HEAD`).
  Future<void> writeSymbolicRef(String ref, String target) async {
    final file = File('$gitPath/$ref');
    await file.parent.create(recursive: true);
    await file.writeAsString('ref: $target\n', flush: true);
    await _removePackedRef(ref);
  }

  /// Memeriksa nama branch dan mengembalikan pesan kesalahan, atau `null`.
  static String? branchNameError(String name) {
    final value = name.trim();
    if (value.isEmpty) {
      return 'Nama branch tidak boleh kosong';
    }
    if (value.startsWith('-') || value.startsWith('.')) {
      return 'Nama branch tidak boleh diawali - atau .';
    }
    if (value.endsWith('/') || value.endsWith('.') || value.endsWith('.lock')) {
      return 'Nama branch tidak boleh berakhir /, ., atau .lock';
    }
    if (value.contains('..') ||
        value.contains('//') ||
        RegExp(r'[\s~^:?*\[\\]').hasMatch(value) ||
        value.contains('@{')) {
      return 'Nama branch mengandung karakter yang tidak diizinkan';
    }
    return null;
  }

  Future<String?> _headRef() async {
    final headFile = File('$gitPath/HEAD');
    if (!await headFile.exists()) {
      return null;
    }
    final head = (await headFile.readAsString()).trim();
    if (!head.startsWith('ref: ')) {
      return null;
    }
    return head.substring(5).trim();
  }

  Future<String?> _readRef(String ref) async {
    final refFile = File('$gitPath/$ref');
    if (await refFile.exists()) {
      final value = (await refFile.readAsString()).trim();
      return _validHash(value) ? value : null;
    }
    final packed = File('$gitPath/packed-refs');
    if (await packed.exists()) {
      for (final line in await packed.readAsLines()) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('#')) {
          continue;
        }
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length >= 2 && parts[1] == ref && _validHash(parts[0])) {
          return parts[0];
        }
      }
    }
    return null;
  }

  Future<void> _writeRef(String ref, String hash) async {
    final file = File('$gitPath/$ref');
    await file.parent.create(recursive: true);
    await file.writeAsString('$hash\n', flush: true);
    await _removePackedRef(ref);
  }

  Future<void> _deleteRef(String ref) async {
    final file = File('$gitPath/$ref');
    if (await file.exists()) {
      await file.delete();
    }
    await _removePackedRef(ref);
  }

  Future<void> _removePackedRef(String ref) async {
    final packed = File('$gitPath/packed-refs');
    if (!await packed.exists()) {
      return;
    }
    final kept = <String>[];
    for (final line in await packed.readAsLines()) {
      if (!line.trim().endsWith(' $ref')) {
        kept.add(line);
      }
    }
    await packed.writeAsString('${kept.join('\n')}\n');
  }

  Future<void> _updateCurrentRef(String? hash) async {
    final ref = await _headRef();
    if (ref == null) {
      throw const GitObjectException('HEAD sedang terlepas');
    }
    if (hash == null) {
      await _deleteRef(ref);
    } else {
      await _writeRef(ref, hash);
    }
  }

  Future<void> _writeHead(String hash) async {
    await _updateCurrentRef(hash);
  }

  Future<bool> _isAncestor(String ancestor, String descendant) async {
    if (ancestor == descendant) {
      return true;
    }
    final visited = <String>{};
    final stack = <String>[descendant];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (current == ancestor) {
        return true;
      }
      if (!visited.add(current)) {
        continue;
      }
      final object = await _readObject(current);
      if (object.type != 'commit') {
        continue;
      }
      stack.addAll(_commitParents(object.data));
    }
    return false;
  }

  static List<String> _commitParents(Uint8List data) {
    final separator = _indexOfDoubleNewline(data);
    final header = utf8.decode(
      separator < 0 ? data : Uint8List.sublistView(data, 0, separator),
      allowMalformed: true,
    );
    final parents = <String>[];
    for (final line in const LineSplitter().convert(header)) {
      if (line.startsWith('parent ')) {
        final value = line.substring(7).trim();
        if (_validHash(value)) {
          parents.add(value);
        }
      }
    }
    return parents;
  }

  static int _indexOfDoubleNewline(Uint8List data) {
    for (var index = 0; index + 1 < data.length; index++) {
      if (data[index] == 0x0a && data[index + 1] == 0x0a) {
        return index;
      }
    }
    return -1;
  }

  /// Memastikan checkout tidak menghilangkan perubahan yang belum di-commit.
  ///
  /// File yang belum dilacak boleh tetap ada selama path-nya tidak dipakai
  /// oleh tree tujuan (kalau dipakai, file itu akan tertimpa).
  Future<void> _ensureCheckoutSafe(Map<String, String> target) async {
    final status = await this.status();
    final trackedChanges = status.entries.where((entry) => !entry.isUntracked);
    if (trackedChanges.isNotEmpty) {
      throw const GitWorkingTreeDirty(
        'Commit atau buang perubahan pada file yang dilacak dulu',
      );
    }
    for (final entry in status.untracked) {
      if (target.containsKey(entry.path)) {
        throw GitWorkingTreeDirty(
          'File "${entry.path}" belum dilacak dan akan tertimpa checkout',
        );
      }
    }
  }

  Future<void> _checkoutTree(Map<String, String> tree) async {
    final current = await indexTree();
    for (final entry in tree.entries) {
      if (current[entry.key] == entry.value) {
        continue;
      }
      final bytes = (await _readObject(entry.value)).data;
      final file = File('$rootPath/${entry.key}');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
    }
    for (final path in current.keys) {
      if (tree.containsKey(path)) {
        continue;
      }
      final file = File('$rootPath/$path');
      if (await file.exists()) {
        await file.delete();
        await _removeEmptyParents(file.parent);
      }
    }
  }

  Future<void> _removeEmptyParents(Directory directory) async {
    var current = directory;
    final root = Directory(rootPath).absolute.path;
    while (current.absolute.path != root) {
      if (!await current.exists()) {
        current = current.parent;
        continue;
      }
      if (!await current.list().isEmpty) {
        return;
      }
      await current.delete();
      current = current.parent;
    }
  }

  List<GitChange> _compareTrees(
    Map<String, String> oldTree,
    Map<String, String> newTree,
  ) {
    final changes = <GitChange>[];
    for (final entry in newTree.entries) {
      final previous = oldTree[entry.key];
      if (previous == null) {
        changes.add(GitChange(path: entry.key, kind: GitChangeKind.added));
      } else if (previous != entry.value) {
        changes.add(GitChange(path: entry.key, kind: GitChangeKind.modified));
      }
    }
    for (final path in oldTree.keys) {
      if (!newTree.containsKey(path)) {
        changes.add(GitChange(path: path, kind: GitChangeKind.deleted));
      }
    }
    changes.sort((a, b) => a.path.compareTo(b.path));
    return changes;
  }

  Future<void> _flatten(
    String treeHash,
    String prefix,
    Map<String, String> files,
  ) async {
    final object = await _readObject(treeHash);
    if (object.type != 'tree') {
      throw GitObjectException('Objek $treeHash bukan tree');
    }
    var index = 0;
    final data = object.data;
    while (index < data.length) {
      final space = data.indexOf(0x20, index);
      if (space < 0) {
        break;
      }
      final mode = ascii.decode(data.sublist(index, space));
      final zero = data.indexOf(0x00, space + 1);
      if (zero < 0) {
        break;
      }
      final name = utf8.decode(data.sublist(space + 1, zero));
      if (zero + 21 > data.length) {
        break;
      }
      final sha = _hex(data.sublist(zero + 1, zero + 21));
      index = zero + 21;
      if (mode == '160000') {
        // Submodule (gitlink) bukan blob; belum didukung untuk checkout.
        continue;
      }
      if (mode == '40000' || mode == '040000') {
        await _flatten(sha, '$prefix$name/', files);
      } else {
        files['$prefix$name'] = sha;
      }
    }
  }

  Future<Map<String, String>> _scanWorkingTree({
    required bool writeObjects,
  }) async {
    final result = <String, String>{};
    final root = Directory(rootPath);
    if (!await root.exists()) {
      return result;
    }
    await for (final entity in root.list(followLinks: false)) {
      await _scanEntity(entity, '', result, writeObjects);
    }
    return result;
  }

  Future<void> _scanEntity(
    FileSystemEntity entity,
    String prefix,
    Map<String, String> result,
    bool writeObjects,
  ) async {
    final name = _baseName(entity.path);
    if (name.isEmpty || kGitIgnoredNames.contains(name)) {
      return;
    }
    final type = await FileSystemEntity.type(entity.path, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      await for (final child
          in Directory(entity.path).list(followLinks: false)) {
        await _scanEntity(child, '$prefix$name/', result, writeObjects);
      }
    } else if (type == FileSystemEntityType.file) {
      final path = '$prefix$name';
      final bytes = await File(entity.path).readAsBytes();
      result[path] = writeObjects
          ? await _writeObject('blob', bytes)
          : _hashObject('blob', bytes);
    }
  }

  Future<String> _writeTree(Map<String, String> files) async {
    final root = _TreeBuilder();
    for (final entry in files.entries) {
      root.add(entry.key.split('/'), entry.value);
    }
    return _writeTreeNode(root);
  }

  Future<String> _writeTreeNode(_TreeBuilder node) async {
    final entries = <_TreeEntry>[];
    for (final entry in node.files.entries) {
      entries.add(_TreeEntry('100644', entry.key, entry.value));
    }
    for (final entry in node.directories.entries) {
      final hash = await _writeTreeNode(entry.value);
      entries.add(_TreeEntry('40000', entry.key, hash));
    }
    // Git mengurutkan entri seperti nama folder diberi akhiran `/`.
    entries.sort(
      (a, b) => _compareBytes(
        utf8.encode(_sortName(a)),
        utf8.encode(_sortName(b)),
      ),
    );
    final buffer = BytesBuilder(copy: false);
    for (final entry in entries) {
      buffer.add(ascii.encode('${entry.mode} ${entry.name}\x00'));
      buffer.add(_fromHex(entry.hash));
    }
    return _writeObject('tree', buffer.takeBytes());
  }

  String _hashObject(String type, List<int> body) {
    final header = utf8.encode('$type ${body.length}\x00');
    final store = Uint8List(header.length + body.length)
      ..setRange(0, header.length, header)
      ..setRange(header.length, header.length + body.length, body);
    return sha1.convert(store).toString();
  }

  /// Menulis `index` versi 2 supaya Git biasa melihat staging area yang sama.
  ///
  /// Informasi stat yang tidak tersedia di Dart (dev/ino/uid/gid) diisi nol;
  /// Git akan menyegarkannya sendiri saat pertama kali dipakai.
  Future<void> _writeIndex(Map<String, String> files) async {
    final paths = files.keys.toList()..sort();
    final entries = BytesBuilder(copy: false);
    for (final path in paths) {
      FileStat? stat;
      try {
        stat = await File('$rootPath/$path').stat();
      } catch (_) {
        stat = null;
      }
      final pathBytes = utf8.encode(path);
      final seconds =
          stat == null ? 0 : stat.modified.millisecondsSinceEpoch ~/ 1000;
      final nanos = stat == null
          ? 0
          : (stat.modified.millisecondsSinceEpoch % 1000) * 1000000;
      final entry = BytesBuilder(copy: false);
      void addUint32(int value) {
        entry.add(Uint8List(4)..buffer.asByteData().setUint32(0, value));
      }

      addUint32(seconds); // ctime
      addUint32(nanos);
      addUint32(seconds); // mtime
      addUint32(nanos);
      addUint32(0); // dev
      addUint32(0); // ino
      addUint32(stat?.mode ?? 0x81A4);
      addUint32(0); // uid
      addUint32(0); // gid
      addUint32(stat?.size ?? 0);
      entry.add(_fromHex(files[path]!));
      final flags = pathBytes.length > 0xFFF ? 0xFFF : pathBytes.length;
      entry.add(Uint8List(2)..buffer.asByteData().setUint16(0, flags));
      entry.add(pathBytes);
      entry.addByte(0);
      final raw = entry.takeBytes();
      // Entri index selalu kelipatan 8 byte.
      final padded = Uint8List((raw.length + 7) & ~7)
        ..setRange(0, raw.length, raw);
      entries.add(padded);
    }
    final body = entries.takeBytes();
    final header = Uint8List(12)
      ..buffer.asByteData().setUint32(0, 0x44495243) // DIRC
      ..buffer.asByteData().setUint32(4, 2)
      ..buffer.asByteData().setUint32(8, paths.length);
    final content = Uint8List(header.length + body.length)
      ..setRange(0, header.length, header)
      ..setRange(header.length, header.length + body.length, body);
    final checksum = sha1.convert(content).bytes;
    final file = File('$gitPath/index');
    await file.writeAsBytes(<int>[...content, ...checksum], flush: true);
  }

  Future<String> _writeObject(String type, List<int> body) async {
    final header = utf8.encode('$type ${body.length}\x00');
    final store = Uint8List(header.length + body.length)
      ..setRange(0, header.length, header)
      ..setRange(header.length, header.length + body.length, body);
    final hash = sha1.convert(store).toString();
    final file = File(
      '$gitPath/objects/${hash.substring(0, 2)}/${hash.substring(2)}',
    );
    if (!await file.exists()) {
      await file.parent.create(recursive: true);
      final compressed = ZLibCodec(level: 6).encode(store);
      await file.writeAsBytes(compressed, flush: true);
    }
    return hash;
  }

  Future<_GitObject> _readObject(String hash) async {
    if (!_validHash(hash)) {
      throw GitObjectException('Hash tidak valid: $hash');
    }
    final file = File(
      '$gitPath/objects/${hash.substring(0, 2)}/${hash.substring(2)}',
    );
    if (!await file.exists()) {
      throw GitObjectException(
        'Objek $hash tidak ditemukan (repositori yang di-pack belum didukung)',
      );
    }
    final raw = Uint8List.fromList(
      ZLibCodec().decode(await file.readAsBytes()),
    );
    final zero = raw.indexOf(0x00);
    if (zero < 0) {
      throw GitObjectException('Objek $hash rusak');
    }
    final header = ascii.decode(raw.sublist(0, zero));
    final parts = header.split(' ');
    if (parts.length != 2) {
      throw GitObjectException('Header objek $hash rusak');
    }
    return _GitObject(
      type: parts[0],
      data: Uint8List.sublistView(raw, zero + 1),
    );
  }

  Future<({String name, String email})> _readUser() async {
    var name = 'Ncode';
    var email = 'ncode@localhost';
    final config = File('$gitPath/config');
    if (await config.exists()) {
      var inUser = false;
      for (final line in await config.readAsLines()) {
        final trimmed = line.trim();
        if (trimmed.startsWith('[')) {
          inUser = trimmed.toLowerCase() == '[user]';
          continue;
        }
        if (!inUser || !trimmed.contains('=')) {
          continue;
        }
        final split = trimmed.indexOf('=');
        final key = trimmed.substring(0, split).trim().toLowerCase();
        final value = trimmed.substring(split + 1).trim();
        if (key == 'name' && value.isNotEmpty) {
          name = value;
        } else if (key == 'email' && value.isNotEmpty) {
          email = value;
        }
      }
    }
    return (name: name, email: email);
  }

  void _validatePath(String path) {
    if (path.isEmpty ||
        path.startsWith('/') ||
        path.replaceAll('\\', '/').split('/').contains('..') ||
        path.split('/').first == '.git') {
      throw GitObjectException('Path tidak valid: $path');
    }
  }

  static bool _validHash(String value) {
    return RegExp(r'^[0-9a-f]{40}$').hasMatch(value);
  }

  static String _baseName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final index = normalized.lastIndexOf('/');
    return index < 0 ? normalized : normalized.substring(index + 1);
  }

  static String _hex(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static Uint8List _fromHex(String value) {
    final bytes = Uint8List(value.length ~/ 2);
    for (var index = 0; index < bytes.length; index++) {
      bytes[index] = int.parse(
        value.substring(index * 2, index * 2 + 2),
        radix: 16,
      );
    }
    return bytes;
  }

  static int _compareBytes(List<int> a, List<int> b) {
    final length = a.length < b.length ? a.length : b.length;
    for (var index = 0; index < length; index++) {
      final diff = a[index] - b[index];
      if (diff != 0) {
        return diff;
      }
    }
    return a.length - b.length;
  }

  static String _sortName(_TreeEntry entry) {
    return entry.mode == '40000' ? '${entry.name}/' : entry.name;
  }

  static String _formatOffset(Duration offset) {
    final sign = offset.isNegative ? '-' : '+';
    final totalMinutes = offset.inMinutes.abs();
    final hours = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$sign$hours$minutes';
  }

  static (String, String, DateTime) _parseIdentity(String value) {
    final open = value.indexOf('<');
    final close = value.indexOf('>');
    if (open < 0 || close < 0 || close < open) {
      return (
        value.trim(),
        '',
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
    }
    final name = value.substring(0, open).trim();
    final email = value.substring(open + 1, close).trim();
    final rest = value.substring(close + 1).trim().split(RegExp(r'\s+'));
    var time = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    if (rest.isNotEmpty) {
      final seconds = int.tryParse(rest.first);
      if (seconds != null) {
        time = DateTime.fromMillisecondsSinceEpoch(
          seconds * 1000,
          isUtc: true,
        ).toLocal();
      }
    }
    return (name, email, time);
  }
}

/// Repositori bersih: tidak ada yang perlu di-commit.
class GitNothingToCommit implements Exception {
  const GitNothingToCommit();

  @override
  String toString() => 'Tidak ada perubahan untuk di-commit';
}

/// Working tree masih punya perubahan yang bisa hilang.
class GitWorkingTreeDirty implements Exception {
  const GitWorkingTreeDirty(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Branch punya commit yang belum digabung ke branch aktif.
class GitBranchNotMerged implements Exception {
  const GitBranchNotMerged(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Objek Git hilang atau rusak.
class GitObjectException implements Exception {
  const GitObjectException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _GitObject {
  const _GitObject({required this.type, required this.data});

  final String type;
  final Uint8List data;
}

class _TreeBuilder {
  final Map<String, String> files = <String, String>{};
  final Map<String, _TreeBuilder> directories = <String, _TreeBuilder>{};

  void add(List<String> parts, String hash) {
    if (parts.length == 1) {
      files[parts.first] = hash;
      return;
    }
    directories
        .putIfAbsent(parts.first, _TreeBuilder.new)
        .add(parts.sublist(1), hash);
  }
}

class _TreeEntry {
  const _TreeEntry(this.mode, this.name, this.hash);

  final String mode;
  final String name;
  final String hash;
}
