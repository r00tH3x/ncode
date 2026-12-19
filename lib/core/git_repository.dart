import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'git_ignore.dart';
import 'git_lfs.dart';
import 'git_merge.dart';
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
enum GitChangeKind { added, modified, deleted, renamed }

/// Satu file yang berbeda pada sebuah perbandingan tree.
class GitChange {
  const GitChange({required this.path, required this.kind, this.oldPath});

  /// Path relatif terhadap akar proyek, memakai `/` sebagai pemisah.
  final String path;
  final GitChangeKind kind;

  /// Path lama ketika [kind] bernilai [GitChangeKind.renamed].
  final String? oldPath;
}

/// Satu baris status: perubahan ter-stage dan/atau perubahan di working tree.
class GitStatusEntry {
  const GitStatusEntry({
    required this.path,
    this.staged,
    this.unstaged,
    this.oldPath,
  });

  final String path;

  /// Path lama ketika perubahan ini berupa rename.
  final String? oldPath;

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
    this.parents = const <String>[],
  });

  final String hash;
  final String tree;
  final String message;
  final String author;
  final String email;
  final DateTime time;

  /// Induk pertama (kompatibel dengan `git log --first-parent`).
  final String? parent;

  /// Semua induk commit, termasuk induk kedua dan seterusnya untuk merge.
  final List<String> parents;

  String get shortHash => hash.length > 7 ? hash.substring(0, 7) : hash;
}

/// Satu entri stash (setara `git stash list`).
class GitStashEntry {
  const GitStashEntry({
    required this.index,
    required this.hash,
    required this.branch,
    required this.message,
    required this.time,
  });

  /// Posisi stash, sama dengan `stash@{index}` (0 paling baru).
  final int index;
  final String hash;
  final String branch;
  final String message;
  final DateTime time;

  String get shortHash => hash.length > 7 ? hash.substring(0, 7) : hash;
}

/// Ringkasan pembersihan objek Git LFS lokal.
class GitLfsPruneResult {
  const GitLfsPruneResult({
    required this.removed,
    required this.bytesFreed,
    required this.kept,
  });

  final int removed;
  final int bytesFreed;
  final int kept;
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

/// Satu tag Git lokal.
class GitTagInfo {
  const GitTagInfo({
    required this.name,
    required this.targetHash,
    required this.objectHash,
    this.isAnnotated = false,
    this.message = '',
  });

  final String name;

  /// Hash objek yang ditunjuk tag (biasanya commit).
  final String targetHash;

  /// Hash objek tag itu sendiri; sama dengan [targetHash] untuk tag ringan.
  final String objectHash;
  final bool isAnnotated;
  final String message;

  String get shortHash =>
      targetHash.length > 7 ? targetHash.substring(0, 7) : targetHash;
}

/// Hasil merge branch/commit lain ke branch aktif.
class GitMergeResult {
  const GitMergeResult({
    required this.alreadyUpToDate,
    required this.fastForwarded,
    required this.merged,
    required this.conflicted,
    this.commitHash,
    this.conflicts = const <String>[],
  });

  final bool alreadyUpToDate;
  final bool fastForwarded;

  /// Merge commit berhasil dibuat otomatis tanpa konflik.
  final bool merged;

  /// Ada konflik yang perlu diselesaikan manual.
  final bool conflicted;
  final String? commitHash;
  final List<String> conflicts;
}

/// Status merge yang sedang tertunda karena konflik.
class GitMergeState {
  const GitMergeState({
    required this.head,
    required this.mergeHead,
    required this.base,
    required this.message,
    required this.otherLabel,
    required this.conflicts,
  });

  factory GitMergeState.fromJson(Map<String, Object?> json) {
    List<String> list(String key) {
      final raw = json[key];
      if (raw is! List) {
        return const <String>[];
      }
      return raw.whereType<String>().toList();
    }

    return GitMergeState(
      head: json['head']?.toString() ?? '',
      mergeHead: json['mergeHead']?.toString() ?? '',
      base: json['base']?.toString(),
      message: json['message']?.toString() ?? '',
      otherLabel: json['otherLabel']?.toString() ?? 'remote',
      conflicts: list('conflicts'),
    );
  }

  final String head;
  final String mergeHead;
  final String? base;
  final String message;
  final String otherLabel;
  final List<String> conflicts;

  bool get hasConflicts => conflicts.isNotEmpty;

  Map<String, Object?> toJson() => <String, Object?>{
        'head': head,
        'mergeHead': mergeHead,
        'base': base,
        'message': message,
        'otherLabel': otherLabel,
        'conflicts': conflicts,
      };

  GitMergeState copyWith({List<String>? conflicts}) {
    return GitMergeState(
      head: head,
      mergeHead: mergeHead,
      base: base,
      message: message,
      otherLabel: otherLabel,
      conflicts: conflicts ?? this.conflicts,
    );
  }
}

/// Repositori Git lokal yang ditulis langsung dengan format objek Git.
///
/// Memakai objek lepas (`loose objects`), pack lokal, index versi 2, dan branch
/// lokal. Tidak butuh binary `git` di Android. Commit tetap bisa dibaca Git
/// biasa, termasuk repositori yang sudah di-`git gc`.
class GitRepository {
  GitRepository(this.rootPath);

  final String rootPath;

  /// Penyimpanan objek Git LFS milik repositori ini.
  late final GitLfsObjectStore lfsStore = GitLfsObjectStore(rootPath);

  Map<String, GitRawObject>? _packedCache;
  bool _packsLoaded = false;
  Set<String>? _shallowCache;

  String get gitPath => '$rootPath/.git';

  Future<bool> isInitialized() async {
    if (!await Directory(gitPath).exists()) {
      return false;
    }
    return File('$gitPath/HEAD').exists();
  }

  /// Batas commit dangkal dari `.git/shallow`.
  ///
  /// Commit yang tercantum di sini diperlakukan sebagai akar sementara:
  /// parent-nya tidak ditelusuri dan tidak dianggap hilang rusak.
  Future<Set<String>> shallowCommits() async {
    final cached = _shallowCache;
    if (cached != null) {
      return Set<String>.unmodifiable(cached);
    }
    final file = File('$gitPath/shallow');
    final hashes = <String>{};
    if (await file.exists()) {
      for (final line in await file.readAsLines()) {
        final value = line.trim();
        if (_validHash(value)) {
          hashes.add(value);
        }
      }
    }
    _shallowCache = Set<String>.of(hashes);
    return Set<String>.unmodifiable(hashes);
  }

  /// Apakah repositori ini memiliki batas clone dangkal.
  Future<bool> isShallow() async => (await shallowCommits()).isNotEmpty;

  /// Menyimpan daftar batas shallow; file dihapus kalau tidak ada batas lagi.
  Future<void> writeShallowCommits(Iterable<String> hashes) async {
    final cleaned = hashes
        .map((hash) => hash.trim())
        .where(_validHash)
        .toSet()
        .toList()
      ..sort();
    final file = File('$gitPath/shallow');
    if (cleaned.isEmpty) {
      if (await file.exists()) {
        await file.delete();
      }
      _shallowCache = <String>{};
      return;
    }
    await file.writeAsString('${cleaned.join('\n')}\n', flush: true);
    _shallowCache = cleaned.toSet();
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

  File _looseObjectFile(String hash) => File(
        '$gitPath/objects/${hash.substring(0, 2)}/${hash.substring(2)}',
      );

  /// Memuat semua objek dari pack lokal (`objects/pack/*.pack`) sekali saja.
  ///
  /// Repositori yang di-`git gc` atau dibawa dari komputer memakai pack, bukan
  /// objek lepas. Pack dari server remote tetap dipecah ke objek lepas saat
  /// fetch/clone, tetapi pack lokal tetap dibaca agar kompatibel dengan Git.
  Future<void> _ensurePackedObjectsLoaded() async {
    if (_packsLoaded) {
      return;
    }
    final objects = <String, GitRawObject>{};
    final directory = Directory('$gitPath/objects/pack');
    if (await directory.exists()) {
      final files = <File>[];
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File && entity.path.toLowerCase().endsWith('.pack')) {
          files.add(entity);
        }
      }
      files.sort((a, b) => a.path.compareTo(b.path));
      for (final file in files) {
        try {
          final decoded = await decodePackfile(await file.readAsBytes());
          for (final object in decoded) {
            objects.putIfAbsent(object.hash, () => object);
          }
        } catch (error) {
          throw GitObjectException(
            'Pack Git rusak ({name}): {detail}',
            <String, Object?>{
              'name': _baseName(file.path),
              'detail': '$error',
            },
          );
        }
      }
    }
    _packedCache = objects;
    _packsLoaded = true;
  }

  /// Apakah objek [hash] tersedia sebagai objek lepas atau di pack lokal.
  Future<bool> hasObject(String hash) async {
    if (!_validHash(hash)) {
      return false;
    }
    if (await _looseObjectFile(hash).exists()) {
      return true;
    }
    await _ensurePackedObjectsLoaded();
    return _packedCache!.containsKey(hash);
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
    final file = _looseObjectFile(hash);
    if (await file.exists()) {
      return readRawObject(hash);
    }
    await _ensurePackedObjectsLoaded();
    return _packedCache![hash];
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
    return _hashesOf(await _headEntries());
  }

  Future<Map<String, _GitFileEntry>> _headEntries() async {
    final head = await headCommit();
    if (head == null) {
      return <String, _GitFileEntry>{};
    }
    return _flattenEntries((await readCommit(head)).tree);
  }

  static Map<String, String> _hashesOf(Map<String, _GitFileEntry> entries) {
    return <String, String>{
      for (final entry in entries.entries) entry.key: entry.value.hash,
    };
  }

  /// Isi index (staging area): path relatif → hash blob.
  Future<Map<String, String>> indexTree() async {
    return _hashesOf(await _indexEntries());
  }

