import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import 'git_lfs.dart';
import 'git_lfs_client.dart';
import 'git_pack.dart';
import 'git_remote_protocol.dart';
import 'git_repository.dart';
import 'ssh_profile.dart';

export 'git_remote_protocol.dart';

/// Hasil fetch dari remote.
class GitFetchResult {
  const GitFetchResult({
    required this.defaultBranch,
    required this.branches,
    required this.receivedObjects,
    this.tags = const <String, String>{},
    this.newTags = const <String>[],
    this.shallow = const <String>[],
    this.unshallowed = const <String>[],
  });

  final String defaultBranch;

  /// Branch remote: nama branch → hash commit.
  final Map<String, String> branches;

  /// Jumlah objek baru yang ditulis ke penyimpanan lokal.
  final int receivedObjects;

  /// Tag remote: nama tag → hash objek yang diiklankan.
  final Map<String, String> tags;

  /// Tag baru yang ditulis ke refs lokal pada fetch ini.
  final List<String> newTags;

  /// Batas commit dangkal yang tersimpan setelah fetch ini.
  final List<String> shallow;

  /// Batas commit lama yang sudah dilepas server pada fetch ini.
  final List<String> unshallowed;

  bool get isShallow => shallow.isNotEmpty;
}

/// Hasil push satu tag lokal ke remote.
class GitTagPushResult {
  const GitTagPushResult({
    required this.tag,
    required this.oldHash,
    required this.newHash,
    required this.alreadyUpToDate,
    required this.created,
    required this.sentObjects,
    this.uploadedLfsObjects = 0,
  });

  final String tag;
  final String? oldHash;
  final String newHash;
  final bool alreadyUpToDate;
  final bool created;
  final int sentObjects;
  final int uploadedLfsObjects;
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
    this.merged = false,
    this.conflicted = false,
    this.conflicts = const <String>[],
    this.commitHash,
    this.downloadedLfsObjects = 0,
    this.downloadedLfsBytes = 0,
    this.lfsError,
  });

  final GitFetchResult fetch;
  final String branch;
  final String? oldHash;
  final String newHash;
  final bool fastForwarded;
  final bool alreadyUpToDate;

  /// Branch lokal sudah lebih maju dari remote (tidak ada yang perlu ditarik).
  final bool localAhead;

  /// Pull divergen berhasil digabung otomatis lewat merge commit.
  final bool merged;

  /// Pull divergen menghasilkan konflik yang perlu diselesaikan manual.
  final bool conflicted;
  final List<String> conflicts;
  final String? commitHash;

  /// Objek LFS yang diunduh selama pull.
  final int downloadedLfsObjects;
  final int downloadedLfsBytes;

  /// Kesalahan unduh LFS (pull tetap selesai dengan pointer sebagai cadangan).
  final String? lfsError;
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
    this.uploadedLfsObjects = 0,
    this.uploadedLfsBytes = 0,
  });

  final String branch;
  final String? oldHash;
  final String newHash;
  final bool alreadyUpToDate;
  final bool createdBranch;
  final int sentObjects;
  final int uploadedLfsObjects;
  final int uploadedLfsBytes;
}

/// Hasil clone ke folder proyek baru.
class GitCloneResult {
  const GitCloneResult({
    required this.repository,
    required this.branch,
    required this.isEmpty,
    required this.receivedObjects,
    this.shallow = const <String>[],
    this.downloadedLfsObjects = 0,
    this.downloadedLfsBytes = 0,
    this.lfsError,
  });

  final GitRepository repository;
  final String branch;
  final bool isEmpty;
  final int receivedObjects;

  /// Batas commit dangkal bila clone memakai [depth].
  final List<String> shallow;

  /// Objek LFS yang diunduh saat clone.
  final int downloadedLfsObjects;
  final int downloadedLfsBytes;

  /// Kesalahan unduh LFS (clone tetap selesai dengan pointer sebagai cadangan).
  final String? lfsError;

  bool get isShallow => shallow.isNotEmpty;
}

