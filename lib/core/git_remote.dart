import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'git_pack.dart';
import 'git_remote_protocol.dart';
import 'git_repository.dart';

export 'git_remote_protocol.dart';

/// Hasil fetch dari remote.
class GitFetchResult {
  const GitFetchResult({
    required this.defaultBranch,
    required this.branches,
    required this.receivedObjects,
  });

  final String defaultBranch;

  /// Branch remote: nama branch → hash commit.
  final Map<String, String> branches;

  /// Jumlah objek baru yang ditulis ke penyimpanan lokal.
  final int receivedObjects;
}

/// Hasil pull (fetch + fast-forward branch aktif).
class GitPullResult {
  const GitPullResult({
    required this.fetch,
    required this.branch,
    required this.oldHash,
    required this.newHash,
    required this.fastForwarded,
    required this.alreadyUpToDate,
    required this.localAhead,
  });

  final GitFetchResult fetch;
  final String branch;
  final String? oldHash;
  final String newHash;
  final bool fastForwarded;
  final bool alreadyUpToDate;

  /// Branch lokal sudah lebih maju dari remote (tidak ada yang perlu ditarik).
  final bool localAhead;
}

/// Hasil push branch aktif ke remote.
class GitPushResult {
  const GitPushResult({
    required this.branch,
    required this.oldHash,
    required this.newHash,
    required this.alreadyUpToDate,
    required this.createdBranch,
    required this.sentObjects,
  });

  final String branch;
  final String? oldHash;
  final String newHash;
  final bool alreadyUpToDate;
  final bool createdBranch;
  final int sentObjects;
}

/// Hasil clone ke folder proyek baru.
class GitCloneResult {
  const GitCloneResult({
    required this.repository,
    required this.branch,
    required this.isEmpty,
    required this.receivedObjects,
  });

  final GitRepository repository;
  final String branch;
  final bool isEmpty;
  final int receivedObjects;
}

/// Operasi remote Git (origin) lewat smart HTTP v0.
///
/// Token tidak pernah ditulis ke `.git/config` atau file proyek: URL remote
/// disimpan di config, sedangkan [credentials] datang dari penyimpanan
/// aplikasi dan hanya dipakai sebagai header HTTP.
class GitRemote {
  GitRemote(
    this.repository, {
    this.name = 'origin',
    this.credentials = const GitRemoteCredentials(),
    this.requestTimeout = const Duration(minutes: 5),
  });

  final GitRepository repository;
  final String name;
  final GitRemoteCredentials credentials;
  final Duration requestTimeout;

  static const int _maxAdvertisementBytes = 8 * 1024 * 1024;
  static const int _maxPushResponseBytes = 4 * 1024 * 1024;
  static const int _maxPackResponseBytes = 512 * 1024 * 1024;

  /// URL remote dari `.git/config`, atau `null` kalau belum diatur.
  Future<String?> url() => repository.remoteUrl(name: name);

  /// Menyimpan URL remote ke `.git/config`.
  Future<void> setUrl(String url) => repository.setRemoteUrl(url, name: name);

  Future<String> _requireUrl() async {
    final raw = await repository.remoteUrl(name: name);
    if (raw == null || raw.trim().isEmpty) {
      throw GitRemoteException(
        'Remote {remote} belum diatur. Atur URL dan token dulu.',
        {'remote': name},
      );
    }
    return normalizeGitRemoteUrl(raw);
  }

  Future<T> _withSession<T>(
    Future<T> Function(_GitHttpSession session) action,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    final session = _GitHttpSession(
      client: client,
      credentials: credentials,
      timeout: requestTimeout,
    );
    try {
      return await action(session);
    } finally {
      client.close(force: true);
    }
  }