  Future<Map<String, _GitFileEntry>> _indexEntries() async {
    final file = File('$gitPath/index');
    if (!await file.exists()) {
      return <String, _GitFileEntry>{};
    }
    final bytes = await file.readAsBytes();
    if (bytes.length < 32) {
      return <String, _GitFileEntry>{};
    }
    final indexModifiedMicros =
        (await file.stat()).modified.microsecondsSinceEpoch;
    final data = ByteData.sublistView(bytes);
    if (data.getUint32(0) != 0x44495243) {
      throw const GitObjectException('File index Git rusak');
    }
    final version = data.getUint32(4);
    if (version != 2) {
      if (version == 4) {
        throw const GitObjectException(
          'Index Git versi 4 belum didukung; jalankan git reset di repo lain',
        );
      }
      throw GitObjectException(
        'Index Git versi {version} belum didukung; jalankan git reset di repo lain',
        <String, Object?>{'version': version},
      );
    }
    final storedChecksum = _hex(bytes.sublist(bytes.length - 20));
    final actualChecksum = sha1
        .convert(Uint8List.sublistView(bytes, 0, bytes.length - 20))
        .toString();
    if (storedChecksum != actualChecksum) {
      throw const GitObjectException('File index Git rusak (checksum)');
    }
    final count = data.getUint32(8);
    final result = <String, _GitFileEntry>{};
    var offset = 12;
    final limit = bytes.length - 20;
    for (var entry = 0; entry < count; entry++) {
      if (offset + 62 > limit) {
        throw const GitObjectException('File index Git rusak');
      }
      final flags = data.getUint16(offset + 60);
      if ((flags & 0x4000) != 0) {
        throw const GitObjectException(
          'Index Git memakai extended flag yang belum didukung; '
          'jalankan git reset di repo lain',
        );
      }
      final stage = (flags >> 12) & 3;
      if (stage != 0) {
        throw const GitObjectException(
          'Index Git sedang konflik merge; selesaikan konflik di komputer dulu',
        );
      }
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
        throw const GitObjectException('File index Git rusak');
      }
      final path = utf8.decode(bytes.sublist(start, end), allowMalformed: true);
      final mode = _normalizeGitMode(
        data.getUint32(offset + 24).toRadixString(8).padLeft(6, '0'),
      );
      final hash = _hex(bytes.sublist(offset + 40, offset + 60));
      final mtimeSeconds = data.getUint32(offset + 8);
      final mtimeNanos = data.getUint32(offset + 12);
      final size = data.getUint32(offset + 36);
      final mtimeMicros = mtimeSeconds * 1000000 + mtimeNanos ~/ 1000;
      // Entri "racy" (mtime >= mtime index) tidak boleh dipercaya untuk
      // melewati pembacaan file: file bisa diedit di timestamp yang sama.
      final cacheable = mtimeMicros < indexModifiedMicros;
      result[path] = _GitFileEntry(
        hash: hash,
        mode: mode,
        mtimeMicros: cacheable ? mtimeMicros : null,
        size: cacheable ? size : null,
      );
      final entryLength = (end - offset) + 1;
      offset += (entryLength + 7) & ~7;
    }
    return result;
  }

  Future<GitStatus> status() async {
    final branch = await currentBranch();
    final head = await headCommit();
    final committed =
        head == null ? <String, _GitFileEntry>{} : await _headEntries();
    final index = await _indexEntries();
    final working = await _scanWorkingTree(
      writeObjects: false,
      trackedPaths: <String>{...committed.keys, ...index.keys},
      cachedEntries: index,
      hashUntracked: false,
    );
    await _hashRenameCandidates(working, index);

    final paths = <String>{...committed.keys, ...index.keys, ...working.keys};
    final entries = <GitStatusEntry>[];
    for (final path in paths) {
      final headEntry = committed[path];
      final indexEntry = index[path];
      final workEntry = working[path];

      GitChangeKind? staged;
      if (headEntry == null && indexEntry != null) {
        staged = GitChangeKind.added;
      } else if (headEntry != null && indexEntry == null) {
        staged = GitChangeKind.deleted;
      } else if (headEntry != null &&
          indexEntry != null &&
          !headEntry.sameAs(indexEntry)) {
        staged = GitChangeKind.modified;
      }

      GitChangeKind? unstaged;
      if (indexEntry == null && workEntry != null) {
        unstaged = GitChangeKind.added;
      } else if (indexEntry != null && workEntry == null) {
        unstaged = GitChangeKind.deleted;
      } else if (indexEntry != null &&
          workEntry != null &&
          !indexEntry.sameAs(workEntry)) {
        unstaged = GitChangeKind.modified;
      }

      if (staged != null || unstaged != null) {
        entries.add(
          GitStatusEntry(path: path, staged: staged, unstaged: unstaged),
        );
      }
    }
    _pairStatusRenames(
      entries,
      committed: committed,
      index: index,
      working: working,
    );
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
    final index = await _indexEntries();
    final attributes = await lfsAttributesForWorkingTree(
      trackedPaths: <String>{path},
    );
    final fullPath = '$rootPath/$path';
    final type = await FileSystemEntity.type(fullPath, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      index.remove(path);
    } else if (type == FileSystemEntityType.directory) {
      throw GitObjectException(
        'Path adalah folder, bukan file: {path}',
        <String, Object?>{'path': path},
      );
    } else if (type == FileSystemEntityType.link) {
      final target = await Link(fullPath).target();
      final bytes = utf8.encode(target);
      index[path] = _GitFileEntry(
        hash: await _writeObject('blob', bytes),
        mode: '120000',
      );
    } else {
      final file = File(fullPath);
      // Stat diambil sebelum membaca isi: kalau file berubah di tengah proses,
      // mtime lama akan berbeda dari mtime sekarang sehingga status membaca
      // ulang (lebih aman daripada menyimpan stat yang lebih baru).
      final stat = await file.stat();
      final bytes = await file.readAsBytes();
      final blobBytes = await _lfsCleanBytes(
        path,
        bytes,
        attributes: attributes,
        writeObject: true,
      );
      index[path] = _GitFileEntry(
        hash: await _writeObject('blob', blobBytes),
        mode: _modeFromStat(stat),
        mtimeMicros: stat.modified.microsecondsSinceEpoch,
        size: stat.size,
      );
    }
    await _writeIndex(index);
    await _clearConflictPath(path);
  }

  /// Menandai semua file di working tree, termasuk penghapusan.
  Future<void> stageAll() async {
    final tracked = <String>{
      ...(await _headEntries()).keys,
      ...(await _indexEntries()).keys,
    };
    final working = await _scanWorkingTree(
      writeObjects: true,
      trackedPaths: tracked,
    );
    await _writeIndex(working);
    final state = await mergeState();
    if (state != null && state.conflicts.isNotEmpty) {
      await _writeMergeState(state.copyWith(conflicts: const <String>[]));
    }
  }

  /// Mengeluarkan satu file dari staging area (kembali ke versi HEAD).
  Future<void> unstageFile(String path) async {
    _validatePath(path);
    final index = await _indexEntries();
    final committed = await _headEntries();
    final headEntry = committed[path];
    if (headEntry == null) {
      index.remove(path);
    } else {
      index[path] = headEntry;
    }
    await _writeIndex(index);
  }

  Future<void> unstageAll() async {
    await _writeIndex(await _headEntries());
  }

  /// Membuang perubahan yang belum di-stage pada satu file.
  ///
  /// File yang belum dilacak akan dihapus. Perubahan yang sudah di-stage tetap
  /// aman di index.
  Future<void> discardWorkingFile(String path) async {
    _validatePath(path);
    final index = await _indexEntries();
    final entry = index[path];
    final fullPath = '$rootPath/$path';
    final type = await FileSystemEntity.type(fullPath, followLinks: false);
    if (entry == null) {
      if (type == FileSystemEntityType.notFound) {
        return;
      }
      if (type == FileSystemEntityType.directory) {
        await Directory(fullPath).delete(recursive: true);
      } else if (type == FileSystemEntityType.link) {
        await Link(fullPath).delete();
      } else {
        await File(fullPath).delete();
      }
      await _removeEmptyParents(Directory('$rootPath/$path').parent);
      return;
    }
    final attributes = await lfsAttributesForWorkingTree(
      trackedPaths: <String>{path},
    );
    await _writeWorkingEntry(path, entry, attributes: attributes);
  }

  /// Menyimpan semua perubahan sebagai satu commit baru.
  ///
  /// Semua file ikut di-stage terlebih dahulu; dipakai oleh alur lama dan tes.
  Future<GitCommitInfo> commitAll(String message) async {
    await stageAll();
    return commitStaged(message);
  }

  /// Membuat commit dari isi staging area saja.
  ///
  /// Kalau ada merge tertunda tanpa konflik tersisa, commit yang dibuat
  /// memakai dua parent (HEAD dan commit yang digabung) lalu status merge
  /// dibersihkan.
  Future<GitCommitInfo> commitStaged(String message) async {
    final cleanMessage = message.trim();
    if (cleanMessage.isEmpty) {
      throw ArgumentError('Pesan commit tidak boleh kosong');
    }
    final pending = await mergeState();
    if (pending != null && pending.conflicts.isNotEmpty) {
      throw GitMergeConflictPending(
        'Masih ada {count} file konflik. Selesaikan lalu stage file tersebut dulu.',
        <String, Object?>{'count': pending.conflicts.length},
      );
    }
    final head = await headCommit();
    final index = await _indexEntries();
    final rootTree = await _writeTree(index);
    if (pending == null) {
      if (head != null && rootTree == (await readCommit(head)).tree) {
        throw const GitNothingToCommit();
      }
      if (head == null && index.isEmpty) {
        throw const GitNothingToCommit();
      }
    }

    final user = await _readUser();
    final now = DateTime.now();
    final offset = _formatOffset(now.timeZoneOffset);
    final seconds = now.millisecondsSinceEpoch ~/ 1000;
    final parents = <String>[];
    if (head != null) {
      parents.add(head);
    }
    if (pending != null &&
        _validHash(pending.mergeHead) &&
        !parents.contains(pending.mergeHead)) {
      parents.add(pending.mergeHead);
    }
    final buffer = StringBuffer()..write('tree $rootTree\n');
    for (final parent in parents) {
      buffer.write('parent $parent\n');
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
    if (pending != null) {
      await _deleteMergeState();
    }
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
    if (await mergeState() != null) {
      throw const GitMergeConflictPending(
        'Selesaikan atau batalkan merge dulu sebelum amend commit.',
      );
    }
    final head = await headCommit();
    if (head == null) {
      throw const GitObjectException('Belum ada commit untuk di-amend');
    }
    final previous = await readCommit(head);
    final index = await _indexEntries();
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
    // Commit batas clone dangkal tidak punya parent yang bisa dirujuk.
    final shallow = await shallowCommits();
    final parent = shallow.contains(head) ? null : previous.parent;
    final buffer = StringBuffer()..write('tree $rootTree\n');
    if (parent != null) {
      buffer.write('parent $parent\n');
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
    // Penanda shallow lama sengaja dibiarkan seperti Git asli: commit lama
    // masih bisa dirujuk ref lain, dan unshallow berikutnya akan melepasnya.
    return GitCommitInfo(
      hash: hash,
      tree: rootTree,
      message: cleanMessage,
      author: previous.author,
      email: previous.email,
      time: previous.time,
      parent: parent,
    );
  }

  /// Membatalkan commit terakhir tetapi mempertahankan perubahannya di disk
  /// dan mengosongkan staging area (setara `git reset --mixed HEAD~1`).
  Future<void> undoLastCommit() async {
    if (await mergeState() != null) {
      throw const GitMergeConflictPending(
        'Selesaikan atau batalkan merge dulu sebelum membatalkan commit.',
      );
    }
    final head = await headCommit();
    if (head == null) {
      throw const GitObjectException('Belum ada commit untuk dibatalkan');
    }
    final commit = await readCommit(head);
    if ((await shallowCommits()).contains(head)) {
      throw const GitObjectException(
        'Commit terakhir adalah batas clone dangkal. Ambil riwayat penuh '
        'dulu sebelum membatalkan commit.',
      );
    }
    final parent = commit.parent;
    await _updateCurrentRef(parent);
    final tree = parent == null
        ? <String, _GitFileEntry>{}
        : await _flattenEntries((await readCommit(parent)).tree);
    await _writeIndex(tree);
  }

  File get _stashRefLogFile => File('$gitPath/logs/refs/stash');

  /// Menyimpan semua perubahan (tracked, opsional untracked) ke stash lalu
  /// mengembalikan working tree + index ke HEAD.
  ///
  /// Format commit stash mengikuti Git asli (commit tree working tree dengan
  /// induk HEAD + commit index), sehingga `git stash list/apply` tetap membaca
  /// entri yang dibuat Ncode.
  Future<GitStashEntry> createStash({
    String? message,
    bool includeUntracked = false,
  }) async {
    if (await mergeState() != null) {
      throw const GitMergeConflictPending(
        'Selesaikan atau batalkan merge dulu sebelum stash.',
      );
    }
    final head = await headCommit();
    if (head == null) {
      throw const GitObjectException('Belum ada commit untuk di-stash');
    }
    final changes = await status();
    final hasTrackedChanges =
        changes.staged.isNotEmpty || changes.unstaged.isNotEmpty;
    if (!hasTrackedChanges &&
        (!includeUntracked || changes.untracked.isEmpty)) {
      throw const GitObjectException('Tidak ada perubahan untuk di-stash');
    }
    final headTree = await _flattenEntries((await readCommit(head)).tree);
    final index = await _indexEntries();
    final tracked = <String>{...headTree.keys, ...index.keys};
    final working = await _scanWorkingTree(
      writeObjects: true,
      trackedPaths: tracked,
      cachedEntries: index,
      hashUntracked: includeUntracked,
    );
    if (!includeUntracked) {
      working.removeWhere((path, _) => !tracked.contains(path));
    }
    final workingTree = await _writeTree(working);
    final indexTree = await _writeTree(index);

    final branch = await currentBranch();
    final user = await _readUser();
    final now = DateTime.now();
    final offset = _formatOffset(now.timeZoneOffset);
    final seconds = now.millisecondsSinceEpoch ~/ 1000;
    final headInfo = await readCommit(head);
    final subject = headInfo.message.split('\n').first;
    final headShort = head.length > 7 ? head.substring(0, 7) : head;
    final customMessage = message?.trim() ?? '';
    final reflogMessage = customMessage.isNotEmpty
        ? 'On $branch: $customMessage'
        : 'WIP on $branch: $headShort $subject';

    Future<String> writeStashCommit(
      String tree,
      List<String> parents,
      String commitMessage,
    ) async {
      final buffer = StringBuffer()..write('tree $tree\n');
      for (final parentHash in parents) {
        buffer.write('parent $parentHash\n');
      }
      buffer
        ..write('author ${user.name} <${user.email}> $seconds $offset\n')
        ..write('committer ${user.name} <${user.email}> $seconds $offset\n')
        ..write('\n')
        ..write(commitMessage)
        ..write('\n');
      return _writeObject('commit', utf8.encode(buffer.toString()));
    }

    final indexCommit = await writeStashCommit(
      indexTree,
      <String>[head],
      'index on $branch: $headShort $subject',
    );
    final stashCommit = await writeStashCommit(
      workingTree,
      <String>[head, indexCommit],
      reflogMessage,
    );

    final oldTip = await _readRef('refs/stash') ?? ('0' * 40);
    await _writeRef('refs/stash', stashCommit);
    await _appendStashRefLog(
      oldTip: oldTip,
      newTip: stashCommit,
      name: user.name,
      email: user.email,
      seconds: seconds,
      offset: offset,
      message: reflogMessage,
    );

    // Kembalikan working tree + index ke HEAD. Path yang tidak ada di HEAD
    // (file baru yang ikut di-stash) dihapus karena sudah tersimpan.
    for (final path in working.keys) {
      if (headTree.containsKey(path)) {
        continue;
      }
      await _deleteWorkingPath(path);
      await _removeEmptyParents(Directory('$rootPath/$path').parent);
    }
    await _checkoutTree(headTree, force: true);
    await _writeIndex(headTree);

    return GitStashEntry(
      index: 0,
      hash: stashCommit,
      branch: branch,
      message: reflogMessage,
      time: now,
    );
  }

  /// Daftar stash, indeks 0 paling baru (setara `git stash list`).
  Future<List<GitStashEntry>> stashList() async {
    final lines = await _readStashRefLogLines();
    final entries = <GitStashEntry>[];
    for (var i = lines.length - 1; i >= 0; i--) {
      final parsed = _parseStashRefLogLine(lines[i]);
      if (parsed == null) {
        continue;
      }
      final branchMatch =
          RegExp(r'^(?:WIP on|On) ([^:]+):').firstMatch(parsed.message);
      entries.add(
        GitStashEntry(
          index: entries.length,
          hash: parsed.newHash,
          branch: branchMatch?.group(1)?.trim() ?? '',
          message: parsed.message,
          time: parsed.time,
        ),
      );
    }
    return entries;
  }

  /// Menerapkan perubahan dari stash ke working tree tanpa menghapus entrinya.
  ///
  /// Perubahan dihitung relatif terhadap induk stash (HEAD saat stash dibuat),
  /// lalu digabung hanya bila file di HEAD sekarang belum berubah sejak itu.
  Future<void> applyStash(int index) async {
    if (await mergeState() != null) {
      throw const GitMergeConflictPending(
        'Selesaikan atau batalkan merge dulu sebelum menerapkan stash.',
      );
    }
    final entries = await stashList();
    if (index < 0 || index >= entries.length) {
      throw GitObjectException(
        'Stash tidak ditemukan: {index}',
        <String, Object?>{'index': index},
      );
    }
    final commit = await readCommit(entries[index].hash);
    final stashTree = await _flattenEntries(commit.tree);
    final changes = await status();
    final untrackedOverlap = changes.untracked.any(
      (entry) => stashTree.containsKey(entry.path),
    );
    if (changes.staged.isNotEmpty ||
        changes.unstaged.isNotEmpty ||
        untrackedOverlap) {
      throw const GitWorkingTreeDirty(
        'Working tree belum bersih. Commit atau stash perubahan dulu sebelum '
        'menerapkan stash.',
      );
    }
    final currentIndex = await _indexEntries();
    final head = await headCommit();
    final currentTree = head == null
        ? <String, _GitFileEntry>{}
        : await _flattenEntries((await readCommit(head)).tree);
    final baseTree = commit.parents.isNotEmpty &&
            await hasObject(commit.parents.first)
        ? await _flattenEntries((await readCommit(commit.parents.first)).tree)
        : <String, _GitFileEntry>{};
    final stashIndexTree =
        commit.parents.length >= 2 && await hasObject(commit.parents[1])
            ? await _flattenEntries((await readCommit(commit.parents[1])).tree)
            : <String, _GitFileEntry>{};

    bool same(_GitFileEntry? a, _GitFileEntry? b) {
      if (a == null || b == null) {
        return a == null && b == null;
      }
      return a.sameAs(b);
    }

    // Validasi dulu sebelum menulis apa pun ke working tree/index.
    final pathsToTouch = <String>{
      for (final path in <String>{...stashTree.keys, ...baseTree.keys})
        if (!same(stashTree[path], baseTree[path])) path,
      for (final path in <String>{...stashIndexTree.keys, ...baseTree.keys})
        if (!same(stashIndexTree[path], baseTree[path])) path,
    };
    final conflicts = <String>[];
    for (final path in pathsToTouch) {
      final current = currentTree[path] ?? currentIndex[path];
      final base = baseTree[path];
      final workingChanged = !same(stashTree[path], base);
      final indexChanged = !same(stashIndexTree[path], base);
      if (workingChanged) {
        if (!same(current, stashTree[path]) && !same(current, base)) {
          conflicts.add(path);
        }
      } else if (indexChanged &&
          !same(current, stashIndexTree[path]) &&
          !same(current, base)) {
        conflicts.add(path);
      }
    }
    if (conflicts.isNotEmpty) {
      conflicts.sort();
      throw GitObjectException(
        'File "{path}" sudah berubah sejak stash dibuat. Commit atau buang '
        'perubahan itu dulu sebelum menerapkan stash.',
        <String, Object?>{'path': conflicts.first},
      );
    }

    final attributes = await _lfsAttributesForEntries(stashTree);
    final newIndex = Map<String, _GitFileEntry>.of(currentIndex);
    for (final path in pathsToTouch) {
      final current = currentTree[path] ?? currentIndex[path];
      final base = baseTree[path];
      final desiredWorking = stashTree[path];
      final desiredIndex = stashIndexTree[path];
      final workingChanged = !same(desiredWorking, base);
      final indexChanged = !same(desiredIndex, base);

      if (workingChanged) {
        if (same(current, desiredWorking)) {
          // Snapshot working tree sudah sama (misalnya sudah di-commit).
          continue;
        }
        if (desiredWorking == null) {
          await _deleteWorkingPath(path);
          await _removeEmptyParents(Directory('$rootPath/$path').parent);
        } else {
          await _writeWorkingEntry(
            path,
            desiredWorking,
            attributes: attributes,
          );
        }
        if (indexChanged) {
          if (desiredIndex == null) {
            newIndex.remove(path);
          } else {
            newIndex[path] = desiredIndex;
          }
        }
      } else if (indexChanged && !same(current, desiredIndex)) {
        if (desiredIndex == null) {
          newIndex.remove(path);
        } else {
          newIndex[path] = desiredIndex;
        }
      }
    }
    await _writeIndex(newIndex);
  }

  /// Menerapkan lalu menghapus satu entri stash.
  Future<void> popStash(int index) async {
    await applyStash(index);
    await dropStash(index);
  }

  /// Menghapus satu entri stash tanpa menerapkannya.
  Future<void> dropStash(int index) async {
    final lines = await _readStashRefLogLines();
    if (index < 0 || index >= lines.length) {
      throw GitObjectException(
        'Stash tidak ditemukan: {index}',
        <String, Object?>{'index': index},
      );
    }
    lines.removeAt(lines.length - 1 - index);
    if (lines.isEmpty) {
      await _deleteRef('refs/stash');
      final file = _stashRefLogFile;
      if (await file.exists()) {
        await file.delete();
      }
      return;
    }
    final tip = _parseStashRefLogLine(lines.last)!.newHash;
    await _writeRef('refs/stash', tip);
    await _stashRefLogFile.writeAsString('${lines.join('\n')}\n', flush: true);
  }

  /// Menghapus semua entri stash.
  Future<void> clearStashes() async {
    await _deleteRef('refs/stash');
    final file = _stashRefLogFile;
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<List<String>> _readStashRefLogLines() async {
    final file = _stashRefLogFile;
    if (!await file.exists()) {
      return <String>[];
    }
    final lines = await file.readAsLines();
    return lines.where((line) => _parseStashRefLogLine(line) != null).toList();
  }

  static ({String newHash, String message, DateTime time})?
      _parseStashRefLogLine(String line) {
    final tab = line.indexOf('\t');
    final meta = (tab < 0 ? line : line.substring(0, tab)).trim();
    final message = tab < 0 ? '' : line.substring(tab + 1);
    final tokens = meta.split(RegExp(r'\s+'));
    if (tokens.length < 4 || !_validHash(tokens[1])) {
      return null;
    }
    final seconds = int.tryParse(tokens[tokens.length - 2]);
    if (seconds == null) {
      return null;
    }
    return (
      newHash: tokens[1],
      message: message,
      time: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
    );
  }

  Future<void> _appendStashRefLog({
    required String oldTip,
    required String newTip,
    required String name,
    required String email,
    required int seconds,
    required String offset,
    required String message,
  }) async {
    final file = _stashRefLogFile;
    await file.parent.create(recursive: true);
    final line = '$oldTip $newTip $name <$email> $seconds $offset\t$message\n';
    await file.writeAsString(line, mode: FileMode.append, flush: true);
  }

  /// Riwayat commit terbaru, mengikuti rantai `parent`.
  Future<List<GitCommitInfo>> log({int limit = 50}) async {
    final commits = <GitCommitInfo>[];
    final shallow = await shallowCommits();
    var current = await headCommit();
    while (current != null && commits.length < limit) {
      if (!await hasObject(current)) {
        break;
      }
      final commit = await readCommit(current);
      final boundary = shallow.contains(current);
      commits.add(
        boundary
            ? GitCommitInfo(
                hash: commit.hash,
                tree: commit.tree,
                message: commit.message,
                author: commit.author,
                email: commit.email,
                time: commit.time,
              )
            : commit,
      );
      if (boundary) {
        break;
      }
      current = commit.parent;
    }
    return commits;
  }

  /// Riwayat semua branch/tag lokal (bukan hanya first-parent HEAD) untuk
  /// digambar sebagai grafik. Diurutkan dari commit terbaru.
  Future<List<GitCommitInfo>> logGraph({int limit = 80}) async {
    final shallow = await shallowCommits();
    final seen = <String>{};
    final queue = <GitCommitInfo>[];

    Future<void> addRoot(String? hash) async {
      if (hash == null || !_validHash(hash) || !seen.add(hash)) {
        return;
      }
      if (!await hasObject(hash)) {
        return;
      }
      final object = await readRawObject(hash);
      if (object.type == 'tag') {
        final target = _headerValue(object.data, 'object ');
        if (target != null && _validHash(target)) {
          await addRoot(target);
        }
        return;
      }
      if (object.type != 'commit') {
        return;
      }
      queue.add(await readCommit(hash));
    }

    await addRoot(await headCommit());
    for (final ref in await refsUnder('refs/heads/')) {
      await addRoot(await refHash(ref));
    }
    for (final ref in await refsUnder('refs/tags/')) {
      await addRoot(await refHash(ref));
    }

    final result = <GitCommitInfo>[];
    while (queue.isNotEmpty && result.length < limit) {
      queue.sort((a, b) => b.time.compareTo(a.time));
      final commit = queue.removeAt(0);
      result.add(commit);
      if (shallow.contains(commit.hash)) {
        continue;
      }
      for (final parent in commit.parents) {
        await addRoot(parent);
      }
    }
    return result;
  }

  /// Commit yang mengubah [path], terbaru lebih dulu.
  Future<List<GitCommitInfo>> fileHistory(
    String path, {
    int limit = 50,
  }) async {
    final commits = <GitCommitInfo>[];
    final shallow = await shallowCommits();
    var current = await headCommit();
    while (current != null && commits.length < limit) {
      if (!await hasObject(current)) {
        break;
      }
      final commit = await readCommit(current);
      final boundary = shallow.contains(current);
      final parent = boundary ? null : commit.parent;
      final tree = await _flattenEntries(commit.tree);
      final parentTree = parent == null || !await hasObject(parent)
          ? <String, _GitFileEntry>{}
          : await _flattenEntries((await readCommit(parent)).tree);
      final nowEntry = tree[path];
      final previousEntry = parentTree[path];
      if (nowEntry?.hash != previousEntry?.hash ||
          nowEntry?.mode != previousEntry?.mode) {
        commits.add(
          boundary
              ? GitCommitInfo(
                  hash: commit.hash,
                  tree: commit.tree,
                  message: commit.message,
                  author: commit.author,
                  email: commit.email,
                  time: commit.time,
                )
              : commit,
        );
      }
      if (boundary) {
        break;
      }
      current = parent;
    }
    return commits;
  }

  Future<GitCommitInfo> readCommit(String hash) async {
    final object = await _readObject(hash);
    if (object.type != 'commit') {
      throw GitObjectException(
        'Objek {hash} bukan commit',
        <String, Object?>{'hash': hash},
      );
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
    final parents = <String>[];
    var author = '';
    String email = '';
    var time = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    for (final line in const LineSplitter().convert(header)) {
      if (line.startsWith('tree ')) {
        tree = line.substring(5).trim();
      } else if (line.startsWith('parent ')) {
        final value = line.substring(7).trim();
        if (_validHash(value)) {
          parent ??= value;
          parents.add(value);
        }
      } else if (line.startsWith('author ')) {
        final parsed = _parseIdentity(line.substring(7));
        author = parsed.$1;
        email = parsed.$2;
        time = parsed.$3;
      }
    }
    if (tree == null) {
      throw GitObjectException(
        'Commit {hash} tidak punya tree',
        <String, Object?>{'hash': hash},
      );
    }
    return GitCommitInfo(
      hash: hash,
      tree: tree,
      message: message,
      author: author,
      email: email,
      time: time,
      parent: parent,
      parents: List<String>.unmodifiable(parents),
    );
  }

  /// Semua file (rekursif) pada sebuah tree, path relatif → hash blob.
  Future<Map<String, String>> flattenTree(String tree) async {
    return _hashesOf(await _flattenEntries(tree));
  }

  Future<Map<String, _GitFileEntry>> _flattenEntries(String tree) async {
    final files = <String, _GitFileEntry>{};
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

  /// Aturan `.gitattributes` dari working tree.
  ///
  /// Folder yang diabaikan `.gitignore` dilewati supaya status di proyek besar
  /// tidak memindai `build`/cache yang tidak pernah di-commit. Folder yang
  /// memuat [trackedPaths] tetap ditelusuri agar atribut untuk file yang sudah
  /// dilacak (termasuk yang di-force-add) tidak hilang.
  Future<GitLfsAttributes> lfsAttributesForWorkingTree({
    Set<String> trackedPaths = const <String>{},
  }) async {
    final files = <String, String>{};
    final root = Directory(rootPath);
    if (!await root.exists()) {
      return const GitLfsAttributes.empty();
    }
    var rootMatcher = const GitIgnoreMatcher.empty();
    final exclude = File('$gitPath/info/exclude');
    if (await exclude.exists()) {
      rootMatcher = rootMatcher.extend('', await exclude.readAsString());
    }
    final rootIgnore = File('$rootPath/.gitignore');
    if (await rootIgnore.exists()) {
      rootMatcher = rootMatcher.extend('', await rootIgnore.readAsString());
    }
    final trackedDirectories = _trackedDirectories(trackedPaths);

    Future<void> walk(
      Directory directory,
      String prefix,
      GitIgnoreMatcher matcher,
    ) async {
      List<FileSystemEntity> children;
      try {
        children = await directory.list(followLinks: false).toList();
      } catch (_) {
        // Folder tanpa izin baca tidak boleh menggagalkan seluruh status.
        return;
      }
      for (final entity in children) {
        final name = _baseName(entity.path);
        if (name.isEmpty || name == '.git' || kGitIgnoredNames.contains(name)) {
          continue;
        }
        final relativePath = '$prefix$name';
        final isDirectory = entity is Directory;
        final trackedHere = trackedPaths.contains(relativePath);
        final containsTracked =
            isDirectory && trackedDirectories.contains(relativePath);
        final ignored = matcher.isIgnored(
          relativePath,
          isDirectory: isDirectory,
        );
        if (ignored && !trackedHere && !containsTracked) {
          continue;
        }
        if (isDirectory) {
          var childMatcher = matcher;
          if (!ignored) {
            final ignoreFile = File('${entity.path}/.gitignore');
            if (await ignoreFile.exists()) {
              childMatcher = childMatcher.extend(
                relativePath,
                await ignoreFile.readAsString(),
              );
            }
          }
          await walk(entity, '$relativePath/', childMatcher);
        } else if (entity is File && name == '.gitattributes') {
          try {
            if (await entity.length() <= 2 * 1024 * 1024) {
              files[relativePath] = await entity.readAsString();
            }
          } catch (_) {
            // File atribut tidak terbaca dilewati; file lain tetap diproses.
          }
        }
      }
    }

    await walk(root, '', rootMatcher);
    return GitLfsAttributes.fromFiles(files);
  }

  /// Aturan `.gitattributes` yang tersimpan pada tree sebuah commit.
  Future<GitLfsAttributes> lfsAttributesForCommit(String commitHash) async {
    final commit = await readCommit(commitHash);
    final entries = await _flattenEntries(commit.tree);
    return _lfsAttributesForEntries(entries);
  }

  /// Semua objek Git LFS yang dirujuk tree sebuah commit.
  Future<List<GitLfsObjectRef>> lfsObjectsInCommit(String commitHash) async {
    final commit = await readCommit(commitHash);
    return _lfsRefsInTree(commit.tree);
  }

  /// Objek LFS yang dirujuk file tertentu di index/commit terakhir.
  Future<List<GitLfsObjectRef>> lfsObjectsForPaths(
    Iterable<String> paths,
  ) async {
    final head = await _headEntries();
    final index = await _indexEntries();
    var attributes = await lfsAttributesForWorkingTree(
      trackedPaths: paths.toSet(),
    );
    if (attributes.isEmpty) {
      attributes = await _lfsAttributesForEntries(
        <String, _GitFileEntry>{...head, ...index},
      );
    }
    final refs = <String, GitLfsObjectRef>{};
    for (final path in paths) {
      final entry = index[path] ?? head[path];
      if (entry == null || entry.mode == '120000') {
        continue;
      }
      if (!attributes.isLfsPath(path)) {
        continue;
      }
      final bytes = (await _readObject(entry.hash)).data;
      final pointer = parseGitLfsPointerBytes(bytes);
      if (pointer != null && isValidGitLfsDigest(pointer.digest)) {
        refs.putIfAbsent(
          pointer.digest,
          () => GitLfsObjectRef(
            digest: pointer.digest,
            size: pointer.size,
          ),
        );
      }
    }
    return refs.values.toList()..sort((a, b) => a.digest.compareTo(b.digest));
  }

  /// Objek LFS yang dirujuk commit/tag di [roots], melewati objek [exclude].
  ///
  /// Dipakai push untuk mengunggah hanya objek LFS dari riwayat yang belum
  /// dikenal remote.
  Future<List<GitLfsObjectRef>> lfsObjectsInObjects(
    Iterable<String> roots, {
    Set<String> exclude = const <String>{},
  }) async {
    final refs = <String, GitLfsObjectRef>{};
    final visited = <String>{};
    final processedTrees = <String>{};
    final shallow = await shallowCommits();
    final stack = <String>[...roots];

    Future<void> collectTree(String treeHash) async {
      if (!processedTrees.add(treeHash)) {
        return;
      }
      if (!await hasObject(treeHash)) {
        return;
      }
      final entries = await _flattenEntries(treeHash);
      final attributes = await _lfsAttributesForEntries(entries);
      if (attributes.isEmpty) {
        return;
      }
      for (final entry in entries.entries) {
        if (entry.value.mode == '120000' || !attributes.isLfsPath(entry.key)) {
          continue;
        }
        final bytes = (await _readObject(entry.value.hash)).data;
        final pointer = parseGitLfsPointerBytes(bytes);
        if (pointer != null && isValidGitLfsDigest(pointer.digest)) {
          refs.putIfAbsent(
            pointer.digest,
            () => GitLfsObjectRef(
              digest: pointer.digest,
              size: pointer.size,
            ),
          );
        }
      }
    }

    while (stack.isNotEmpty) {
      final hash = stack.removeLast();
      if (exclude.contains(hash) ||
          !visited.add(hash) ||
          !await hasObject(hash)) {
        continue;
      }
      final object = await readRawObject(hash);
      if (object.type == 'tag') {
        final target = _headerValue(object.data, 'object ');
        if (target != null && _validHash(target)) {
          stack.add(target);
        }
        continue;
      }
      if (object.type == 'tree') {
        await collectTree(hash);
        continue;
      }
      if (object.type != 'commit') {
        continue;
      }
      final tree = _headerValue(object.data, 'tree ');
      if (tree != null && _validHash(tree)) {
        await collectTree(tree);
      }
      if (shallow.contains(hash)) {
        continue;
      }
      for (final parent in _commitParents(object.data)) {
        if (_validHash(parent)) {
          stack.add(parent);
        }
      }
    }
    return refs.values.toList()..sort((a, b) => a.digest.compareTo(b.digest));
  }

  /// Mengganti file pointer LFS di working tree dengan isi asli yang sudah
  /// tersedia di penyimpanan objek LFS.
  ///
  /// File yang sudah berisi isi asli (atau diedit pengguna) tidak ditimpa.
  /// Mengembalikan jumlah file yang dipulihkan.
  Future<int> restoreLfsObjects({Iterable<String>? paths}) async {
    final head = await _headEntries();
    if (head.isEmpty) {
      return 0;
    }
    final candidates = paths == null ? head.keys.toList() : paths.toList();
    var attributes = await lfsAttributesForWorkingTree(
      trackedPaths: candidates.toSet(),
    );
    if (attributes.isEmpty) {
      attributes = await _lfsAttributesForEntries(head);
    }
    var restored = 0;
    for (final path in candidates) {
      if (!attributes.isLfsPath(path)) {
        continue;
      }
      final entry = head[path];
      if (entry == null || entry.mode == '120000') {
        continue;
      }
      final blob = (await _readObject(entry.hash)).data;
      final pointer = parseGitLfsPointerBytes(blob);
      if (pointer == null || !isValidGitLfsDigest(pointer.digest)) {
        continue;
      }
      final ref = GitLfsObjectRef(
        digest: pointer.digest,
        size: pointer.size,
      );
      if (await lfsStore.readValid(ref) == null) {
        continue;
      }
      final fullPath = '$rootPath/$path';
      final type = await FileSystemEntity.type(fullPath, followLinks: false);
      if (type == FileSystemEntityType.directory ||
          type == FileSystemEntityType.link) {
        continue;
      }
      if (type == FileSystemEntityType.file) {
        final currentBytes = await File(fullPath).readAsBytes();
        final currentPointer = parseGitLfsPointerBytes(currentBytes);
        if (currentPointer == null || currentPointer.digest != pointer.digest) {
          // Bukan pointer yang sama: jangan menimpa editan pengguna.
          continue;
        }
      }
      await _writeWorkingEntry(path, entry, attributes: attributes);
      restored++;
    }
    return restored;
  }

  /// Path yang dilacak Git LFS di commit terakhir (untuk daftar kunci).
  Future<List<String>> lfsTrackedPaths() async {
    final head = await _headEntries();
    if (head.isEmpty) {
      return const <String>[];
    }
    final attributes = await _lfsAttributesForEntries(head);
    if (attributes.isEmpty) {
      return const <String>[];
    }
    final paths = <String>[];
    for (final entry in head.entries) {
      if (entry.value.mode == '120000' || !attributes.isLfsPath(entry.key)) {
        continue;
      }
      final bytes = (await _readObject(entry.value.hash)).data;
      if (parseGitLfsPointerBytes(bytes) != null) {
        paths.add(entry.key);
      }
    }
    return paths..sort();
  }

  /// Menghapus objek LFS lokal yang tidak lagi dirujuk ref mana pun atau
  /// staging area (setara `git lfs prune`).
  Future<GitLfsPruneResult> pruneLfsObjects() async {
    final roots = <String>{};
    for (final ref in await refsUnder('refs/')) {
      final hash = await refHash(ref);
      if (hash != null) {
        roots.add(hash);
      }
    }
    final keep = <String>{};
    if (roots.isNotEmpty) {
      for (final ref in await lfsObjectsInObjects(roots)) {
        keep.add(ref.digest);
      }
    }
    final indexPaths = (await _indexEntries()).keys.toList();
    if (indexPaths.isNotEmpty) {
      for (final ref in await lfsObjectsForPaths(indexPaths)) {
        keep.add(ref.digest);
      }
    }

    final objectsDir = Directory('$gitPath/lfs/objects');
    if (!await objectsDir.exists()) {
      return GitLfsPruneResult(
        removed: 0,
        bytesFreed: 0,
        kept: keep.length,
      );
    }
    final basePath = objectsDir.absolute.path;
    var removed = 0;
    var bytesFreed = 0;
    final directories = <Directory>[];
    await for (final entity in objectsDir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is Directory) {
        directories.add(entity);
        continue;
      }
      if (entity is! File) {
        continue;
      }
      final absolute = entity.absolute.path;
      final relative =
          absolute.substring(basePath.length + 1).replaceAll('\\', '/');
      final parts = relative.split('/');
      if (parts.length < 3) {
        continue;
      }
      // Layout: objects/aa/bb/<digest lengkap>.
      final digest = parts.sublist(2).join();
      if (!isValidGitLfsDigest(digest) || keep.contains(digest)) {
        continue;
      }
      final size = await entity.length();
      await entity.delete();
      removed++;
      bytesFreed += size;
    }
    // Hapus folder kosong dari yang paling dalam.
    directories.sort((a, b) => b.path.length.compareTo(a.path.length));
    for (final directory in directories) {
      try {
        if (await directory.exists() && await directory.list().isEmpty) {
          await directory.delete();
        }
      } catch (_) {
        // Folder yang masih dipakai atau gagal dihapus dibiarkan.
      }
    }
    return GitLfsPruneResult(
      removed: removed,
      bytesFreed: bytesFreed,
      kept: keep.length,
    );
  }

  Future<List<GitLfsObjectRef>> _lfsRefsInTree(String tree) async {
    final entries = await _flattenEntries(tree);
    final attributes = await _lfsAttributesForEntries(entries);
    if (attributes.isEmpty) {
      return const <GitLfsObjectRef>[];
    }
    final refs = <String, GitLfsObjectRef>{};
    for (final entry in entries.entries) {
      if (entry.value.mode == '120000' || !attributes.isLfsPath(entry.key)) {
        continue;
      }
      final bytes = (await _readObject(entry.value.hash)).data;
      final pointer = parseGitLfsPointerBytes(bytes);
      if (pointer != null && isValidGitLfsDigest(pointer.digest)) {
        refs.putIfAbsent(
          pointer.digest,
          () => GitLfsObjectRef(
            digest: pointer.digest,
            size: pointer.size,
          ),
        );
      }
    }
    return refs.values.toList()..sort((a, b) => a.digest.compareTo(b.digest));
  }

  Future<GitLfsAttributes> _lfsAttributesForEntries(
    Map<String, _GitFileEntry> entries,
  ) async {
    final files = <String, String>{};
    for (final entry in entries.entries) {
      if (_baseName(entry.key) != '.gitattributes' ||
          entry.value.mode == '120000') {
        continue;
      }
      try {
        final bytes = (await _readObject(entry.value.hash)).data;
        if (bytes.length <= 2 * 1024 * 1024) {
          files[entry.key] = utf8.decode(bytes, allowMalformed: true);
        }
      } catch (_) {
        // Atribut rusak dilewati; operasi utama tetap berjalan.
      }
    }
    return GitLfsAttributes.fromFiles(files);
  }

  Future<Uint8List> _lfsCleanBytes(
    String path,
    List<int> bytes, {
    required GitLfsAttributes attributes,
    required bool writeObject,
  }) async {
    if (!attributes.isLfsPath(path)) {
      return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    }
    if (parseGitLfsPointerBytes(bytes) != null) {
      return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    }
    final digest = sha256.convert(bytes).toString();
    final pointerBytes = Uint8List.fromList(
      utf8.encode(buildGitLfsPointerText(digest, bytes.length)),
    );
    if (writeObject) {
      await lfsStore.writeRaw(digest, bytes);
    }
    return pointerBytes;
  }

  /// Perubahan yang dibawa sebuah commit dibanding induknya.
  Future<List<GitChange>> changesInCommit(String commitHash) async {
    final commit = await readCommit(commitHash);
    final shallow = await shallowCommits();
    final parent = shallow.contains(commitHash) ? null : commit.parent;
    final current = await _flattenEntries(commit.tree);
    final parentTree = parent == null || !await hasObject(parent)
        ? <String, _GitFileEntry>{}
        : await _flattenEntries((await readCommit(parent)).tree);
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

  /// Branch yang diketahui dari remote (ref tracking `refs/remotes/<remote>/…`).
  ///
  /// Map berisi nama branch → hash commit, terurut berdasarkan nama. Branch
  /// remote belum membuat branch lokal sampai [checkoutRemoteBranch] dipanggil.
  Future<Map<String, String>> remoteBranches({String remote = 'origin'}) async {
    if (!RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(remote)) {
      return const <String, String>{};
    }
    final prefix = 'refs/remotes/$remote/';
    final result = <String, String>{};
    for (final ref in await refsUnder(prefix)) {
      final name = ref.substring(prefix.length);
      if (name.isEmpty || name == 'HEAD') {
        continue;
      }
      final hash = await _readRef(ref);
      if (hash != null) {
        result[name] = hash;
      }
    }
    return result;
  }

  /// Daftar tag lokal, terurut berdasarkan nama.
  Future<List<GitTagInfo>> tags() async {
    final refs = await refsUnder('refs/tags/');
    final result = <GitTagInfo>[];
    for (final ref in refs) {
      final name = ref.substring('refs/tags/'.length);
      if (name.isEmpty) {
        continue;
      }
      final objectHash = await _readRef(ref);
      if (objectHash == null) {
        continue;
      }
      final resolved = await _resolveTagTarget(objectHash);
      if (resolved == null) {
        continue;
      }
      result.add(
        GitTagInfo(
          name: name,
          targetHash: resolved.$1,
          objectHash: objectHash,
          isAnnotated: resolved.$2,
          message: resolved.$3,
        ),
      );
    }
    result.sort((a, b) => a.name.compareTo(b.name));
    return result;
  }

  /// Membuat tag ringan (tanpa [message]) atau tag beranotasi.
  ///
  /// [targetHash] kosong berarti commit terakhir pada branch aktif.
  Future<GitTagInfo> createTag(
    String name, {
    String? targetHash,
    String? message,
  }) async {
    final error = tagNameError(name);
    if (error != null) {
      throw GitObjectException(error);
    }
    final cleanName = name.trim();
    final existing = await tags();
    if (existing.any((tag) => tag.name == cleanName)) {
      throw GitObjectException(
        'Tag "{name}" sudah ada',
        <String, Object?>{'name': cleanName},
      );
    }
    final target = targetHash?.trim().isNotEmpty == true
        ? targetHash!.trim()
        : await headCommit();
    if (target == null || !_validHash(target)) {
      throw const GitObjectException('Belum ada commit untuk diberi tag');
    }
    final targetObject = await _readObject(target);
    if (targetObject.type != 'commit') {
      throw const GitObjectException('Tag hanya bisa dibuat pada commit');
    }

    final cleanMessage = message?.trim() ?? '';
    var objectHash = target;
    if (cleanMessage.isNotEmpty) {
      final user = await _readUser();
      final now = DateTime.now();
      final seconds = now.millisecondsSinceEpoch ~/ 1000;
      final buffer = StringBuffer()
        ..write('object $target\n')
        ..write('type commit\n')
        ..write('tag $cleanName\n')
        ..write(
          'tagger ${user.name} <${user.email}> $seconds '
          '${_formatOffset(now.timeZoneOffset)}\n',
        )
        ..write('\n')
        ..write(cleanMessage)
        ..write('\n');
      objectHash = await _writeObject('tag', utf8.encode(buffer.toString()));
    }
    await _writeRef('refs/tags/$cleanName', objectHash);
    return GitTagInfo(
      name: cleanName,
      targetHash: target,
      objectHash: objectHash,
      isAnnotated: cleanMessage.isNotEmpty,
      message: cleanMessage,
    );
  }

  /// Menghapus tag lokal.
  Future<void> deleteTag(String name) async {
    final cleanName = name.trim();
    final ref = 'refs/tags/$cleanName';
    if (cleanName.isEmpty || await _readRef(ref) == null) {
      throw GitObjectException(
        'Tag "{name}" tidak ditemukan',
        <String, Object?>{'name': cleanName},
      );
    }
    await _deleteRef(ref);
  }

  /// Menelusuri tag beranotasi sampai objek targetnya.
  ///
  /// Mengembalikan `(hash target, beranotasi, pesan)` atau `null` kalau objek
  /// tidak bisa dibaca.
  Future<(String, bool, String)?> _resolveTagTarget(String hash) async {
    var current = hash;
    var annotated = false;
    var message = '';
    for (var depth = 0; depth < 8; depth++) {
      _GitObject object;
      try {
        object = await _readObject(current);
      } on GitObjectException {
        return null;
      }
      if (object.type != 'tag') {
        return (current, annotated, message);
      }
      annotated = true;
      final text = utf8.decode(object.data, allowMalformed: true);
      final separator = text.indexOf('\n\n');
      final header = separator < 0 ? text : text.substring(0, separator);
      if (separator >= 0) {
        message = text.substring(separator + 2).trimRight();
      }
      String? next;
      for (final line in const LineSplitter().convert(header)) {
        if (line.startsWith('object ')) {
          next = line.substring(7).trim();
        }
      }
      if (next == null || !_validHash(next)) {
        return null;
      }
      current = next;
    }
    return null;
  }

  /// Membuat branch lokal dari remote tracking lalu pindah ke sana.
  ///
  /// Kalau branch lokal dengan nama sama sudah ada, branch itu yang dipindah
  /// (tanpa menimpa commit lokal). Working tree harus aman untuk checkout.
  Future<void> checkoutRemoteBranch(
    String name, {
    String remote = 'origin',
  }) async {
    final error = branchNameError(name);
    if (error != null) {
      throw GitObjectException(error);
    }
    final existing = await branches();
    if (existing.any((branch) => branch.name == name)) {
      await switchBranch(name);
      return;
    }
    final ref = 'refs/remotes/$remote/$name';
    final hash = await _readRef(ref);
    if (hash == null) {
      throw GitObjectException(
        'Branch remote "{name}" tidak ditemukan',
        <String, Object?>{'name': name},
      );
    }
    final tree = await _flattenEntries((await readCommit(hash)).tree);
    await _ensureCheckoutSafe(tree);
    await _checkoutTree(tree);
    await _writeRef('refs/heads/$name', hash);
    await File('$gitPath/HEAD').writeAsString('ref: refs/heads/$name\n');
    await _writeIndex(tree);
  }

  /// Membuat branch baru dari commit terakhir.
  Future<void> createBranch(String name, {bool checkout = false}) async {
    final error = branchNameError(name);
    if (error != null) {
      throw GitObjectException(error);
    }
    final existing = await branches();
    if (existing.any((branch) => branch.name == name)) {
      throw GitObjectException(
        'Branch "{name}" sudah ada',
        <String, Object?>{'name': name},
      );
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
      throw GitObjectException(
        'Branch "{name}" tidak ditemukan',
        <String, Object?>{'name': name},
      );
    }
    final hash = target.first.hash;
    final tree = hash == null
        ? <String, _GitFileEntry>{}
        : await _flattenEntries((await readCommit(hash)).tree);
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
      throw GitObjectException(
        'Branch "{name}" tidak ditemukan',
        <String, Object?>{'name': name},
      );
    }
    final tip = target.first.hash;
    if (!force && tip != null) {
      final head = await headCommit();
      if (head == null || !await _isAncestor(tip, head)) {
        throw GitBranchNotMerged(
          'Branch "{name}" punya commit yang belum digabung',
          <String, Object?>{'name': name},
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
    final tree = await _flattenEntries(commit.tree);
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
    final entry = (await _headEntries())[path];
    if (entry == null) {
      return;
    }
    final attributes = await lfsAttributesForWorkingTree(
      trackedPaths: <String>{path},
    );
    await _writeWorkingEntry(path, entry, attributes: attributes);
  }

  /// Apakah [ancestor] reachable dari [descendant] lewat rantai parentcommit.
  ///
  /// Semua parent commit diperiksa (termasuk merge commit dari remote).
  Future<bool> isAncestor(String ancestor, String descendant) {
    return _isAncestor(ancestor, descendant);
  }

  /// Status merge yang tertunda, atau `null` kalau tidak ada.
  Future<GitMergeState?> mergeState() async {
    final file = File('$gitPath/NCODE_MERGE.json');
    if (!await file.exists()) {
      return null;
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, Object?>) {
        throw const FormatException('bukan objek JSON');
      }
      return GitMergeState.fromJson(decoded);
    } catch (error) {
      throw const GitObjectException('Status merge Git rusak');
    }
  }

  /// Daftar parent sebuah commit, urut sesuai yang tertulis di objek commit.
  ///
  /// Commit di batas clone dangkal dianggap tidak punya parent untuk
  /// traversal; isi objek commit aslinya tetap utuh dan bisa dibaca lewat
  /// [readRawObject].
  Future<List<String>> commitParents(String hash) async {
    final object = await _readObject(hash);
    if (object.type != 'commit') {
      throw GitObjectException(
        'Objek {hash} bukan commit',
        <String, Object?>{'hash': hash},
      );
    }
    if ((await shallowCommits()).contains(hash)) {
      return const <String>[];
    }
    return _commitParents(object.data);
  }

  /// Menggabungkan [otherHash] ke branch aktif dengan merge tiga arah.
  ///
  /// Bila tidak ada konflik, merge commit langsung dibuat. Bila ada konflik,
  /// file konflik ditulis dengan penanda `<<<<<<<`/`=======`/`>>>>>>>`, status
  /// merge disimpan supaya bisa dilanjutkan lewat [commitStaged] atau
  /// dibatalkan lewat [abortMerge].
  Future<GitMergeResult> merge(
    String otherHash, {
    String? message,
    String otherLabel = 'remote',
  }) async {
    if (await mergeState() != null) {
      throw const GitMergeConflictPending(
        'Masih ada merge yang belum diselesaikan. Selesaikan konflik lalu '
        'commit, atau batalkan merge dulu.',
      );
    }
    if (!_validHash(otherHash)) {
      throw GitObjectException(
        'Hash tidak valid: {hash}',
        <String, Object?>{'hash': otherHash},
      );
    }
    final head = await headCommit();
    if (head == null) {
      throw const GitObjectException('Belum ada commit untuk digabung');
    }
    if (head == otherHash || await _isAncestor(otherHash, head)) {
      return GitMergeResult(
        alreadyUpToDate: true,
        fastForwarded: false,
        merged: false,
        conflicted: false,
        commitHash: head,
      );
    }
    final otherCommit = await readCommit(otherHash);
    if (await _isAncestor(head, otherHash)) {
      await fastForwardTo(otherHash);
      return GitMergeResult(
        alreadyUpToDate: false,
        fastForwarded: true,
        merged: false,
        conflicted: false,
        commitHash: otherHash,
      );
    }

    final baseHash = await _mergeBase(head, otherHash);
    final baseEntries = baseHash == null
        ? <String, _GitFileEntry>{}
        : await _flattenEntries((await readCommit(baseHash)).tree);
    final localEntries = await _flattenEntries((await readCommit(head)).tree);
    final otherEntries = await _flattenEntries(otherCommit.tree);
    final label = otherLabel.trim().isEmpty
        ? otherCommit.shortHash
        : _singleLineLabel(otherLabel.trim());
    final branch = await currentBranch();
    final cleanMessage = message?.trim().isNotEmpty == true
        ? message!.trim()
        : "Merge branch '$label' into $branch";

    final merged = <String, _GitFileEntry>{};
    final localAttributes = await _lfsAttributesForEntries(localEntries);
    final otherAttributes = await _lfsAttributesForEntries(otherEntries);
    final conflictPaths = <String>[];
    final conflictWrites = <String, Uint8List>{};
    final conflictModes = <String, String>{};
    final checkTarget = <String, _GitFileEntry>{};
    final paths = <String>{
      ...baseEntries.keys,
      ...localEntries.keys,
      ...otherEntries.keys,
    }.toList()
      ..sort();

    bool sameEntry(_GitFileEntry? a, _GitFileEntry? b) {
      if (a == null && b == null) {
        return true;
      }
      return a != null && b != null && a.sameAs(b);
    }

    for (final path in paths) {
      final base = baseEntries[path];
      final localEntry = localEntries[path];
      final other = otherEntries[path];
      if (sameEntry(localEntry, other)) {
        if (localEntry != null) {
          merged[path] = localEntry;
        }
        continue;
      }
      if (sameEntry(localEntry, base)) {
        if (other != null) {
          merged[path] = other;
        }
        continue;
      }
      if (sameEntry(other, base)) {
        if (localEntry != null) {
          merged[path] = localEntry;
        }
        continue;
      }

      // Konflik: default mempertahankan entri lokal di index.
      if (localEntry != null) {
        merged[path] = localEntry;
        checkTarget[path] = localEntry;
      } else {
        checkTarget[path] = other!;
      }
      conflictPaths.add(path);
      final localBytes =
          localEntry == null ? null : (await _readObject(localEntry.hash)).data;
      final otherBytes =
          other == null ? null : (await _readObject(other.hash)).data;
      final baseBytes =
          base == null ? null : (await _readObject(base.hash)).data;
      final mode = _pickMergeMode(base, localEntry, other);

      if ((localEntry != null && localEntry.mode == '120000') ||
          (other != null && other.mode == '120000')) {
        final bytes = localBytes ?? otherBytes ?? Uint8List(0);
        conflictWrites[path] = bytes;
        conflictModes[path] = mode;
        continue;
      }
      if (localAttributes.isLfsPath(path) || otherAttributes.isLfsPath(path)) {
        // Pointer LFS bukan teks yang boleh digabung tiga arah. Pertahankan
        // pointer lokal dan tandai konflik supaya pengguna memilih versinya.
        conflictWrites[path] = localBytes ?? otherBytes ?? Uint8List(0);
        conflictModes[path] = mode;
        continue;
      }
      if (localEntry != null && other != null) {
        final localText = _decodeMergeText(localBytes!);
        final otherText = _decodeMergeText(otherBytes!);
        final baseText =
            base == null ? '' : _decodeMergeText(baseBytes ?? Uint8List(0));
        if (localText != null && otherText != null && baseText != null) {
          final textMerge = mergeTextThreeWay(
            base: baseText,
            local: localText,
            remote: otherText,
            localLabel: 'HEAD',
            remoteLabel: label,
          );
          final bytes = Uint8List.fromList(utf8.encode(textMerge.text));
          if (textMerge.conflicted) {
            conflictWrites[path] = bytes;
            conflictModes[path] = mode;
          } else {
            conflictPaths.remove(path);
            final hash = await _writeObject('blob', bytes);
            merged[path] = _GitFileEntry(hash: hash, mode: mode);
          }
        } else {
          // File biner / terlalu besar: pertahankan versi lokal, tandai konflik.
          conflictWrites[path] = localBytes;
          conflictModes[path] = mode;
        }
      } else if (localEntry != null && other == null) {
        // Remote menghapus, lokal mengubah: pertahankan file lokal.
        conflictWrites[path] = localBytes!;
        conflictModes[path] = mode;
      } else {
        // Lokal menghapus, remote mengubah: tulis versi remote untuk diperiksa.
        conflictWrites[path] = otherBytes ?? Uint8List(0);
        conflictModes[path] = mode;
      }
    }

    await _ensureCheckoutSafe(checkTarget.isEmpty && merged.isEmpty
        ? merged
        : <String, _GitFileEntry>{...merged, ...checkTarget});
    await _checkoutTree(merged);
    await _writeIndex(merged);
    final conflictAttributes = await lfsAttributesForWorkingTree(
      trackedPaths: conflictWrites.keys.toSet(),
    );
    for (final entry in conflictWrites.entries) {
      final hash = await _writeObject('blob', entry.value);
      await _writeWorkingEntry(
        entry.key,
        _GitFileEntry(
          hash: hash,
          mode: conflictModes[entry.key] ?? '100644',
        ),
        attributes: conflictAttributes,
      );
    }

    if (conflictPaths.isNotEmpty) {
      conflictPaths.sort();
      final state = GitMergeState(
        head: head,
        mergeHead: otherHash,
        base: baseHash,
        message: cleanMessage,
        otherLabel: label,
        conflicts: List<String>.unmodifiable(conflictPaths),
      );
      await _writeMergeState(state);
      return GitMergeResult(
        alreadyUpToDate: false,
        fastForwarded: false,
        merged: false,
        conflicted: true,
        conflicts: List<String>.unmodifiable(conflictPaths),
      );
    }

    final commitHash = await _writeMergeCommit(
      merged,
      <String>[head, otherHash],
      cleanMessage,
    );
    return GitMergeResult(
      alreadyUpToDate: false,
      fastForwarded: false,
      merged: true,
      conflicted: false,
      commitHash: commitHash,
    );
  }

  /// Membatalkan merge yang tertunda dan mengembalikan file ke commit terakhir.
  Future<void> abortMerge() async {
    final state = await mergeState();
    if (state == null) {
      throw const GitObjectException('Tidak ada merge yang sedang berjalan');
    }
    final headTree = await _headEntries();
    await _checkoutTree(headTree, force: true);
    for (final path in state.conflicts) {
      if (!headTree.containsKey(path)) {
        await _deleteWorkingPath(path);
        await _removeEmptyParents(Directory('$rootPath/$path').parent);
      }
    }
    await _writeIndex(headTree);
    await _deleteMergeState();
  }

  Future<String> _writeMergeCommit(
    Map<String, _GitFileEntry> tree,
    List<String> parents,
    String message,
  ) async {
    final rootTree = await _writeTree(tree);
    final user = await _readUser();
    final now = DateTime.now();
    final offset = _formatOffset(now.timeZoneOffset);
    final seconds = now.millisecondsSinceEpoch ~/ 1000;
    final buffer = StringBuffer()..write('tree $rootTree\n');
    for (final parent in parents) {
      buffer.write('parent $parent\n');
    }
    buffer
      ..write('author ${user.name} <${user.email}> $seconds $offset\n')
      ..write('committer ${user.name} <${user.email}> $seconds $offset\n')
      ..write('\n')
      ..write(message)
      ..write('\n');
    final hash = await _writeObject('commit', utf8.encode(buffer.toString()));
    await _writeHead(hash);
    await _writeIndex(tree);
    return hash;
  }

  Future<void> _writeMergeState(GitMergeState state) async {
    await File('$gitPath/NCODE_MERGE.json')
        .writeAsString(jsonEncode(state.toJson()), flush: true);
  }

  Future<void> _deleteMergeState() async {
    final file = File('$gitPath/NCODE_MERGE.json');
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<void> _clearConflictPath(String path) async {
    final state = await mergeState();
    if (state == null || !state.conflicts.contains(path)) {
      return;
    }
    await _writeMergeState(
      state.copyWith(
        conflicts: state.conflicts.where((item) => item != path).toList(),
      ),
    );
  }

  static String _singleLineLabel(String value) {
    return value.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  }

  static String _pickMergeMode(
    _GitFileEntry? base,
    _GitFileEntry? local,
    _GitFileEntry? other,
  ) {
    if (local == null) {
      return other?.mode ?? '100644';
    }
    if (other == null) {
      return local.mode;
    }
    if (local.mode == other.mode) {
      return local.mode;
    }
    if (base != null && local.mode == base.mode) {
      return other.mode;
    }
    if (base != null && other.mode == base.mode) {
      return local.mode;
    }
    return local.mode;
  }

  static String? _decodeMergeText(Uint8List bytes) {
    if (bytes.length > 2 * 1024 * 1024 || bytes.contains(0)) {
      return null;
    }
    try {
      return utf8.decode(bytes);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _mergeBase(String a, String b) async {
    final distA = await _ancestorDistances(a);
    final distB = await _ancestorDistances(b);
    String? best;
    var bestScore = 1 << 60;
    for (final entry in distA.entries) {
      final other = distB[entry.key];
      if (other == null) {
        continue;
      }
      final da = entry.value;
      final db = other;
      final maxDepth = da > db ? da : db;
      final score = maxDepth * 1000000 + da + db;
      if (score < bestScore) {
        bestScore = score;
        best = entry.key;
      }
    }
    return best;
  }

  Future<Map<String, int>> _ancestorDistances(String start) async {
    final distances = <String, int>{start: 0};
    final shallow = await shallowCommits();
    final queue = ListQueue<String>()..add(start);
    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      final distance = distances[current]!;
      if (shallow.contains(current) || !await hasObject(current)) {
        continue;
      }
      final object = await _readObject(current);
      if (object.type != 'commit') {
        continue;
      }
      for (final parent in _commitParents(object.data)) {
        if (!distances.containsKey(parent) && await hasObject(parent)) {
          distances[parent] = distance + 1;
          queue.add(parent);
        }
      }
    }
    return distances;
  }

  /// Memajukan branch aktif ke [hash] (fast-forward pull).
  ///
  /// Perubahan pada file terlacak dan file untracked yang akan tertimpa
  /// memblokir operasi; tab editor ditutup oleh pemanggil setelah berhasil.
  Future<void> fastForwardTo(String hash) async {
    final commit = await readCommit(hash);
    final tree = await _flattenEntries(commit.tree);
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
    final tree = await _flattenEntries(commit.tree);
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
      throw GitObjectException(
        'Nama remote tidak valid: {name}',
        <String, Object?>{'name': name},
      );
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
      throw GitObjectException(
        'Hash tidak valid: {hash}',
        <String, Object?>{'hash': hash},
      );
    }
    if (!ref.startsWith('refs/')) {
      throw GitObjectException(
        'Nama ref tidak valid: {ref}',
        <String, Object?>{'ref': ref},
      );
    }
    await _writeRef(ref, hash);
  }

  /// Menghapus ref (termasuk entri di `packed-refs`).
  Future<void> deleteRef(String ref) async {
    if (!ref.startsWith('refs/')) {
      throw GitObjectException(
        'Nama ref tidak valid: {ref}',
        <String, Object?>{'ref': ref},
      );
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

  /// Memeriksa nama tag dan mengembalikan pesan kesalahan, atau `null`.
  static String? tagNameError(String name) {
    final value = name.trim();
    if (value.isEmpty) {
      return 'Nama tag tidak boleh kosong';
    }
    final error = branchNameError(value);
    return error?.replaceAll('branch', 'tag');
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
    final shallow = await shallowCommits();
    final stack = <String>[descendant];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (current == ancestor) {
        return true;
      }
      if (!visited.add(current)) {
        continue;
      }
      if (shallow.contains(current) || !await hasObject(current)) {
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

  static String? _headerValue(Uint8List data, String prefix) {
    final separator = _indexOfDoubleNewline(data);
    final header = utf8.decode(
      separator < 0 ? data : Uint8List.sublistView(data, 0, separator),
      allowMalformed: true,
    );
    for (final line in const LineSplitter().convert(header)) {
      if (line.startsWith(prefix)) {
        return line.substring(prefix.length).trim();
      }
    }
    return null;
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
  /// File yang belum dilacak (termasuk yang diabaikan .gitignore) tidak boleh
  /// tertimpa file/folder dari tree tujuan.
  Future<void> _ensureCheckoutSafe(
    Map<String, _GitFileEntry> target,
  ) async {
    if (await mergeState() != null) {
      throw const GitMergeConflictPending(
        'Masih ada merge yang belum diselesaikan. Selesaikan konflik lalu '
        'commit, atau batalkan merge dulu.',
      );
    }
    final status = await this.status();
    final trackedChanges = status.entries.where((entry) => !entry.isUntracked);
    if (trackedChanges.isNotEmpty) {
      throw const GitWorkingTreeDirty(
        'Commit atau buang perubahan pada file yang dilacak dulu',
      );
    }
    final current = await _indexEntries();
    for (final entry in status.untracked) {
      for (final path in target.keys) {
        if (_pathsCollide(entry.path, path)) {
          throw GitWorkingTreeDirty(
            'File "{path}" belum dilacak dan akan tertimpa checkout',
            <String, Object?>{'path': entry.path},
          );
        }
      }
    }
    for (final path in target.keys) {
      if (current.containsKey(path)) {
        continue;
      }
      final fullPath = '$rootPath/$path';
      final type = await FileSystemEntity.type(fullPath, followLinks: false);
      if (type == FileSystemEntityType.file ||
          type == FileSystemEntityType.link) {
        throw GitWorkingTreeDirty(
          'File "{path}" belum dilacak dan akan tertimpa checkout',
          <String, Object?>{'path': path},
        );
      }
      if (type == FileSystemEntityType.directory) {
        await _ensureDirectoryHasNoUntracked(path, current);
      }
      var slash = path.indexOf('/');
      while (slash >= 0) {
        final ancestor = path.substring(0, slash);
        if (!current.containsKey(ancestor)) {
          final ancestorType = await FileSystemEntity.type(
            '$rootPath/$ancestor',
            followLinks: false,
          );
          if (ancestorType == FileSystemEntityType.file ||
              ancestorType == FileSystemEntityType.link) {
            throw GitWorkingTreeDirty(
              'File "{path}" belum dilacak dan menghalangi checkout',
              <String, Object?>{'path': ancestor},
            );
          }
        }
        slash = path.indexOf('/', slash + 1);
      }
    }
  }

  /// Memastikan folder yang akan diganti file dari checkout tidak berisi file
  /// lokal yang tidak dilacak. File yang terdaftar di index lama boleh hilang
  /// karena memang bagian dari transisi tree (mis. `a/b` → `a`).
  Future<void> _ensureDirectoryHasNoUntracked(
    String relativeDir,
    Map<String, _GitFileEntry> current,
  ) async {
    final directory = Directory('$rootPath/$relativeDir');
    if (!await directory.exists()) {
      return;
    }
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      final type = await FileSystemEntity.type(entity.path, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        continue;
      }
      final relative = entity.path
          .substring(rootPath.length)
          .replaceAll('\\', '/')
          .replaceAll(RegExp(r'^/+'), '');
      if (!current.containsKey(relative)) {
        throw GitWorkingTreeDirty(
          'Folder "{path}" berisi file yang belum dilacak dan akan tertimpa '
          'checkout',
          <String, Object?>{'path': relativeDir},
        );
      }
    }
  }

  static bool _pathsCollide(String a, String b) {
    return a == b || a.startsWith('$b/') || b.startsWith('$a/');
  }

  Future<void> _checkoutTree(
    Map<String, _GitFileEntry> tree, {
    bool force = false,
  }) async {
    final current = await _indexEntries();
    final attributes = await _lfsAttributesForEntries(tree);
    // Hapus file yang tidak ada di tree tujuan lebih dulu supaya transisi
    // file ↔ folder (mis. `a` menjadi `a/b`) tidak gagal di filesystem.
    for (final path in current.keys) {
      if (tree.containsKey(path)) {
        continue;
      }
      await _deleteWorkingPath(path);
      await _removeEmptyParents(Directory('$rootPath/$path').parent);
    }
    for (final entry in tree.entries) {
      final previous = current[entry.key];
      if (!force && previous != null && previous.sameAs(entry.value)) {
        continue;
      }
      await _writeWorkingEntry(
        entry.key,
        entry.value,
        attributes: attributes,
      );
    }
  }

  Future<void> _writeWorkingEntry(
    String path,
    _GitFileEntry entry, {
    GitLfsAttributes attributes = const GitLfsAttributes.empty(),
  }) async {
    final fullPath = '$rootPath/$path';
    var bytes = (await _readObject(entry.hash)).data;
    if (entry.mode != '120000' && attributes.isLfsPath(path)) {
      final pointer = parseGitLfsPointerBytes(bytes);
      if (pointer != null) {
        final content = await lfsStore.readValid(
          GitLfsObjectRef(digest: pointer.digest, size: pointer.size),
        );
        if (content != null) {
          bytes = content;
        }
      }
    }
    final type = await FileSystemEntity.type(fullPath, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      final directory = Directory(fullPath);
      if (!await directory.list().isEmpty) {
        throw GitWorkingTreeDirty(
          'Folder "{path}" berisi file lain dan menghalangi checkout',
          <String, Object?>{'path': path},
        );
      }
      await directory.delete();
    } else if (type == FileSystemEntityType.link) {
      await Link(fullPath).delete();
    } else if (type == FileSystemEntityType.file) {
      // File biasa akan ditimpa; link sudah dihapus di atas.
    }
    final parent = Directory('$rootPath/$path').parent;
    await parent.create(recursive: true);
    if (entry.mode == '120000') {
      final target = utf8.decode(bytes, allowMalformed: true);
      await Link(fullPath).create(target);
      return;
    }
    await File(fullPath).writeAsBytes(bytes, flush: true);
    await _applyWorkingMode(fullPath, entry.mode);
  }

  Future<void> _deleteWorkingPath(String path) async {
    final fullPath = '$rootPath/$path';
    final type = await FileSystemEntity.type(fullPath, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      return;
    }
    if (type == FileSystemEntityType.directory) {
      final directory = Directory(fullPath);
      if (await directory.list().isEmpty) {
        await directory.delete();
      }
      return;
    }
    if (type == FileSystemEntityType.link) {
      await Link(fullPath).delete();
    } else {
      await File(fullPath).delete();
    }
  }

  Future<void> _applyWorkingMode(String fullPath, String mode) async {
    try {
      final stat = await File(fullPath).stat();
      final isExecutable = (stat.mode & 0x49) != 0;
      final wantExecutable = mode == '100755';
      if (isExecutable == wantExecutable) {
        return;
      }
      await Process.run(
        'chmod',
        <String>[wantExecutable ? '755' : '644', fullPath],
      );
    } catch (_) {
      // Perangkat tanpa binary chmod tetap bisa memakai file; bit executable
      // akan tampil sebagai perubahan mode biasa.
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
    Map<String, _GitFileEntry> oldTree,
    Map<String, _GitFileEntry> newTree,
  ) {
    final changes = <GitChange>[];
    for (final entry in newTree.entries) {
      final previous = oldTree[entry.key];
      if (previous == null) {
        changes.add(GitChange(path: entry.key, kind: GitChangeKind.added));
      } else if (!previous.sameAs(entry.value)) {
        changes.add(GitChange(path: entry.key, kind: GitChangeKind.modified));
      }
    }
    for (final path in oldTree.keys) {
      if (!newTree.containsKey(path)) {
        changes.add(GitChange(path: path, kind: GitChangeKind.deleted));
      }
    }
    final added = changes
        .where((change) => change.kind == GitChangeKind.added)
        .toList(growable: false);
    final deleted = changes
        .where((change) => change.kind == GitChangeKind.deleted)
        .toList(growable: false);
    for (final addition in added) {
      final newEntry = newTree[addition.path];
      if (newEntry == null) {
        continue;
      }
      for (final deletion in deleted) {
        final oldEntry = oldTree[deletion.path];
        if (oldEntry == null || !oldEntry.sameAs(newEntry)) {
          continue;
        }
        changes.remove(addition);
        changes.remove(deletion);
        changes.add(
          GitChange(
            path: addition.path,
            kind: GitChangeKind.renamed,
            oldPath: deletion.path,
          ),
        );
        break;
      }
    }
    changes.sort((a, b) => a.path.compareTo(b.path));
    return changes;
  }

  /// Memasangkan file yang dihapus dan ditambahkan dengan isi sama sebagai
  /// rename, baik di index maupun di working tree.
  /// Menghitung hash file untracked yang ukurannya cocok dengan file tracked
  /// yang hilang, supaya deteksi rename tetap jalan tanpa membaca semua file
  /// untracked saat status.
  Future<void> _hashRenameCandidates(
    Map<String, _GitFileEntry> working,
    Map<String, _GitFileEntry> index,
  ) async {
    final deletionSizes = <int>{};
    for (final entry in index.entries) {
      if (working.containsKey(entry.key)) {
        continue;
      }
      final size = entry.value.size;
      if (size != null && size > 0) {
        deletionSizes.add(size);
      }
    }
    if (deletionSizes.isEmpty) {
      return;
    }
    for (final entry in working.entries.toList()) {
      if (entry.value.hash.isNotEmpty ||
          index.containsKey(entry.key) ||
          entry.value.size == null ||
          !deletionSizes.contains(entry.value.size)) {
        continue;
      }
      try {
        final bytes = await File('$rootPath/${entry.key}').readAsBytes();
        working[entry.key] = _GitFileEntry(
          hash: _hashObject('blob', bytes),
          mode: entry.value.mode,
          size: entry.value.size,
        );
      } catch (_) {
        // File hilang/terkunci di antara pemindaian: biarkan tanpa hash.
      }
    }
  }

  void _pairStatusRenames(
    List<GitStatusEntry> entries, {
    required Map<String, _GitFileEntry> committed,
    required Map<String, _GitFileEntry> index,
    required Map<String, _GitFileEntry> working,
  }) {
    bool same(_GitFileEntry? a, _GitFileEntry? b) =>
        a != null && b != null && a.sameAs(b);

    // Rename yang sudah masuk staging area.
    final stagedAdditions = entries
        .where((entry) => entry.staged == GitChangeKind.added)
        .toList(growable: false);
    final stagedDeletions = entries
        .where(
          (entry) =>
              entry.staged == GitChangeKind.deleted && entry.unstaged == null,
        )
        .toList(growable: false);
    for (final addition in stagedAdditions) {
      final newEntry = index[addition.path];
      for (final deletion in stagedDeletions) {
        if (!entries.contains(deletion)) {
          continue;
        }
        if (!same(newEntry, committed[deletion.path])) {
          continue;
        }
        entries.remove(addition);
        entries.remove(deletion);
        entries.add(
          GitStatusEntry(
            path: addition.path,
            oldPath: deletion.path,
            staged: GitChangeKind.renamed,
            unstaged: addition.unstaged,
          ),
        );
        break;
      }
    }

    // Rename di working tree yang belum di-stage.
    final untracked =
        entries.where((entry) => entry.isUntracked).toList(growable: false);
    final unstagedDeletions = entries
        .where(
          (entry) =>
              entry.staged == null && entry.unstaged == GitChangeKind.deleted,
        )
        .toList(growable: false);
    for (final addition in untracked) {
      final newEntry = working[addition.path];
      for (final deletion in unstagedDeletions) {
        if (!entries.contains(deletion)) {
          continue;
        }
        if (!same(index[deletion.path], newEntry)) {
          continue;
        }
        entries.remove(addition);
        entries.remove(deletion);
        entries.add(
          GitStatusEntry(
            path: addition.path,
            oldPath: deletion.path,
            unstaged: GitChangeKind.renamed,
          ),
        );
        break;
      }
    }
  }

  Future<void> _flatten(
    String treeHash,
    String prefix,
    Map<String, _GitFileEntry> files,
  ) async {
    final object = await _readObject(treeHash);
    if (object.type != 'tree') {
      throw GitObjectException(
        'Objek {hash} bukan tree',
        <String, Object?>{'hash': treeHash},
      );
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
        files['$prefix$name'] = _GitFileEntry(
          hash: sha,
          mode: _normalizeGitMode(mode),
        );
      }
    }
  }

  static String _normalizeGitMode(String mode) {
    switch (mode) {
      case '40000':
      case '040000':
        return '40000';
      case '100755':
        return '100755';
      case '120000':
        return '120000';
      case '160000':
        return '160000';
      default:
        return '100644';
    }
  }

  Future<Map<String, _GitFileEntry>> _scanWorkingTree({
    required bool writeObjects,
    Set<String> trackedPaths = const <String>{},
    Map<String, _GitFileEntry>? cachedEntries,
    bool hashUntracked = true,
  }) async {
    final result = <String, _GitFileEntry>{};
    final root = Directory(rootPath);
    if (!await root.exists()) {
      return result;
    }
    var matcher = const GitIgnoreMatcher.empty();
    final exclude = File('$gitPath/info/exclude');
    if (await exclude.exists()) {
      matcher = matcher.extend('', await exclude.readAsString());
    }
    final rootIgnore = File('$rootPath/.gitignore');
    if (await rootIgnore.exists()) {
      matcher = matcher.extend('', await rootIgnore.readAsString());
    }
    final trackedDirectories = _trackedDirectories(trackedPaths);
    final attributes = await lfsAttributesForWorkingTree(
      trackedPaths: trackedPaths,
    );
    final cache = cachedEntries ?? await _indexEntries();
    await for (final entity in root.list(followLinks: false)) {
      await _scanEntity(
        entity,
        '',
        result,
        writeObjects,
        matcher,
        trackedPaths,
        trackedDirectories,
        cache,
        hashUntracked,
        attributes: attributes,
      );
    }
    return result;
  }

  Future<void> _scanEntity(
    FileSystemEntity entity,
    String prefix,
    Map<String, _GitFileEntry> result,
    bool writeObjects,
    GitIgnoreMatcher matcher,
    Set<String> trackedPaths,
    Set<String> trackedDirectories,
    Map<String, _GitFileEntry> cachedEntries,
    bool hashUntracked, {
    required GitLfsAttributes attributes,
    bool inheritedIgnored = false,
  }) async {
    final name = _baseName(entity.path);
    if (name.isEmpty || kGitIgnoredNames.contains(name)) {
      return;
    }
    final relativePath = '$prefix$name';
    // `Directory.list` sudah memberi tipe entity, jadi tidak perlu stat
    // tambahan untuk setiap file.
    final isDirectory = entity is Directory;
    final trackedHere = trackedPaths.contains(relativePath);
    final containsTracked =
        isDirectory && trackedDirectories.contains(relativePath);
    final ignored = inheritedIgnored ||
        matcher.isIgnored(relativePath, isDirectory: isDirectory);
    if (ignored && !trackedHere && !containsTracked) {
      return;
    }
    if (entity is Directory) {
      var childMatcher = matcher;
      if (!ignored) {
        final ignoreFile = File('${entity.path}/.gitignore');
        if (await ignoreFile.exists()) {
          childMatcher = childMatcher.extend(
            relativePath,
            await ignoreFile.readAsString(),
          );
        }
      }
      await for (final child in entity.list(followLinks: false)) {
        await _scanEntity(
          child,
          '$relativePath/',
          result,
          writeObjects,
          childMatcher,
          trackedPaths,
          trackedDirectories,
          cachedEntries,
          hashUntracked,
          attributes: attributes,
          inheritedIgnored: ignored,
        );
      }
    } else if (entity is Link) {
      final target = await entity.target();
      final bytes = utf8.encode(target);
      result[relativePath] = _GitFileEntry(
        hash: writeObjects
            ? await _writeObject('blob', bytes)
            : _hashObject('blob', bytes),
        mode: '120000',
      );
    } else if (entity is File) {
      final stat = await entity.stat();
      final mode = _modeFromStat(stat);
      final cached = cachedEntries[relativePath];
      // Saat staging (writeObjects) file harus selalu dibaca ulang supaya
      // perubahan `.gitattributes`/clean LFS langsung ikut terhitung.
      if (!writeObjects &&
          cached != null &&
          cached.mode != '120000' &&
          cached.mtimeMicros != null &&
          cached.size == stat.size &&
          cached.mtimeMicros == stat.modified.microsecondsSinceEpoch) {
        // File tidak berubah menurut index; tidak perlu membaca isinya lagi.
        result[relativePath] = _GitFileEntry(
          hash: cached.hash,
          mode: mode,
          mtimeMicros: cached.mtimeMicros,
          size: cached.size,
        );
        return;
      }
      if (!hashUntracked && cached == null) {
        // Status tidak membutuhkan hash file yang belum dilacak. Cukup catat
        // keberadaan dan ukurannya; hash hanya dihitung kalau kandidat rename
        // diperlukan.
        result[relativePath] = _GitFileEntry(
          hash: '',
          mode: mode,
          size: stat.size,
        );
        return;
      }
      final bytes = await entity.readAsBytes();
      final blobBytes = await _lfsCleanBytes(
        relativePath,
        bytes,
        attributes: attributes,
        writeObject: writeObjects,
      );
      result[relativePath] = _GitFileEntry(
        hash: writeObjects
            ? await _writeObject('blob', blobBytes)
            : _hashObject('blob', blobBytes),
        mode: mode,
        mtimeMicros: stat.modified.microsecondsSinceEpoch,
        size: stat.size,
      );
    }
  }

  String _modeFromStat(FileStat stat) {
    return (stat.mode & 0x49) != 0 ? '100755' : '100644';
  }

  /// Folder-folder yang memuat salah satu path terlacak.
  ///
  /// Dipakai untuk tetap menelusuri folder yang di-ignore kalau ada file
  /// tracked di dalamnya (mis. hasil `git add -f`).
  Set<String> _trackedDirectories(Set<String> trackedPaths) {
    final directories = <String>{};
    for (final path in trackedPaths) {
      var slash = path.indexOf('/');
      while (slash > 0) {
        directories.add(path.substring(0, slash));
        slash = path.indexOf('/', slash + 1);
      }
    }
    return directories;
  }

  Future<String> _writeTree(Map<String, _GitFileEntry> files) async {
    final root = _TreeBuilder();
    for (final entry in files.entries) {
      root.add(entry.key.split('/'), entry.value);
    }
    return _writeTreeNode(root);
  }

  Future<String> _writeTreeNode(_TreeBuilder node) async {
    final entries = <_TreeEntry>[];
    for (final entry in node.files.entries) {
      entries.add(
        _TreeEntry(entry.value.mode, entry.key, entry.value.hash),
      );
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
  /// Hanya entri yang stat-nya benar-benar cocok dengan isi yang di-hash
  /// (hasil staging dari working tree) yang diberi mtime/ukuran. Entri dari
  /// tree/HEAD ditulis dengan stat nol supaya Git (dan Ncode) membaca ulang
  /// isi file daripada salah mengira file sudah tidak berubah.
  Future<void> _writeIndex(Map<String, _GitFileEntry> files) async {
    final paths = files.keys.toList()
      ..sort((a, b) => _compareBytes(utf8.encode(a), utf8.encode(b)));
    final entries = BytesBuilder(copy: false);
    for (final path in paths) {
      final fileEntry = files[path]!;
      final pathBytes = utf8.encode(path);
      final mtimeMicros =
          fileEntry.mode == '120000' ? null : fileEntry.mtimeMicros;
      final seconds = mtimeMicros == null ? 0 : mtimeMicros ~/ 1000000;
      final nanos = mtimeMicros == null ? 0 : (mtimeMicros % 1000000) * 1000;
      final size = fileEntry.mode == '120000' ? 0 : (fileEntry.size ?? 0);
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
      addUint32(int.tryParse(fileEntry.mode, radix: 8) ?? 0x81A4);
      addUint32(0); // uid
      addUint32(0); // gid
      addUint32(size);
      entry.add(_fromHex(fileEntry.hash));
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
    final lock = File('$gitPath/index.lock');
    await lock.writeAsBytes(<int>[...content, ...checksum], flush: true);
    await lock.rename(file.path);
  }

  Future<String> _writeObject(String type, List<int> body) async {
    final header = utf8.encode('$type ${body.length}\x00');
    final store = Uint8List(header.length + body.length)
      ..setRange(0, header.length, header)
      ..setRange(header.length, header.length + body.length, body);
    final hash = sha1.convert(store).toString();
    final file = _looseObjectFile(hash);
    if (!await file.exists()) {
      await file.parent.create(recursive: true);
      final compressed = ZLibCodec(level: 6).encode(store);
      await file.writeAsBytes(compressed, flush: true);
    }
    return hash;
  }

  Future<_GitObject> _readObject(String hash) async {
    if (!_validHash(hash)) {
      throw GitObjectException(
        'Hash tidak valid: {hash}',
        <String, Object?>{'hash': hash},
      );
    }
    final file = _looseObjectFile(hash);
    if (!await file.exists()) {
      await _ensurePackedObjectsLoaded();
      final packed = _packedCache![hash];
      if (packed != null) {
        return _GitObject(type: packed.type, data: packed.data);
      }
      throw GitObjectException(
        'Objek {hash} tidak ditemukan',
        <String, Object?>{'hash': hash},
      );
    }
    final raw = Uint8List.fromList(
      ZLibCodec().decode(await file.readAsBytes()),
    );
    final zero = raw.indexOf(0x00);
    if (zero < 0) {
      throw GitObjectException(
        'Objek {hash} rusak',
        <String, Object?>{'hash': hash},
      );
    }
    final header = ascii.decode(raw.sublist(0, zero));
    final parts = header.split(' ');
    if (parts.length != 2) {
      throw GitObjectException(
        'Header objek {hash} rusak',
        <String, Object?>{'hash': hash},
      );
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
      throw GitObjectException(
        'Path tidak valid: {path}',
        <String, Object?>{'path': path},
      );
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

String _formatGitErrorMessage(
  String message,
  Map<String, Object?>? args,
) {
  var text = message;
  final values = args;
  if (values != null) {
    values.forEach((key, value) {
      text = text.replaceAll('{$key}', '$value');
    });
  }
  return text;
}

/// Working tree masih punya perubahan yang bisa hilang.
class GitWorkingTreeDirty implements Exception {
  const GitWorkingTreeDirty(this.message, [this.args]);

  final String message;
  final Map<String, Object?>? args;

  @override
  String toString() => _formatGitErrorMessage(message, args);
}

/// Merge masih punya konflik atau belum diselesaikan.
class GitMergeConflictPending implements Exception {
  const GitMergeConflictPending(this.message, [this.args]);

  final String message;
  final Map<String, Object?>? args;

  @override
  String toString() => _formatGitErrorMessage(message, args);
}

/// Branch punya commit yang belum digabung ke branch aktif.
class GitBranchNotMerged implements Exception {
  const GitBranchNotMerged(this.message, [this.args]);

  final String message;
  final Map<String, Object?>? args;

  @override
  String toString() => _formatGitErrorMessage(message, args);
}

/// Objek Git hilang atau rusak.
class GitObjectException implements Exception {
  const GitObjectException(this.message, [this.args]);

  final String message;
  final Map<String, Object?>? args;

  @override
  String toString() => _formatGitErrorMessage(message, args);
}

class _GitObject {
  const _GitObject({required this.type, required this.data});

  final String type;
  final Uint8List data;
}

class _GitFileEntry {
  const _GitFileEntry({
    required this.hash,
    required this.mode,
    this.mtimeMicros,
    this.size,
  });

  final String hash;
  final String mode;

  /// Waktu modifikasi dan ukuran file yang sudah diverifikasi terhadap isi
  /// (saat staging atau dibaca dari index), dipakai untuk melewati pembacaan
  /// ulang file yang tidak berubah saat menghitung status.
  final int? mtimeMicros;
  final int? size;

  bool sameAs(_GitFileEntry other) => hash == other.hash && mode == other.mode;
}

class _TreeBuilder {
  final Map<String, _GitFileEntry> files = <String, _GitFileEntry>{};
  final Map<String, _TreeBuilder> directories = <String, _TreeBuilder>{};

  void add(List<String> parts, _GitFileEntry entry) {
    if (parts.length == 1) {
      files[parts.first] = entry;
      return;
    }
    directories
        .putIfAbsent(parts.first, _TreeBuilder.new)
        .add(parts.sublist(1), entry);
  }
}

class _TreeEntry {
  const _TreeEntry(this.mode, this.name, this.hash);

  final String mode;
  final String name;
  final String hash;
}