/// Operasi remote Git (origin) lewat smart HTTP v0 atau SSH.
///
/// Token tidak pernah ditulis ke `.git/config` atau file proyek: URL remote
/// disimpan di config, sedangkan [credentials] datang dari penyimpanan
/// aplikasi dan hanya dipakai sebagai header HTTP. Untuk remote SSH,
/// [sshProfile] menyediakan autentikasi dan [knownHosts] memverifikasi
/// fingerprint host yang sudah dipercaya.
class GitRemote {
  GitRemote(
    this.repository, {
    this.name = 'origin',
    this.credentials = const GitRemoteCredentials(),
    this.sshProfile,
    this.knownHosts = const <String, String>{},
    this.requestTimeout = const Duration(minutes: 5),
  });

  final GitRepository repository;
  final String name;
  final GitRemoteCredentials credentials;
  final SshProfile? sshProfile;
  final Map<String, String> knownHosts;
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

  Future<GitLfsTransferSummary> _downloadLfsObjects(
    String baseUrl,
    Iterable<GitLfsObjectRef> objects,
  ) async {
    final refs = objects.toList();
    if (refs.isEmpty) {
      return const GitLfsTransferSummary();
    }
    final client = GitLfsClient(
      remoteUrl: baseUrl,
      credentials: credentials,
      requestTimeout: requestTimeout,
    );
    try {
      return await client.download(refs, repository.lfsStore);
    } finally {
      client.close();
    }
  }

  Future<GitLfsTransferSummary> _uploadLfsObjects(
    String baseUrl,
    Iterable<GitLfsObjectRef> objects,
  ) async {
    final refs = objects.toList();
    if (refs.isEmpty) {
      return const GitLfsTransferSummary();
    }
    final client = GitLfsClient(
      remoteUrl: baseUrl,
      credentials: credentials,
      requestTimeout: requestTimeout,
    );
    try {
      return await client.upload(refs, repository.lfsStore);
    } finally {
      client.close();
    }
  }