  /// Mengambil objek dan ref dari remote tanpa mengubah branch lokal.
  Future<GitFetchResult> fetch() async {
    final baseUrl = await _requireUrl();
    return _withSession<GitFetchResult>((session) async {
      final advertisement = await session.advertisement(baseUrl, 'upload-pack');
      final branches = advertisement.branches;
      final wants = <String>[];
      final wantSet = <String>{};
      for (final hash in branches.values) {
        if (wantSet.add(hash) && !await repository.hasObject(hash)) {
          wants.add(hash);
        }
      }

      var received = 0;
      if (wants.isNotEmpty) {
        final haves = <String>[];
        final haveSet = <String>{};
        Future<void> addHave(String? hash) async {
          if (hash == null ||
              haveSet.contains(hash) ||
              wantSet.contains(hash)) {
            return;
          }
          if (await repository.hasObject(hash)) {
            haveSet.add(hash);
            haves.add(hash);
          }
        }

        await addHave(await repository.headCommit());
        for (final ref in await repository.refsUnder('refs/heads/')) {
          await addHave(await repository.refHash(ref));
        }
        for (final ref in await repository.refsUnder('refs/remotes/$name/')) {
          await addHave(await repository.refHash(ref));
        }

        final request = buildUploadPackRequest(
          wants: wants,
          haves: haves,
          remoteCapabilities: advertisement.capabilities,
        );
        final responseBytes = await session.post(
          baseUrl,
          'upload-pack',
          request.body,
          maxResponseBytes: _maxPackResponseBytes,
        );
        final response = parseUploadPackResponse(
          responseBytes,
          sideband: request.sideband,
        );
        final objects = await decodePackfile(
          response.pack,
          readLocalObject: repository.readRawObjectIfExists,
        );
        for (final object in objects) {
          if (!await repository.hasObject(object.hash)) {
            await repository.writeRawObject(object.type, object.data);
            received++;
          }
        }
      }

      final defaultBranch = _defaultBranchOf(advertisement, branches);
      await _updateTrackingRefs(branches, defaultBranch);
      return GitFetchResult(
        defaultBranch: defaultBranch,
        branches: Map<String, String>.unmodifiable(branches),
        receivedObjects: received,
      );
    });
  }

  /// Menarik perubahan remote ke branch aktif dengan fast-forward aman.
  ///
  /// Kalau branch lokal dan remote sudah berbeda (diverged), operasi ditolak
  /// dengan pesan jelas; belum ada merge otomatis di versi ini.
  Future<GitPullResult> pull() async {
    final fetched = await fetch();
    final branch = await repository.currentBranch();
    if (branch == 'HEAD terlepas') {
      throw const GitRemoteException(
        'HEAD sedang terlepas. Pindah ke branch lokal dulu sebelum pull.',
      );
    }
    final remoteHash = fetched.branches[branch];
    if (remoteHash == null) {
      throw GitRemoteException(
        'Branch {branch} tidak ada di remote {remote}.',
        {'branch': branch, 'remote': name},
      );
    }
    final local = await repository.headCommit();
    if (local == remoteHash) {
      return GitPullResult(
        fetch: fetched,
        branch: branch,
        oldHash: local,
        newHash: remoteHash,
        fastForwarded: false,
        alreadyUpToDate: true,
        localAhead: false,
      );
    }
    if (local == null || await repository.isAncestor(local, remoteHash)) {
      await repository.fastForwardTo(remoteHash);
      return GitPullResult(
        fetch: fetched,
        branch: branch,
        oldHash: local,
        newHash: remoteHash,
        fastForwarded: true,
        alreadyUpToDate: false,
        localAhead: false,
      );
    }
    if (await repository.isAncestor(remoteHash, local)) {
      return GitPullResult(
        fetch: fetched,
        branch: branch,
        oldHash: local,
        newHash: remoteHash,
        fastForwarded: false,
        alreadyUpToDate: false,
        localAhead: true,
      );
    }
    throw GitRemoteException(
      'Branch {branch} berbeda dari remote {remote}: ada commit di kedua sisi. '
      'Pull cepat tidak bisa; selesaikan manual atau push branch lain.',
      {'branch': branch, 'remote': name},
    );
  }

