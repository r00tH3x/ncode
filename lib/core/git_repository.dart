import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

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

/// Jenis perubahan sebuah file terhadap commit terakhir.
enum GitChangeKind { added, modified, deleted }

/// Satu file yang berbeda dari commit terakhir.
class GitChange {
  const GitChange({required this.path, required this.kind});

  /// Path relatif terhadap akar proyek, memakai `/` sebagai pemisah.
  final String path;
  final GitChangeKind kind;
}

/// Ringkasan keadaan repositori saat ini.
class GitStatus {
  const GitStatus({
    required this.branch,
    required this.hasCommit,
    required this.changes,
  });

  final String branch;
  final bool hasCommit;
  final List<GitChange> changes;

  bool get isClean => changes.isEmpty;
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

/// Repositori Git minimal yang ditulis langsung dengan format objek Git.
///
/// Hanya memakai objek lepas (`loose objects`) dan satu branch, sehingga
/// tidak butuh binary `git` di Android. Commit yang dibuat tetap bisa dibaca
/// oleh Git biasa; repositori yang sudah di-*pack* belum didukung.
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
  Future<void> init() async {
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
    await File('$gitPath/description').writeAsString(
      'Proyek Ncode\n',
    );
    await Directory('$gitPath/refs/tags').create(recursive: true);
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

  Future<String> currentBranch() async {
    final headFile = File('$gitPath/HEAD');
    if (!await headFile.exists()) {
      return 'main';
    }
    final head = (await headFile.readAsString()).trim();
    const prefix = 'ref: refs/heads/';
    if (head.startsWith(prefix)) {
      return head.substring(prefix.length);
    }
    return 'HEAD terlepas';
  }

  /// SHA commit terakhir, atau `null` kalau belum ada commit.
  Future<String?> headCommit() async {
    final headFile = File('$gitPath/HEAD');
    if (!await headFile.exists()) {
      return null;
    }
    final head = (await headFile.readAsString()).trim();
    if (!head.startsWith('ref: ')) {
      return _validHash(head) ? head : null;
    }
    final ref = head.substring(5).trim();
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

  /// Daftar file di commit terakhir beserta hash blob-nya.
  Future<Map<String, String>> headTree() async {
    final head = await headCommit();
    if (head == null) {
      return const <String, String>{};
    }
    final commit = await readCommit(head);
    return flattenTree(commit.tree);
  }

  Future<GitStatus> status() async {
    final branch = await currentBranch();
    final head = await headCommit();
    final tracked = head == null
        ? const <String, String>{}
        : await flattenTree((await readCommit(head)).tree);
    final working = await _scanWorkingTree(writeObjects: false);

    final changes = <GitChange>[];
    for (final entry in working.entries) {
      final previous = tracked[entry.key];
      if (previous == null) {
        changes.add(GitChange(path: entry.key, kind: GitChangeKind.added));
      } else if (previous != entry.value) {
        changes.add(GitChange(path: entry.key, kind: GitChangeKind.modified));
      }
    }
    for (final path in tracked.keys) {
      if (!working.containsKey(path)) {
        changes.add(GitChange(path: path, kind: GitChangeKind.deleted));
      }
    }
    changes.sort((a, b) => a.path.compareTo(b.path));
    return GitStatus(
      branch: branch,
      hasCommit: head != null,
      changes: changes,
    );
  }

  /// Menyimpan semua perubahan sebagai satu commit baru.
  ///
  /// Melempar [GitNothingToCommit] kalau tidak ada perubahan. Mengembalikan
  /// informasi commit yang baru dibuat.
  Future<GitCommitInfo> commitAll(String message) async {
    final cleanMessage = message.trim();
    if (cleanMessage.isEmpty) {
      throw ArgumentError('Pesan commit tidak boleh kosong');
    }
    final head = await headCommit();
    final previousTree = head == null ? null : (await readCommit(head)).tree;
    final working = await _scanWorkingTree(writeObjects: true);
    final rootTree = await _writeTree(working);
    if (head != null && rootTree == previousTree) {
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
    await _writeIndex(working);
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
    final tree = await flattenTree((await readCommit(head)).tree);
    final blob = tree[path];
    if (blob == null) {
      return null;
    }
    return (await _readObject(blob)).data;
  }

  /// Isi file pada commit tertentu (mis. untuk melihat diff riwayat).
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
        : await flattenTree(
            (await readCommit(commit.parent!)).tree,
          );
    final changes = <GitChange>[];
    for (final entry in current.entries) {
      final previous = parentTree[entry.key];
      if (previous == null) {
        changes.add(GitChange(path: entry.key, kind: GitChangeKind.added));
      } else if (previous != entry.value) {
        changes.add(GitChange(path: entry.key, kind: GitChangeKind.modified));
      }
    }
    for (final path in parentTree.keys) {
      if (!current.containsKey(path)) {
        changes.add(GitChange(path: path, kind: GitChangeKind.deleted));
      }
    }
    changes.sort((a, b) => a.path.compareTo(b.path));
    return changes;
  }

  /// Mengembalikan satu file ke versi commit terakhir.
  Future<void> restoreFile(String path) async {
    final bytes = await fileAtHead(path);
    if (bytes == null) {
      return;
    }
    final file = File('$rootPath/$path');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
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
    entries.sort((a, b) => _compareBytes(
          utf8.encode(_sortName(a)),
          utf8.encode(_sortName(b)),
        ));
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

  /// Menulis `index` versi 2 supaya Git biasa melihat working tree bersih.
  ///
  /// Informasi stat yang tidak tersedia di Dart (dev/ino/uid/gid) diisi nol;
  /// Git akan menyegarkannya sendiri saat pertama kali dipakai.
  Future<void> _writeIndex(Map<String, String> files) async {
    final paths = files.keys.toList()..sort();
    final entries = BytesBuilder(copy: false);
    for (final path in paths) {
      final stat = await File('$rootPath/$path').stat();
      final pathBytes = utf8.encode(path);
      final seconds = stat.modified.millisecondsSinceEpoch ~/ 1000;
      final nanos = (stat.modified.millisecondsSinceEpoch % 1000) * 1000000;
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
      addUint32(stat.mode);
      addUint32(0); // uid
      addUint32(0); // gid
      addUint32(stat.size);
      entry.add(_fromHex(files[path]!));
      final flags = pathBytes.length > 0xFFF ? 0xFFF : pathBytes.length;
      entry.add(
        Uint8List(2)..buffer.asByteData().setUint16(0, flags),
      );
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
    final file =
        File('$gitPath/objects/${hash.substring(0, 2)}/${hash.substring(2)}');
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
    final file =
        File('$gitPath/objects/${hash.substring(0, 2)}/${hash.substring(2)}');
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

  Future<void> _writeHead(String hash) async {
    final head = (await File('$gitPath/HEAD').readAsString()).trim();
    if (head.startsWith('ref: ')) {
      final ref = head.substring(5).trim();
      final refFile = File('$gitPath/$ref');
      await refFile.parent.create(recursive: true);
      await refFile.writeAsString('$hash\n', flush: true);
      final packed = File('$gitPath/packed-refs');
      if (await packed.exists()) {
        final kept = <String>[];
        for (final line in await packed.readAsLines()) {
          if (!line.trim().endsWith(' $ref')) {
            kept.add(line);
          }
        }
        await packed.writeAsString('${kept.join('\n')}\n');
      }
    } else {
      await File('$gitPath/HEAD').writeAsString('$hash\n', flush: true);
    }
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

  static String _sortName(_TreeEntry entry) {
    return entry.mode == '40000' ? '${entry.name}/' : entry.name;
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
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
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
    directories.putIfAbsent(parts.first, _TreeBuilder.new).add(
          parts.sublist(1),
          hash,
        );
  }
}

class _TreeEntry {
  const _TreeEntry(this.mode, this.name, this.hash);

  final String mode;
  final String name;
  final String hash;
}