  Future<T> _withSession<T>(
    String baseUrl,
    Future<T> Function(_GitSession session) action,
  ) async {
    final _GitSession session;
    if (isGitSshRemote(baseUrl)) {
      session = await _openSshSession(baseUrl);
    } else {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 30);
      session = _GitHttpSession(
        client: client,
        credentials: credentials,
        timeout: requestTimeout,
      );
    }
    try {
      return await action(session);
    } finally {
      session.close();
    }
  }

  Future<_GitSshSession> _openSshSession(String baseUrl) async {
    final location = parseGitSshLocation(baseUrl);
    final profile = sshProfile;
    if (profile == null) {
      throw const GitRemoteException(
        'Remote SSH butuh profil SSH. Atur remote lalu pilih profil SSH.',
      );
    }
    if (profile.host.trim().toLowerCase() != location.host.toLowerCase() ||
        profile.port != location.port) {
      throw GitRemoteException(
        'Profil SSH "{profile}" ({target}) tidak cocok dengan host remote '
        '{host}:{port}.',
        {
          'profile': profile.name,
          'target': profile.target,
          'host': location.host,
          'port': location.port,
        },
      );
    }
    final fingerprintKey = sshKnownHostKey(location.host, location.port);
    final expectedFingerprint = knownHosts[fingerprintKey];
    if (expectedFingerprint == null || expectedFingerprint.trim().isEmpty) {
      throw GitRemoteException(
        'Kunci host {host} belum diverifikasi. Buka SSH / SFTP ke host itu '
        'dulu dan setujui kuncinya sebelum memakai remote SSH.',
        {'host': '${location.host}:${location.port}'},
      );
    }

    final identities = <SSHKeyPair>[];
    if (profile.authMethod == SshAuthMethod.privateKey) {
      if (profile.privateKey.trim().isEmpty) {
        throw GitRemoteException(
          'Kunci privat profil SSH "{profile}" kosong.',
          {'profile': profile.name},
        );
      }
      try {
        identities.addAll(
          SSHKeyPair.fromPem(
            profile.privateKey,
            profile.passphrase.trim().isEmpty ? null : profile.passphrase,
          ),
        );
      } catch (error) {
        throw GitRemoteException(
            'Kunci privat SSH tidak bisa dibaca: {detail}', {
          'detail': _shortSsh(error),
        });
      }
    } else if (profile.password.trim().isEmpty) {
      throw GitRemoteException(
        'Profil SSH "{profile}" belum menyimpan kata sandi. Simpan ulang '
        'profil dengan kata sandi, atau gunakan kunci privat.',
        {'profile': profile.name},
      );
    }

    final username = location.username.trim().isEmpty
        ? profile.username
        : location.username.trim();
    SSHClient? client;
    try {
      final socket = await SSHSocket.connect(
        location.host,
        location.port,
        timeout: const Duration(seconds: 20),
      );
      client = SSHClient(
        socket,
        username: username,
        identities: identities.isEmpty ? null : identities,
        onPasswordRequest: profile.authMethod == SshAuthMethod.password
            ? () => profile.password
            : null,
        onUserInfoRequest: (request) async {
          if (profile.authMethod != SshAuthMethod.password) {
            return null;
          }
          return <String>[
            for (final prompt in request.prompts)
              prompt.echo ? username : profile.password,
          ];
        },
        onVerifyHostKey: (type, rawFingerprint) async {
          final fingerprint = utf8.decode(rawFingerprint, allowMalformed: true);
          return fingerprint == expectedFingerprint;
        },
      );
      await client.authenticated.timeout(const Duration(seconds: 30));
      return _GitSshSession(
        client: client,
        location: location,
        timeout: requestTimeout,
      );
    } catch (error) {
      client?.close();
      if (error is GitRemoteException) {
        rethrow;
      }
      throw GitRemoteException('Koneksi SSH ke remote gagal: {detail}', {
        'detail': _shortSsh(error),
      });
    }
  }

  /// Mengambil objek dan ref dari remote tanpa mengubah branch lokal.
  ///
  /// [depth] meminta riwayat sedalam itu (clone dangkal). [unshallow] meminta
  /// seluruh riwayat yang belum ada di perangkat ini, dipakai tombol "Ambil
  /// riwayat penuh". Batas `.git/shallow` lama ikut dikirim ke server.
  Future<GitFetchResult> fetch({int? depth, bool unshallow = false}) async {
    if (depth != null && depth <= 0) {
      throw const GitRemoteException('Kedalaman clone harus lebih dari 0.');
    }
    final baseUrl = await _requireUrl();
    return _withSession<GitFetchResult>(baseUrl, (session) async {
      final advertisement = await session.advertisement(baseUrl, 'upload-pack');
      final branches = advertisement.branches;
      final remoteTags = advertisement.tags;
      final existingShallow = (await repository.shallowCommits()).toList()
        ..sort();
      final deepening = unshallow || depth != null;
      final wants = <String>[];
      final wantSet = <String>{};
      Future<void> addWant(String hash) async {
        if (wantSet.add(hash) &&
            (deepening || !await repository.hasObject(hash))) {
          wants.add(hash);
        }
      }

      for (final hash in branches.values) {
        await addWant(hash);
      }
      for (final hash in remoteTags.values) {
        await addWant(hash);
      }

      var received = 0;
      var shallowHashes = Set<String>.of(existingShallow);
      var unshallowed = const <String>[];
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
        for (final ref in await repository.refsUnder('refs/tags/')) {
          await addHave(await repository.refHash(ref));
        }

        final request = buildUploadPackRequest(
          wants: wants,
          haves: haves,
          remoteCapabilities: advertisement.capabilities,
          shallow: existingShallow,
          depth: unshallow ? 0x7fffffff : depth,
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
        for (final hash in response.unshallow) {
          shallowHashes.remove(hash);
        }
        for (final hash in response.shallow) {
          shallowHashes.add(hash);
        }
        unshallowed = List<String>.unmodifiable(response.unshallow);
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

      if (existingShallow.isNotEmpty ||
          shallowHashes.isNotEmpty ||
          unshallowed.isNotEmpty) {
        await repository.writeShallowCommits(shallowHashes);
      }
      final finalShallow = shallowHashes.toList()..sort();
      final defaultBranch = _defaultBranchOf(advertisement, branches);
      await _updateTrackingRefs(branches, defaultBranch);
      final newTags = <String>[];
      for (final entry in remoteTags.entries) {
        final ref = 'refs/tags/${entry.key}';
        final existing = await repository.refHash(ref);
        if (existing != null) {
          // Jangan menimpa tag lokal yang sudah ada; pengguna bisa push paksa
          // atau menghapusnya secara sadar.
          continue;
        }
        await repository.writeRef(ref, entry.value);
        newTags.add(entry.key);
      }
      return GitFetchResult(
        defaultBranch: defaultBranch,
        branches: Map<String, String>.unmodifiable(branches),
        receivedObjects: received,
        tags: Map<String, String>.unmodifiable(remoteTags),
        newTags: List<String>.unmodifiable(newTags),
        shallow: List<String>.unmodifiable(finalShallow),
        unshallowed: unshallowed,
      );
    });
  }

  /// Menarik perubahan remote ke branch aktif.
  ///
  /// Fast-forward dipakai kalau memungkinkan. Kalau branch lokal dan remote
  /// divergen, perubahan digabung dengan merge tiga arah; konflik dikembalikan
  /// di [GitPullResult.conflicts] untuk diselesaikan manual.
  Future<GitPullResult> pull() async {
    if (await repository.mergeState() != null) {
      throw const GitRemoteException(
        'Masih ada merge yang belum diselesaikan. Selesaikan konflik lalu '
        'commit, atau batalkan merge dulu sebelum pull.',
      );
    }
    final fetched = await fetch();
    final branch = await repository.currentBranch();
    if (branch == 'HEAD terlepas') {
      throw const GitRemoteException(
        'HEAD sedang terlepas. Pindah ke branch lokal dulu sebelum pull.',
      );
    }
    final baseUrl = await _requireUrl();
    final remoteHash = fetched.branches[branch];
    if (remoteHash == null) {
      throw GitRemoteException(
        'Branch {branch} tidak ada di remote {remote}.',
        {'branch': branch, 'remote': name},
      );
    }
    var lfsSummary = const GitLfsTransferSummary();
    String? lfsError;
    try {
      final lfsRefs = await repository.lfsObjectsInCommit(remoteHash);
      lfsSummary = await _downloadLfsObjects(baseUrl, lfsRefs);
    } catch (error) {
      // Pull Git tetap dilanjutkan; file LFS yang belum terunduh tetap berupa
      // pointer dan bisa diunduh ulang dari editor.
      lfsError = '$error';
    }
    final local = await repository.headCommit();
    if (local == remoteHash) {
      await repository.restoreLfsObjects();
      return GitPullResult(
        fetch: fetched,
        branch: branch,
        oldHash: local,
        newHash: remoteHash,
        fastForwarded: false,
        alreadyUpToDate: true,
        localAhead: false,
        downloadedLfsObjects: lfsSummary.downloaded,
        downloadedLfsBytes: lfsSummary.bytes,
        lfsError: lfsError,
      );
    }
    if (local == null || await repository.isAncestor(local, remoteHash)) {
      await repository.fastForwardTo(remoteHash);
      await repository.restoreLfsObjects();
      return GitPullResult(
        fetch: fetched,
        branch: branch,
        oldHash: local,
        newHash: remoteHash,
        fastForwarded: true,
        alreadyUpToDate: false,
        localAhead: false,
        downloadedLfsObjects: lfsSummary.downloaded,
        downloadedLfsBytes: lfsSummary.bytes,
        lfsError: lfsError,
      );
    }
    if (await repository.isAncestor(remoteHash, local)) {
      await repository.restoreLfsObjects();
      return GitPullResult(
        fetch: fetched,
        branch: branch,
        oldHash: local,
        newHash: remoteHash,
        fastForwarded: false,
        alreadyUpToDate: false,
        localAhead: true,
        downloadedLfsObjects: lfsSummary.downloaded,
        downloadedLfsBytes: lfsSummary.bytes,
        lfsError: lfsError,
      );
    }
    final mergeResult = await repository.merge(
      remoteHash,
      message: "Merge remote-tracking branch '$name/$branch'",
      otherLabel: '$name/$branch',
    );
    return GitPullResult(
      fetch: fetched,
      branch: branch,
      oldHash: local,
      newHash: mergeResult.commitHash ?? local,
      fastForwarded: false,
      alreadyUpToDate: mergeResult.alreadyUpToDate,
      localAhead: false,
      merged: mergeResult.merged,
      conflicted: mergeResult.conflicted,
      conflicts: mergeResult.conflicts,
      commitHash: mergeResult.commitHash,
      downloadedLfsObjects: lfsSummary.downloaded,
      downloadedLfsBytes: lfsSummary.bytes,
      lfsError: lfsError,
    );
  }

  /// Mengirim commit branch aktif ke remote lalu memperbarui ref tracking.
  Future<GitPushResult> push({bool force = false}) async {
    if (await repository.mergeState() != null) {
      throw const GitRemoteException(
        'Masih ada merge yang belum diselesaikan. Selesaikan konflik lalu '
        'commit, atau batalkan merge dulu sebelum push.',
      );
    }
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
    return _withSession<GitPushResult>(baseUrl, (session) async {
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

      final shallow = await repository.shallowCommits();
      final known = <String>{};
      for (final hash in advertisement.refs.values.toSet()) {
        if (await repository.hasObject(hash)) {
          known.addAll(
            await _reachableHashes(
              repository,
              <String>[hash],
              shallow: shallow,
            ),
          );
        }
      }
      final lfsRefs = await repository.lfsObjectsInObjects(
        <String>[head],
        exclude: known,
      );
      final lfsSummary = await _uploadLfsObjects(baseUrl, lfsRefs);
      final objects = await _objectsToSend(
        repository,
        head,
        known,
        shallow: shallow,
      );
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
        uploadedLfsObjects: lfsSummary.uploaded,
        uploadedLfsBytes: lfsSummary.bytes,
      );
    });
  }

  /// Mengirim satu tag lokal ke remote.
  ///
  /// Tag yang sudah ada di remote dengan isi sama dianggap selesai. Tag
  /// dengan nama sama tetapi isi berbeda ditolak kecuali [force] bernilai
  /// `true`, supaya tag yang sudah dirilis tidak tertimpa tanpa sengaja.
  Future<GitTagPushResult> pushTag(String tagName, {bool force = false}) async {
    final cleanName = tagName.trim();
    final nameError = GitRepository.tagNameError(cleanName);
    if (nameError != null) {
      throw GitRemoteException(nameError);
    }
    final ref = 'refs/tags/$cleanName';
    final localHash = await repository.refHash(ref);
    if (localHash == null) {
      throw GitRemoteException(
        'Tag "{name}" tidak ditemukan',
        {'name': cleanName},
      );
    }
    final baseUrl = await _requireUrl();
    return _withSession<GitTagPushResult>(baseUrl, (session) async {
      final advertisement = await session.advertisement(
        baseUrl,
        'receive-pack',
      );
      final oldHash = advertisement.refs[ref];
      if (oldHash == localHash) {
        return GitTagPushResult(
          tag: cleanName,
          oldHash: oldHash,
          newHash: localHash,
          alreadyUpToDate: true,
          created: false,
          sentObjects: 0,
        );
      }
      if (oldHash != null && !force) {
        throw GitRemoteException(
          'Push tag ditolak: tag "{name}" sudah ada di remote dengan isi '
          'berbeda. Hapus tag lama di remote dulu atau gunakan push paksa.',
          {'name': cleanName},
        );
      }
      final shallow = await repository.shallowCommits();
      final known = <String>{};
      for (final hash in advertisement.refs.values.toSet()) {
        if (await repository.hasObject(hash)) {
          known.addAll(
            await _reachableHashes(
              repository,
              <String>[hash],
              shallow: shallow,
            ),
          );
        }
      }
      final lfsRefs = await repository.lfsObjectsInObjects(
        <String>[localHash],
        exclude: known,
      );
      final lfsSummary = await _uploadLfsObjects(baseUrl, lfsRefs);
      final objects = await _objectsToSend(
        repository,
        localHash,
        known,
        shallow: shallow,
      );
      final pack = encodePackfile(objects);
      final capabilities = <String>[];
      if (advertisement.capabilities.contains('report-status')) {
        capabilities.add('report-status');
      }
      final body = buildReceivePackRequest(
        oldHash: oldHash ?? kZeroGitHash,
        newHash: localHash,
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
      return GitTagPushResult(
        tag: cleanName,
        oldHash: oldHash,
        newHash: localHash,
        alreadyUpToDate: false,
        created: oldHash == null,
        sentObjects: objects.length,
        uploadedLfsObjects: lfsSummary.uploaded,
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
  SshProfile? sshProfile,
  Map<String, String> knownHosts = const <String, String>{},
  Duration requestTimeout = const Duration(minutes: 5),
  int? depth,
}) async {
  if (depth != null && depth <= 0) {
    throw const GitRemoteException('Kedalaman clone harus lebih dari 0.');
  }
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
    sshProfile: sshProfile,
    knownHosts: knownHosts,
    requestTimeout: requestTimeout,
  );
  final fetched = await remote.fetch(depth: depth);
  final branches = fetched.branches;
  if (branches.isEmpty) {
    return GitCloneResult(
      repository: repository,
      branch: await repository.currentBranch(),
      isEmpty: true,
      receivedObjects: fetched.receivedObjects,
      shallow: fetched.shallow,
    );
  }
  final branch = fetched.defaultBranch;
  final hash = branches[branch]!;
  var lfsSummary = const GitLfsTransferSummary();
  String? lfsError;
  try {
    final lfsRefs = await repository.lfsObjectsInCommit(hash);
    lfsSummary = await remote._downloadLfsObjects(normalized, lfsRefs);
  } catch (error) {
    // Clone tetap berhasil; file LFS yang gagal diunduh tetap pointer dan bisa
    // diunduh ulang dari editor.
    lfsError = '$error';
  }
  await repository.checkoutCloneBranch(branch, hash);
  if (lfsSummary.downloaded > 0) {
    await repository.restoreLfsObjects();
  }
  return GitCloneResult(
    repository: repository,
    branch: branch,
    isEmpty: false,
    receivedObjects: fetched.receivedObjects,
    shallow: fetched.shallow,
    downloadedLfsObjects: lfsSummary.downloaded,
    downloadedLfsBytes: lfsSummary.bytes,
    lfsError: lfsError,
  );
}

Future<Set<String>> _reachableHashes(
  GitRepository repository,
  Iterable<String> starts, {
  Set<String> shallow = const <String>{},
}) async {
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
    stack.addAll(_childrenOf(object, shallowCommit: shallow.contains(hash)));
  }
  return visited;
}

Future<List<GitRawObject>> _objectsToSend(
  GitRepository repository,
  String head,
  Set<String> known, {
  Set<String> shallow = const <String>{},
}) async {
  final objects = <GitRawObject>[];
  final visited = <String>{};
  final stack = <String>[head];
  while (stack.isNotEmpty) {
    final hash = stack.removeLast();
    if (known.contains(hash) || !visited.add(hash)) {
      continue;
    }
    if (!await repository.hasObject(hash)) {
      continue;
    }
    final object = await repository.readRawObject(hash);
    objects.add(object);
    stack.addAll(_childrenOf(object, shallowCommit: shallow.contains(hash)));
  }
  return objects;
}

List<String> _childrenOf(GitRawObject object, {bool shallowCommit = false}) {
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
      } else if (!shallowCommit && line.startsWith('parent ')) {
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

abstract class _GitSession {
  Future<GitRefAdvertisement> advertisement(String baseUrl, String service);

  Future<Uint8List> post(
    String baseUrl,
    String service,
    Uint8List body, {
    required int maxResponseBytes,
  });

  void close();
}

class _GitHttpSession implements _GitSession {
  _GitHttpSession({
    required this.client,
    required this.credentials,
    required this.timeout,
  });

  final HttpClient client;
  final GitRemoteCredentials credentials;
  final Duration timeout;

  @override
  void close() {
    client.close(force: true);
  }

  @override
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

  @override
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
        request.headers.set(HttpHeaders.userAgentHeader, 'Ncode/1.46.0');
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

String _shortSsh(Object error) {
  var text = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length > 180) {
    text = '${text.substring(0, 180)}…';
  }
  return text;
}

/// Sesi Git smart protocol v0 lewat satu kanal exec SSH.
///
/// Perintah `git-upload-pack` / `git-receive-pack` dijalankan di server, lalu
/// iklan ref dibaca sampai pkt-line flush sebelum request dikirim ke stdin.
class _GitSshSession implements _GitSession {
  _GitSshSession({
    required this.client,
    required this.location,
    required this.timeout,
  });

  final SSHClient client;
  final GitSshLocation location;
  final Duration timeout;

  SSHSession? _session;
  StreamIterator<Uint8List>? _stdout;
  StreamSubscription<Uint8List>? _stderrSub;
  final BytesBuilder _stderr = BytesBuilder(copy: false);
  String? _service;
  Uint8List _leftover = Uint8List(0);
  bool _closed = false;

  @override
  Future<GitRefAdvertisement> advertisement(
    String baseUrl,
    String service,
  ) async {
    final session = await _start(service);
    final builder = BytesBuilder(copy: false);
    if (_leftover.isNotEmpty) {
      builder.add(_leftover);
      _leftover = Uint8List(0);
    }
    var buffer = builder.toBytes();
    var end = _advertisementEnd(buffer);
    while (end == null) {
      final bool hasNext;
      try {
        hasNext = await _stdout!.moveNext().timeout(timeout);
      } on TimeoutException {
        throw const GitRemoteException(
          'Koneksi ke remote habis waktu. Periksa jaringan lalu coba lagi.',
        );
      }
      if (!hasNext) {
        await _waitDone(session);
        final detail = _stderrText();
        if (detail.isNotEmpty) {
          throw GitRemoteException(
            'Remote Git SSH menolak permintaan: {detail}',
            {'detail': detail},
          );
        }
        throw const GitRemoteException(
          'Remote Git SSH tidak mengirim iklan ref.',
        );
      }
      builder.add(_stdout!.current);
      if (builder.length > GitRemote._maxAdvertisementBytes) {
        throw const GitRemoteException(
          'Balasan remote terlalu besar untuk diproses.',
        );
      }
      buffer = builder.toBytes();
      end = _advertisementEnd(buffer);
    }
    final advertisement = Uint8List.sublistView(buffer, 0, end);
    if (buffer.length > end) {
      _leftover = Uint8List.fromList(buffer.sublist(end));
    }
    return parseAdvertisement(advertisement, expectedService: 'git-$service');
  }

  @override
  Future<Uint8List> post(
    String baseUrl,
    String service,
    Uint8List body, {
    required int maxResponseBytes,
  }) async {
    final session = _session;
    if (session == null || _service != service) {
      throw const GitRemoteException(
        'Sesi SSH Git belum siap untuk permintaan ini.',
      );
    }
    final builder = BytesBuilder(copy: false);
    if (_leftover.isNotEmpty) {
      builder.add(_leftover);
      _leftover = Uint8List(0);
    }
    var total = builder.length;
    final reading = () async {
      while (await _stdout!.moveNext()) {
        final chunk = _stdout!.current;
        total += chunk.length;
        if (total > maxResponseBytes) {
          throw const GitRemoteException(
            'Balasan remote terlalu besar untuk diproses.',
          );
        }
        builder.add(chunk);
      }
    }();
    final writing = () async {
      try {
        session.stdin.add(body);
        await session.stdin.close();
      } catch (_) {
        // Server bisa menutup kanal lebih dulu; error sebenarnya dibaca dari
        // stdout/stderr di bawah.
      }
    }();
    try {
      await Future.wait<void>(
        <Future<void>>[reading, writing],
      ).timeout(timeout);
    } on GitRemoteException {
      rethrow;
    } on TimeoutException {
      throw const GitRemoteException(
        'Koneksi ke remote habis waktu. Periksa jaringan lalu coba lagi.',
      );
    } catch (error) {
      final detail = _stderrText();
      throw GitRemoteException(
        detail.isEmpty
            ? 'Komunikasi dengan remote gagal: {detail}'
            : 'Remote Git SSH gagal: {detail}',
        {'detail': detail.isEmpty ? _shortSsh(error) : detail},
      );
    }
    await _waitDone(session);
    final stderrText = _stderrText();
    final exitCode = session.exitCode;
    if (exitCode != null && exitCode != 0) {
      throw GitRemoteException(
        'Perintah Git di server SSH gagal (kode {code}): {detail}',
        {
          'code': exitCode,
          'detail': stderrText.isEmpty ? 'tanpa pesan' : stderrText,
        },
      );
    }
    if (builder.isEmpty && stderrText.isNotEmpty && exitCode == null) {
      throw GitRemoteException(
        'Remote Git SSH gagal: {detail}',
        {'detail': stderrText},
      );
    }
    return builder.takeBytes();
  }

  Future<SSHSession> _start(String service) async {
    final existing = _session;
    if (existing != null) {
      if (_service != service) {
        throw const GitRemoteException(
          'Sesi SSH Git tidak sesuai dengan layanan remote.',
        );
      }
      return existing;
    }
    final command = 'git-$service ${shellQuoteGitArgument(location.path)}';
    late SSHSession session;
    try {
      session = await client.execute(command).timeout(timeout);
    } on TimeoutException {
      throw const GitRemoteException(
        'Koneksi ke remote habis waktu. Periksa jaringan lalu coba lagi.',
      );
    } catch (error) {
      throw GitRemoteException(
        'Gagal menjalankan git di server SSH: {detail}',
        {'detail': _shortSsh(error)},
      );
    }
    _session = session;
    _service = service;
    _stdout = StreamIterator<Uint8List>(session.stdout);
    _stderrSub = session.stderr.listen(_stderr.add, onError: (_) {});
    return session;
  }

  int? _advertisementEnd(Uint8List bytes) {
    var offset = 0;
    while (true) {
      if (offset + 4 > bytes.length) {
        return null;
      }
      var length = 0;
      for (var index = 0; index < 4; index++) {
        final byte = bytes[offset + index];
        final digit = byte >= 0x30 && byte <= 0x39
            ? byte - 0x30
            : byte >= 0x61 && byte <= 0x66
                ? byte - 0x61 + 10
                : byte >= 0x41 && byte <= 0x46
                    ? byte - 0x41 + 10
                    : -1;
        if (digit < 0) {
          throw const GitProtocolException(
            'Balasan Git tidak valid: {detail}',
            {'detail': 'panjang pkt-line bukan hex'},
          );
        }
        length = (length << 4) | digit;
      }
      if (length == 0) {
        return offset + 4;
      }
      if (length == 1 || length == 2) {
        offset += 4;
        continue;
      }
      if (length < 4) {
        throw const GitProtocolException(
          'Balasan Git tidak valid: {detail}',
          {'detail': 'panjang pkt-line tidak valid'},
        );
      }
      if (offset + length > bytes.length) {
        return null;
      }
      offset += length;
    }
  }

  Future<void> _waitDone(SSHSession session) async {
    try {
      await session.done.timeout(const Duration(seconds: 5));
    } catch (_) {
      // Kanal akan ditutup oleh close(); jangan menahan hasil yang sudah ada.
    }
  }

  String _stderrText() =>
      utf8.decode(_stderr.toBytes(), allowMalformed: true).trim();

  @override
  void close() {
    if (_closed) {
      return;
    }
    _closed = true;
    _stderrSub?.cancel();
    final iterator = _stdout;
    if (iterator != null) {
      unawaited(iterator.cancel());
    }
    _session?.close();
    client.close();
  }
}