  /// Mengirim commit branch aktif ke remote lalu memperbarui ref tracking.
  Future<GitPushResult> push({bool force = false}) async {
    final baseUrl = await _requireUrl();
    final branch = await repository.currentBranch();
    if (branch == 'HEAD terlepas') {
      throw const GitRemoteException(
        'HEAD sedang terlepas. Pindah ke branch lokal dulu sebelum push.',
      );
    }
    final head = await repository.headCommit();
    if (head == null) {
      throw const GitRemoteException('Buat commit pertama sebelum push.');
    }
    final ref = 'refs/heads/$branch';
    return _withSession<GitPushResult>((session) async {
      final advertisement = await session.advertisement(
        baseUrl,
        'receive-pack',
      );
      final oldHash = advertisement.refs[ref];
      if (oldHash == head) {
        await repository.writeRef('refs/remotes/$name/$branch', head);
        return GitPushResult(
          branch: branch,
          oldHash: oldHash,
          newHash: head,
          alreadyUpToDate: true,
          createdBranch: false,
          sentObjects: 0,
        );
      }
      if (oldHash != null && !force) {
        if (!await repository.hasObject(oldHash)) {
          throw GitNonFastForward(
            'Remote {remote} punya commit yang belum ada di perangkat ini. '
            'Jalankan Pull dulu sebelum Push.',
            {'remote': name},
          );
        }
        if (!await repository.isAncestor(oldHash, head)) {
          throw const GitNonFastForward(
            'Push ditolak: remote sudah punya commit baru yang belum digabung. '
            'Pull dulu atau lakukan push paksa.',
          );
        }
      }

      final known = <String>{};
      for (final hash in advertisement.refs.values.toSet()) {
        if (await repository.hasObject(hash)) {
          known.addAll(await _reachableHashes(repository, <String>[hash]));
        }
      }
      final objects = await _objectsToSend(repository, head, known);
      final pack = encodePackfile(objects);
      final capabilities = <String>[];
      if (advertisement.capabilities.contains('report-status')) {
        capabilities.add('report-status');
      }
      final body = buildReceivePackRequest(
        oldHash: oldHash ?? kZeroGitHash,
        newHash: head,
        ref: ref,
        capabilities: capabilities,
        pack: pack,
      );
      final responseBytes = await session.post(
        baseUrl,
        'receive-pack',
        body,
        maxResponseBytes: _maxPushResponseBytes,
      );
      parseReceivePackReport(responseBytes, ref: ref);

      await repository.writeRef('refs/remotes/$name/$branch', head);
      if (oldHash == null && advertisement.branches.isEmpty) {
        await repository.writeSymbolicRef(
          'refs/remotes/$name/HEAD',
          'refs/remotes/$name/$branch',
        );
      }
      return GitPushResult(
        branch: branch,
        oldHash: oldHash,
        newHash: head,
        alreadyUpToDate: false,
        createdBranch: oldHash == null,
        sentObjects: objects.length,
      );
    });
  }

  Future<void> _updateTrackingRefs(
    Map<String, String> branches,
    String defaultBranch,
  ) async {
    final prefix = 'refs/remotes/$name/';
    final existing = await repository.refsUnder(prefix);
    for (final ref in existing) {
      if (ref == '${prefix}HEAD') {
        continue;
      }
      final branch = ref.substring(prefix.length);
      if (!branches.containsKey(branch)) {
        await repository.deleteRef(ref);
      }
    }
    for (final entry in branches.entries) {
      await repository.writeRef('$prefix${entry.key}', entry.value);
    }
    if (branches.isEmpty) {
      await repository.deleteRef('${prefix}HEAD');
    } else {
      await repository.writeSymbolicRef(
        '${prefix}HEAD',
        '$prefix$defaultBranch',
      );
    }
  }

  static String _defaultBranchOf(
    GitRefAdvertisement advertisement,
    Map<String, String> branches,
  ) {
    final target = advertisement.headTarget;
    if (target != null && target.startsWith('refs/heads/')) {
      final name = target.substring('refs/heads/'.length);
      if (branches.containsKey(name)) {
        return name;
      }
    }
    final headHash = advertisement.refs['HEAD'];
    if (headHash != null) {
      final matches =
          branches.entries.where((entry) => entry.value == headHash).toList();
      if (matches.isNotEmpty) {
        return (matches..sort((a, b) => a.key.compareTo(b.key))).first.key;
      }
    }
    if (branches.containsKey('main')) {
      return 'main';
    }
    if (branches.containsKey('master')) {
      return 'master';
    }
    if (branches.isNotEmpty) {
      final names = branches.keys.toList()..sort();
      return names.first;
    }
    return 'main';
  }
}

/// Clone [url] ke folder [targetPath] yang kosong lalu checkout branch default.
Future<GitCloneResult> cloneRepository({
  required String targetPath,
  required String url,
  GitRemoteCredentials credentials = const GitRemoteCredentials(),
  Duration requestTimeout = const Duration(minutes: 5),
}) async {
  final normalized = normalizeGitRemoteUrl(url);
  final directory = Directory(targetPath);
  if (await directory.exists()) {
    if (!await directory.list().isEmpty) {
      throw const GitRemoteException('Folder tujuan clone tidak kosong.');
    }
  } else {
    await directory.create(recursive: true);
  }
  final repository = GitRepository(targetPath);
  await repository.init(writeGitignore: false);
  await repository.setRemoteUrl(normalized, name: 'origin');
  final remote = GitRemote(
    repository,
    credentials: credentials,
    requestTimeout: requestTimeout,
  );
  final fetched = await remote.fetch();
  final branches = fetched.branches;
  if (branches.isEmpty) {
    return GitCloneResult(
      repository: repository,
      branch: await repository.currentBranch(),
      isEmpty: true,
      receivedObjects: fetched.receivedObjects,
    );
  }
  final branch = fetched.defaultBranch;
  final hash = branches[branch]!;
  await repository.checkoutCloneBranch(branch, hash);
  return GitCloneResult(
    repository: repository,
    branch: branch,
    isEmpty: false,
    receivedObjects: fetched.receivedObjects,
  );
}

