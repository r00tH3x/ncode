import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'git_lfs.dart';
import 'git_remote_protocol.dart';

/// Ringkasan transfer objek Git LFS.
class GitLfsTransferSummary {
  const GitLfsTransferSummary({
    this.downloaded = 0,
    this.uploaded = 0,
    this.skipped = 0,
    this.bytes = 0,
  });

  /// Jumlah objek yang benar-benar diunduh/diunggah pada operasi ini.
  final int downloaded;
  final int uploaded;

  /// Jumlah objek yang sudah tersedia di sisi tujuan.
  final int skipped;

  /// Total byte yang ditransfer.
  final int bytes;
}

/// Satu aksi transfer LFS dari balasan batch API.
class GitLfsAction {
  const GitLfsAction({
    required this.href,
    this.headers = const <String, String>{},
  });

  final String href;
  final Map<String, String> headers;
}

/// Satu kunci file Git LFS di server (setara `git lfs locks`).
class GitLfsLock {
  const GitLfsLock({
    required this.id,
    required this.path,
    this.owner = '',
    this.lockedAt,
  });

  factory GitLfsLock.fromJson(Map<dynamic, dynamic> json) {
    final rawTime = json['locked_at'];
    final rawOwner = json['owner'];
    final owner =
        rawOwner is Map ? '${rawOwner['name'] ?? ''}' : '${rawOwner ?? ''}';
    return GitLfsLock(
      id: '${json['id'] ?? ''}'.trim(),
      path: '${json['path'] ?? ''}'.trim(),
      owner: owner.trim(),
      lockedAt: rawTime is String ? DateTime.tryParse(rawTime) : null,
    );
  }

  final String id;
  final String path;
  final String owner;
  final DateTime? lockedAt;
}

class _GitLfsBatchObject {
  const _GitLfsBatchObject({
    required this.ref,
    this.actions = const <String, GitLfsAction>{},
    this.errorCode,
    this.errorMessage,
  });

  final GitLfsObjectRef ref;
  final Map<String, GitLfsAction> actions;
  final String? errorCode;
  final String? errorMessage;
}

class _GitLfsBatchResult {
  const _GitLfsBatchResult(this.objects);

  final List<_GitLfsBatchObject> objects;
}

/// Klien Git LFS batch API (`<remote>/info/lfs/objects/batch`).
///
/// Token hanya dikirim ke endpoint batch milik remote. Aksi unduh/unggah
/// memakai URL dan header dari server (biasanya penyimpanan objek
/// terpisah/pre-signed); kredensial remote tidak ikut dikirim ke URL aksi.
class GitLfsClient {
  GitLfsClient({
    required this.remoteUrl,
    this.credentials = const GitRemoteCredentials(),
    this.requestTimeout = const Duration(minutes: 5),
    HttpClient? client,
  })  : _client = client ??
            (HttpClient()..connectionTimeout = const Duration(seconds: 30)),
        _ownsClient = client == null;

  final String remoteUrl;
  final GitRemoteCredentials credentials;
  final Duration requestTimeout;
  final HttpClient _client;
  final bool _ownsClient;

  static const String _mediaType = 'application/vnd.git-lfs+json';
  static const int _maxBatchResponseBytes = 16 * 1024 * 1024;
  static const int _batchSize = 100;