Future<Set<String>> _reachableHashes(
  GitRepository repository,
  Iterable<String> starts,
) async {
  final visited = <String>{};
  final stack = <String>[...starts];
  while (stack.isNotEmpty) {
    final hash = stack.removeLast();
    if (!visited.add(hash)) {
      continue;
    }
    if (!await repository.hasObject(hash)) {
      continue;
    }
    GitRawObject object;
    try {
      object = await repository.readRawObject(hash);
    } on GitObjectException {
      continue;
    }
    stack.addAll(_childrenOf(object));
  }
  return visited;
}

Future<List<GitRawObject>> _objectsToSend(
  GitRepository repository,
  String head,
  Set<String> known,
) async {
  final objects = <GitRawObject>[];
  final visited = <String>{};
  final stack = <String>[head];
  while (stack.isNotEmpty) {
    final hash = stack.removeLast();
    if (known.contains(hash) || !visited.add(hash)) {
      continue;
    }
    final object = await repository.readRawObject(hash);
    objects.add(object);
    stack.addAll(_childrenOf(object));
  }
  return objects;
}

List<String> _childrenOf(GitRawObject object) {
  if (object.type == 'commit') {
    final separator = _indexOfDoubleNewline(object.data);
    final header = utf8.decode(
      separator < 0
          ? object.data
          : Uint8List.sublistView(object.data, 0, separator),
      allowMalformed: true,
    );
    final children = <String>[];
    for (final line in const LineSplitter().convert(header)) {
      if (line.startsWith('tree ')) {
        final value = line.substring(5).trim();
        if (_isHash(value)) {
          children.add(value);
        }
      } else if (line.startsWith('parent ')) {
        final value = line.substring(7).trim();
        if (_isHash(value)) {
          children.add(value);
        }
      }
    }
    return children;
  }
  if (object.type == 'tree') {
    final children = <String>[];
    final data = object.data;
    var index = 0;
    while (index < data.length) {
      final space = data.indexOf(0x20, index);
      if (space < 0) {
        break;
      }
      final zero = data.indexOf(0x00, space + 1);
      if (zero < 0 || zero + 21 > data.length) {
        break;
      }
      final mode = ascii.decode(data.sublist(index, space), allowInvalid: true);
      final hash = _hex(data.sublist(zero + 1, zero + 21));
      if (mode != '160000') {
        children.add(hash);
      }
      index = zero + 21;
    }
    return children;
  }
  if (object.type == 'tag') {
    final separator = _indexOfDoubleNewline(object.data);
    final header = utf8.decode(
      separator < 0
          ? object.data
          : Uint8List.sublistView(object.data, 0, separator),
      allowMalformed: true,
    );
    for (final line in const LineSplitter().convert(header)) {
      if (line.startsWith('object ')) {
        final value = line.substring(7).trim();
        if (_isHash(value)) {
          return <String>[value];
        }
      }
    }
  }
  return const <String>[];
}

int _indexOfDoubleNewline(Uint8List data) {
  for (var index = 0; index + 1 < data.length; index++) {
    if (data[index] == 0x0a && data[index + 1] == 0x0a) {
      return index;
    }
  }
  return -1;
}

bool _isHash(String value) => RegExp(r'^[0-9a-f]{40}$').hasMatch(value);

String _hex(List<int> bytes) {
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

class _GitHttpSession {
  _GitHttpSession({
    required this.client,
    required this.credentials,
    required this.timeout,
  });

  final HttpClient client;
  final GitRemoteCredentials credentials;
  final Duration timeout;

  Future<GitRefAdvertisement> advertisement(
    String baseUrl,
    String service,
  ) async {
    final base = Uri.parse(baseUrl);
    final uri = base.replace(
      path: '${base.path}/info/refs',
      queryParameters: <String, String>{'service': 'git-$service'},
    );
    final bytes = await _send(
      method: 'GET',
      uri: uri,
      accept: 'application/x-git-$service-advertisement',
      maxResponseBytes: GitRemote._maxAdvertisementBytes,
    );
    return parseAdvertisement(bytes, expectedService: 'git-$service');
  }

  Future<Uint8List> post(
    String baseUrl,
    String service,
    Uint8List body, {
    required int maxResponseBytes,
  }) async {
    final base = Uri.parse(baseUrl);
    final uri = base.replace(path: '${base.path}/git-$service');
    return _send(
      method: 'POST',
      uri: uri,
      accept: 'application/x-git-$service-result',
      contentType: 'application/x-git-$service-request',
      body: body,
      maxResponseBytes: maxResponseBytes,
    );
  }

  Future<Uint8List> _send({
    required String method,
    required Uri uri,
    required String accept,
    String? contentType,
    Uint8List? body,
    required int maxResponseBytes,
  }) async {
    try {
      var current = uri;
      var allowAuth = true;
      for (var hop = 0; hop <= 5; hop++) {
        final request = await client
            .openUrl(method, current)
            .timeout(const Duration(seconds: 40));
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptHeader, accept);
        request.headers.set(HttpHeaders.userAgentHeader, 'Ncode/1.23.2');
        final auth = credentials.authorizationHeader;
        if (allowAuth && auth != null) {
          request.headers.set(HttpHeaders.authorizationHeader, auth);
        }
        if (body != null) {
          request.headers.contentType = ContentType.parse(contentType!);
          request.contentLength = body.length;
          request.add(body);
        }
        final response = await request.close().timeout(timeout);
        final status = response.statusCode;
        if (_isRedirect(status)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>().catchError((_) {});
          if (location == null) {
            throw GitRemoteException(
              'Remote mengalihkan permintaan tanpa alamat tujuan (HTTP {status}).',
              {'status': status},
            );
          }
          final next = current.resolve(location);
          if (next.scheme != current.scheme ||
              next.host.toLowerCase() != current.host.toLowerCase() ||
              next.port != current.port) {
            // Jangan kirim token ke host lain saat dialihkan.
            allowAuth = false;
          }
          current = next;
          continue;
        }
        final bytes = await _readLimited(response, maxResponseBytes);
        if (status != 200) {
          throw _httpError(status);
        }
        return bytes;
      }
      throw const GitRemoteException(
        'Remote terlalu sering mengalihkan permintaan.',
      );
    } on GitRemoteException {
      rethrow;
    } on TimeoutException {
      throw const GitRemoteException(
        'Koneksi ke remote habis waktu. Periksa jaringan lalu coba lagi.',
      );
    } on HandshakeException catch (error) {
      throw GitRemoteException('Koneksi aman ke remote gagal: {detail}', {
        'detail': _short(error),
      });
    } on SocketException catch (error) {
      throw GitRemoteException('Tidak dapat terhubung ke remote: {detail}', {
        'detail': _short(error),
      });
    } on HttpException catch (error) {
      throw GitRemoteException('Komunikasi dengan remote gagal: {detail}', {
        'detail': _short(error),
      });
    } catch (error) {
      throw GitRemoteException('Komunikasi dengan remote gagal: {detail}', {
        'detail': _short(error),
      });
    }
  }

  static bool _isRedirect(int status) {
    return status == 301 ||
        status == 302 ||
        status == 303 ||
        status == 307 ||
        status == 308;
  }

  static GitRemoteException _httpError(int status) {
    if (status == 401) {
      return const GitRemoteException(
        'Autentikasi remote gagal. Periksa username dan token.',
      );
    }
    if (status == 403) {
      return const GitRemoteException(
        'Akses ke remote ditolak. Pastikan token punya izin untuk repositori ini.',
      );
    }
    if (status == 404) {
      return const GitRemoteException(
        'Repositori remote tidak ditemukan. Periksa URL dan izin akses.',
      );
    }
    if (status == 413) {
      return const GitRemoteException(
        'Remote menolak data karena ukurannya terlalu besar.',
      );
    }
    return GitRemoteException(
      'Remote mengembalikan HTTP {status}.',
      {'status': status},
    );
  }

  static Future<Uint8List> _readLimited(
    HttpClientResponse response,
    int maxBytes,
  ) async {
    final builder = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in response) {
      total += chunk.length;
      if (total > maxBytes) {
        throw const GitRemoteException(
          'Balasan remote terlalu besar untuk diproses.',
        );
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  static String _short(Object error) {
    var text = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length > 180) {
      text = '${text.substring(0, 180)}…';
    }
    return text;
  }
}