  /// Endpoint batch API untuk URL remote HTTP(S) atau SSH.
  ///
  /// Remote SSH memakai host yang sama lewat HTTPS; Git LFS di server Git
  /// umumnya dilayani di host HTTP(S) yang sama dengan halaman repositori.
  static Uri batchUriForRemote(String remoteInput) {
    final normalized = normalizeGitRemoteUrl(remoteInput);
    if (isGitSshRemote(normalized)) {
      final location = parseGitSshLocation(normalized);
      var path = location.path.replaceAll('\\', '/');
      if (!path.startsWith('/')) {
        path = '/$path';
      }
      return Uri(
        scheme: 'https',
        host: location.host,
        path: '$path/info/lfs/objects/batch',
      );
    }
    final uri = Uri.parse(normalized);
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw const GitRemoteException(
        'Remote ini tidak mendukung Git LFS lewat HTTP(S).',
      );
    }
    return uri.replace(
      path: '${uri.path}/info/lfs/objects/batch',
      query: null,
      fragment: null,
    );
  }

  Uri get batchUri => batchUriForRemote(remoteUrl);

  /// Endpoint lock API (`<remote>/info/lfs/locks`).
  static Uri locksUriForRemote(String remoteInput) {
    final batch = batchUriForRemote(remoteInput);
    return batch.replace(
      path: batch.path.replaceFirst(RegExp(r'/objects/batch$'), '/locks'),
    );
  }

  Uri get locksUri => locksUriForRemote(remoteUrl);

  void close() {
    if (_ownsClient) {
      _client.close(force: true);
    }
  }

  /// Mengunduh semua [objects] yang belum ada/valid di [store].
  Future<GitLfsTransferSummary> download(
    Iterable<GitLfsObjectRef> objects,
    GitLfsObjectStore store,
  ) async {
    final unique = _uniqueRefs(objects);
    if (unique.isEmpty) {
      return const GitLfsTransferSummary();
    }
    final missing = <GitLfsObjectRef>[];
    var skipped = 0;
    for (final ref in unique) {
      if (await store.hasValid(ref)) {
        skipped++;
      } else {
        missing.add(ref);
      }
    }
    if (missing.isEmpty) {
      return GitLfsTransferSummary(skipped: skipped);
    }

    var downloaded = 0;
    var bytes = 0;
    for (final chunk in _chunks(missing)) {
      final batch = await _batch('download', chunk);
      final byDigest = <String, _GitLfsBatchObject>{
        for (final item in batch.objects) item.ref.digest: item,
      };
      for (final ref in chunk) {
        final item = byDigest[ref.digest];
        if (item == null) {
          throw GitRemoteException(
            'Server Git LFS tidak mengembalikan aksi untuk objek {oid}.',
            <String, Object?>{'oid': ref.oid},
          );
        }
        _throwIfBatchError(item);
        final action = item.actions['download'];
        if (action == null) {
          throw GitRemoteException(
            'Server Git LFS tidak menyediakan aksi unduh untuk objek {oid}.',
            <String, Object?>{'oid': ref.oid},
          );
        }
        final response = await _send(
          method: 'GET',
          uri: _resolveActionUri(action.href),
          headers: Map<String, String>.of(action.headers),
          includeRemoteAuth: false,
          maxResponseBytes: ref.size + 1024 * 1024,
        );
        final data = response.bytes;
        if (data.length != ref.size) {
          throw GitRemoteException(
            'Ukuran objek LFS {oid} tidak cocok saat diunduh '
            '({actual} != {expected}).',
            <String, Object?>{
              'oid': ref.oid,
              'actual': data.length,
              'expected': ref.size,
            },
          );
        }
        if (sha256.convert(data).toString() != ref.digest) {
          throw GitRemoteException(
            'Hash objek LFS {oid} tidak cocok setelah diunduh.',
            <String, Object?>{'oid': ref.oid},
          );
        }
        await store.writeVerified(ref, data);
        downloaded++;
        bytes += data.length;
      }
    }
    return GitLfsTransferSummary(
      downloaded: downloaded,
      skipped: skipped,
      bytes: bytes,
    );
  }

  /// Mengunggah semua [objects] yang belum ada di server.
  Future<GitLfsTransferSummary> upload(
    Iterable<GitLfsObjectRef> objects,
    GitLfsObjectStore store,
  ) async {
    final unique = _uniqueRefs(objects);
    if (unique.isEmpty) {
      return const GitLfsTransferSummary();
    }
    final payloads = <String, Uint8List>{};
    for (final ref in unique) {
      final bytes = await store.readValid(ref);
      if (bytes == null) {
        throw GitRemoteException(
          'Objek LFS {oid} belum ada di perangkat. Pull atau unduh isi LFS '
          'dulu sebelum push.',
          <String, Object?>{'oid': ref.oid},
        );
      }
      payloads[ref.digest] = bytes;
    }

    var uploaded = 0;
    var skipped = 0;
    var bytesSent = 0;
    for (final chunk in _chunks(unique)) {
      final batch = await _batch('upload', chunk);
      final byDigest = <String, _GitLfsBatchObject>{
        for (final item in batch.objects) item.ref.digest: item,
      };
      for (final ref in chunk) {
        final item = byDigest[ref.digest];
        if (item == null) {
          throw GitRemoteException(
            'Server Git LFS tidak mengembalikan aksi untuk objek {oid}.',
            <String, Object?>{'oid': ref.oid},
          );
        }
        _throwIfBatchError(item);
        final upload = item.actions['upload'];
        if (upload == null) {
          // Server menganggap objek sudah ada.
          skipped++;
          continue;
        }
        final data = payloads[ref.digest]!;
        final headers = Map<String, String>.of(upload.headers);
        if (!headers.keys.any(
          (key) => key.toLowerCase() == HttpHeaders.contentTypeHeader,
        )) {
          headers[HttpHeaders.contentTypeHeader] = 'application/octet-stream';
        }
        await _send(
          method: 'PUT',
          uri: _resolveActionUri(upload.href),
          headers: headers,
          body: data,
          includeRemoteAuth: false,
          acceptedStatuses: const <int>{200, 201, 204},
        );
        final verify = item.actions['verify'];
        if (verify != null) {
          await _verify(verify, ref);
        }
        uploaded++;
        bytesSent += data.length;
      }
    }
    return GitLfsTransferSummary(
      uploaded: uploaded,
      skipped: skipped,
      bytes: bytesSent,
    );
  }

  /// Semua kunci LFS di remote (mengikuti `next_cursor` sampai habis).
  Future<List<GitLfsLock>> listLocks({String? path, String? ref}) async {
    final locks = <GitLfsLock>[];
    String? cursor;
    for (var page = 0; page < 20; page++) {
      final query = <String, String>{
        if (path != null && path.trim().isNotEmpty) 'path': path.trim(),
        if (ref != null && ref.trim().isNotEmpty) 'ref': ref.trim(),
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      };
      final uri = locksUri.replace(
        queryParameters: query.isEmpty ? null : query,
      );
      final response = await _send(
        method: 'GET',
        uri: uri,
        headers: const <String, String>{
          HttpHeaders.acceptHeader: _mediaType,
        },
        includeRemoteAuth: true,
        maxResponseBytes: _maxBatchResponseBytes,
      );
      final decoded = _decodeJson(response.bytes);
      if (decoded is! Map) {
        throw const GitRemoteException(
          'Balasan daftar kunci Git LFS tidak valid.',
        );
      }
      final rawLocks = decoded['locks'];
      if (rawLocks is List) {
        for (final raw in rawLocks) {
          if (raw is Map) {
            final lock = GitLfsLock.fromJson(raw);
            if (lock.id.isNotEmpty || lock.path.isNotEmpty) {
              locks.add(lock);
            }
          }
        }
      }
      final next = decoded['next_cursor'];
      if (next is! String || next.trim().isEmpty) {
        break;
      }
      cursor = next.trim();
    }
    return locks;
  }

  /// Mengunci satu file LFS di remote (setara `git lfs lock`).
  Future<GitLfsLock> createLock(String path, {String? ref}) async {
    final cleanPath = path.trim();
    if (cleanPath.isEmpty) {
      throw const GitRemoteException(
        'Path file yang akan dikunci tidak boleh kosong.',
      );
    }
    final body = utf8.encode(
      jsonEncode(<String, Object?>{
        'path': cleanPath,
        if (ref != null && ref.trim().isNotEmpty) 'ref': ref.trim(),
      }),
    );
    final response = await _send(
      method: 'POST',
      uri: locksUri,
      headers: const <String, String>{
        HttpHeaders.acceptHeader: _mediaType,
        HttpHeaders.contentTypeHeader: _mediaType,
      },
      body: Uint8List.fromList(body),
      includeRemoteAuth: true,
      acceptedStatuses: const <int>{200, 201, 409},
    );
    if (response.status == 409) {
      var detail = '';
      try {
        final decoded = jsonDecode(utf8.decode(response.bytes));
        if (decoded is Map) {
          final lock = decoded['lock'];
          final message = decoded['message'];
          if (lock is Map && lock['owner'] is Map) {
            final owner = (lock['owner'] as Map)['name'];
            if (owner is String && owner.trim().isNotEmpty) {
              detail = ', pemilik: ${owner.trim()}';
            }
          } else if (message is String && message.trim().isNotEmpty) {
            detail = ': ${message.trim()}';
          }
        }
      } catch (_) {
        // Pakai pesan bawaan kalau balasan bukan JSON.
      }
      throw GitRemoteException(
        'File {path} sudah dikunci di remote{detail}.',
        <String, Object?>{'path': cleanPath, 'detail': detail},
      );
    }
    final decoded = _decodeJson(response.bytes);
    final rawLock = decoded is Map ? decoded['lock'] : null;
    if (rawLock is! Map) {
      throw const GitRemoteException(
        'Server Git LFS tidak mengembalikan data kunci.',
      );
    }
    final lock = GitLfsLock.fromJson(rawLock);
    if (lock.id.isEmpty || lock.path.isEmpty) {
      throw const GitRemoteException(
        'Data kunci Git LFS dari server tidak lengkap.',
      );
    }
    return lock;
  }

  /// Membuka kunci LFS (setara `git lfs unlock`, dengan [force] bila perlu).
  Future<void> unlock(String id, {bool force = false}) async {
    final cleanId = id.trim();
    if (cleanId.isEmpty) {
      throw const GitRemoteException('ID kunci Git LFS tidak boleh kosong.');
    }
    final uri = locksUri.replace(
      path: '${locksUri.path}/${Uri.encodeComponent(cleanId)}/unlock',
    );
    final body = utf8.encode(jsonEncode(<String, Object?>{'force': force}));
    await _send(
      method: 'POST',
      uri: uri,
      headers: const <String, String>{
        HttpHeaders.acceptHeader: _mediaType,
        HttpHeaders.contentTypeHeader: _mediaType,
      },
      body: Uint8List.fromList(body),
      includeRemoteAuth: true,
      acceptedStatuses: const <int>{200, 204},
    );
  }

  Future<void> _verify(GitLfsAction action, GitLfsObjectRef ref) async {
    final headers = Map<String, String>.of(action.headers);
    if (!headers.keys.any(
      (key) => key.toLowerCase() == HttpHeaders.contentTypeHeader,
    )) {
      headers[HttpHeaders.contentTypeHeader] = _mediaType;
    }
    final response = await _send(
      method: 'POST',
      uri: _resolveActionUri(action.href),
      headers: headers,
      body: Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, Object?>{
            'oid': ref.oid,
            'size': ref.size,
          }),
        ),
      ),
      includeRemoteAuth: false,
      acceptedStatuses: const <int>{200, 204, 422},
    );
    if (response.status == 422) {
      String? detail;
      if (response.bytes.isNotEmpty) {
        try {
          final decoded = jsonDecode(utf8.decode(response.bytes));
          if (decoded is Map && decoded['message'] is String) {
            final message = (decoded['message'] as String).trim();
            if (message.isNotEmpty) {
              detail = message;
            }
          }
        } catch (_) {
          // Pakai detail bawaan kalau balasan bukan JSON.
        }
      }
      throw GitRemoteException(
        'Verifikasi objek LFS {oid} ditolak server: {detail}',
        <String, Object?>{'oid': ref.oid, 'detail': detail ?? 'HTTP 422'},
      );
    }
    if (response.bytes.isEmpty) {
      return;
    }
    final decoded = _decodeJson(response.bytes);
    if (decoded is Map) {
      final message = decoded['message'];
      if (message is String && message.trim().isNotEmpty) {
        throw GitRemoteException(
          'Verifikasi objek LFS {oid} ditolak server: {detail}',
          <String, Object?>{'oid': ref.oid, 'detail': message},
        );
      }
    }
  }

  Future<_GitLfsBatchResult> _batch(
    String operation,
    List<GitLfsObjectRef> objects,
  ) async {
    final body = utf8.encode(
      jsonEncode(<String, Object?>{
        'operation': operation,
        'transfers': const <String>['basic'],
        'objects': <Map<String, Object?>>[
          for (final ref in objects) ref.toJson(),
        ],
      }),
    );
    final response = await _send(
      method: 'POST',
      uri: batchUri,
      headers: const <String, String>{
        HttpHeaders.acceptHeader: _mediaType,
        HttpHeaders.contentTypeHeader: _mediaType,
      },
      body: Uint8List.fromList(body),
      includeRemoteAuth: true,
      maxResponseBytes: _maxBatchResponseBytes,
    );
    final decoded = _decodeJson(response.bytes);
    if (decoded is! Map) {
      throw const GitRemoteException(
        'Balasan batch Git LFS tidak valid.',
      );
    }
    final rawObjects = decoded['objects'];
    if (rawObjects is! List) {
      final message = decoded['message'];
      if (message is String && message.trim().isNotEmpty) {
        throw GitRemoteException(
          'Server Git LFS menolak permintaan: {detail}',
          <String, Object?>{'detail': message},
        );
      }
      throw const GitRemoteException(
        'Balasan batch Git LFS tidak memuat daftar objek.',
      );
    }
    final result = <_GitLfsBatchObject>[];
    for (final raw in rawObjects) {
      if (raw is! Map) {
        continue;
      }
      final oid = raw['oid'];
      final size = raw['size'];
      if (oid is! String || size is! int) {
        continue;
      }
      final digest =
          oid.startsWith('sha256:') ? oid.substring('sha256:'.length) : oid;
      if (!isValidGitLfsDigest(digest) || size < 0) {
        continue;
      }
      final actions = <String, GitLfsAction>{};
      final rawActions = raw['actions'];
      if (rawActions is Map) {
        for (final entry in rawActions.entries) {
          if (entry.key is! String || entry.value is! Map) {
            continue;
          }
          final map = entry.value as Map;
          final href = map['href'];
          if (href is! String || href.trim().isEmpty) {
            continue;
          }
          final headers = <String, String>{};
          final rawHeaders = map['header'];
          if (rawHeaders is Map) {
            for (final header in rawHeaders.entries) {
              if (header.key is String && header.value is String) {
                headers[header.key as String] = header.value as String;
              }
            }
          }
          actions[entry.key as String] = GitLfsAction(
            href: href,
            headers: headers,
          );
        }
      }
      String? errorCode;
      String? errorMessage;
      final rawError = raw['error'];
      if (rawError is Map) {
        final code = rawError['code'];
        final message = rawError['message'];
        errorCode = code is String || code is num ? '$code' : null;
        errorMessage = message is String ? message : null;
      }
      result.add(
        _GitLfsBatchObject(
          ref: GitLfsObjectRef(digest: digest, size: size),
          actions: actions,
          errorCode: errorCode,
          errorMessage: errorMessage,
        ),
      );
    }
    return _GitLfsBatchResult(result);
  }

  void _throwIfBatchError(_GitLfsBatchObject item) {
    if (item.errorCode == null && item.errorMessage == null) {
      return;
    }
    final detail = item.errorMessage?.trim().isNotEmpty == true
        ? item.errorMessage!
        : (item.errorCode ?? 'unknown');
    throw GitRemoteException(
      'Objek LFS {oid} ditolak server ({code}): {detail}',
      <String, Object?>{
        'oid': item.ref.oid,
        'code': item.errorCode ?? 'error',
        'detail': detail,
      },
    );
  }

  Uri _resolveActionUri(String href) {
    final base = batchUri;
    final parsed = Uri.tryParse(href);
    if (parsed == null) {
      throw GitRemoteException(
        'Server Git LFS mengembalikan URL aksi tidak valid: {href}',
        <String, Object?>{'href': href},
      );
    }
    return base.resolveUri(parsed);
  }

  List<GitLfsObjectRef> _uniqueRefs(Iterable<GitLfsObjectRef> objects) {
    final unique = <String, GitLfsObjectRef>{};
    for (final ref in objects) {
      if (ref.isValid) {
        unique.putIfAbsent(ref.digest, () => ref);
      }
    }
    return unique.values.toList();
  }

  Iterable<List<GitLfsObjectRef>> _chunks(List<GitLfsObjectRef> items) sync* {
    for (var offset = 0; offset < items.length; offset += _batchSize) {
      final end = offset + _batchSize < items.length
          ? offset + _batchSize
          : items.length;
      yield items.sublist(offset, end);
    }
  }

  dynamic _decodeJson(Uint8List bytes) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const GitRemoteException(
        'Balasan server Git LFS bukan JSON yang valid.',
      );
    }
  }

  static const Set<String> _safeCrossOriginHeaders = <String>{
    'user-agent',
    'accept',
    'content-type',
  };

  Future<_GitLfsHttpResponse> _send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required bool includeRemoteAuth,
    Set<int> acceptedStatuses = const <int>{200},
    int maxResponseBytes = 1024 * 1024 * 1024,
  }) async {
    var baseHeaders = <String, String>{
      HttpHeaders.userAgentHeader: 'Ncode/1.45.1',
      ...headers,
    };
    if (includeRemoteAuth) {
      final auth = credentials.authorizationHeader;
      if (auth != null) {
        baseHeaders[HttpHeaders.authorizationHeader] = auth;
      }
    }
    try {
      var current = uri;
      var activeHeaders = Map<String, String>.of(baseHeaders);
      for (var hop = 0; hop <= 5; hop++) {
        final request = await _client
            .openUrl(method, current)
            .timeout(const Duration(seconds: 40));
        request.followRedirects = false;
        activeHeaders.forEach(request.headers.set);
        if (body != null) {
          request.contentLength = body.length;
          request.add(body);
        }
        final response = await request.close().timeout(requestTimeout);
        final status = response.statusCode;
        if (_isRedirect(status)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>().catchError((_) {});
          if (location == null) {
            throw GitRemoteException(
              'Server Git LFS mengalihkan permintaan tanpa alamat tujuan '
              '(HTTP {status}).',
              <String, Object?>{'status': status},
            );
          }
          final next = current.resolve(location);
          if (next.scheme != current.scheme ||
              next.host.toLowerCase() != current.host.toLowerCase() ||
              next.port != current.port) {
            // Jangan kirim token/header rahasia atau header aksi khusus server
            // ke host lain; hanya header aman yang dipertahankan.
            activeHeaders = <String, String>{
              for (final entry in activeHeaders.entries)
                if (_safeCrossOriginHeaders.contains(entry.key.toLowerCase()))
                  entry.key: entry.value,
            };
          }
          current = next;
          continue;
        }
        final bytes = await _readLimited(response, maxResponseBytes);
        if (!acceptedStatuses.contains(status)) {
          throw _httpError(status, bytes);
        }
        return _GitLfsHttpResponse(status: status, bytes: bytes);
      }
      throw const GitRemoteException(
        'Server Git LFS terlalu sering mengalihkan permintaan.',
      );
    } on GitRemoteException {
      rethrow;
    } on TimeoutException {
      throw const GitRemoteException(
        'Koneksi ke server Git LFS habis waktu. Periksa jaringan lalu coba '
        'lagi.',
      );
    } on HandshakeException catch (error) {
      throw GitRemoteException('Koneksi aman ke server Git LFS gagal: {detail}',
          <String, Object?>{'detail': _short(error)});
    } on SocketException catch (error) {
      throw GitRemoteException(
        'Tidak dapat terhubung ke server Git LFS: {detail}',
        <String, Object?>{'detail': _short(error)},
      );
    } on HttpException catch (error) {
      throw GitRemoteException(
        'Komunikasi dengan server Git LFS gagal: {detail}',
        <String, Object?>{'detail': _short(error)},
      );
    } catch (error) {
      throw GitRemoteException(
        'Komunikasi dengan server Git LFS gagal: {detail}',
        <String, Object?>{'detail': _short(error)},
      );
    }
  }

  GitRemoteException _httpError(int status, Uint8List body) {
    String? serverMessage;
    try {
      final decoded = jsonDecode(utf8.decode(body));
      if (decoded is Map) {
        final message = decoded['message'];
        final error = decoded['error'];
        if (message is String && message.trim().isNotEmpty) {
          serverMessage = message.trim();
        } else if (error is Map && error['message'] is String) {
          serverMessage = (error['message'] as String).trim();
        }
      }
    } catch (_) {
      // Abaikan balasan non-JSON.
    }
    if (status == 401 || status == 403) {
      return GitRemoteException(
        'Autentikasi Git LFS gagal (HTTP {status}). Periksa username dan '
        'token untuk remote ini.',
        <String, Object?>{'status': status},
      );
    }
    if (status == 404) {
      return const GitRemoteException(
        'Objek atau endpoint Git LFS tidak ditemukan di remote (HTTP 404).',
      );
    }
    if (status == 413) {
      return const GitRemoteException(
        'Server Git LFS menolak objek karena ukurannya terlalu besar.',
      );
    }
    final extra = serverMessage == null || serverMessage.isEmpty
        ? ''
        : ': $serverMessage';
    return GitRemoteException(
      'Server Git LFS mengembalikan HTTP {status}{detail}.',
      <String, Object?>{'status': status, 'detail': extra},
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
          'Balasan server Git LFS terlalu besar untuk diproses.',
        );
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  static bool _isRedirect(int status) {
    return status == 301 ||
        status == 302 ||
        status == 303 ||
        status == 307 ||
        status == 308;
  }

  static String _short(Object error) {
    var text = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length > 180) {
      text = '${text.substring(0, 180)}…';
    }
    return text;
  }
}

class _GitLfsHttpResponse {
  const _GitLfsHttpResponse({required this.status, required this.bytes});

  final int status;
  final Uint8List bytes;
}
