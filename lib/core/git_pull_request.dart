import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'git_remote_protocol.dart';

/// Penyedia hosting Git yang mendukung pembuatan Pull/Merge Request.
enum GitPullRequestProvider { github, gitlab }

/// Informasi repositori remote yang bisa dibuat Pull/Merge Request.
class GitPullRequestTarget {
  const GitPullRequestTarget({
    required this.provider,
    required this.host,
    required this.projectPath,
    required this.apiBase,
  });

  final GitPullRequestProvider provider;
  final String host;

  /// GitHub: `owner/repo`; GitLab: path namespace lengkap (`grup/sub/repo`).
  final String projectPath;
  final Uri apiBase;

  String get providerName =>
      provider == GitPullRequestProvider.github ? 'GitHub' : 'GitLab';

  /// Mengenali remote GitHub/GitLab dari URL HTTPS/SSH/scp-like.
  static GitPullRequestTarget? tryParse(String? remoteInput) {
    if (remoteInput == null || remoteInput.trim().isEmpty) {
      return null;
    }
    final String host;
    final String path;
    try {
      final normalized = normalizeGitRemoteUrl(remoteInput);
      if (isGitSshRemote(normalized)) {
        final location = parseGitSshLocation(normalized);
        host = location.host.toLowerCase();
        path = location.path;
      } else {
        final uri = Uri.parse(normalized);
        host = uri.host.toLowerCase();
        path = uri.path;
      }
    } catch (_) {
      return null;
    }
    var clean = path.replaceAll('\\', '/');
    while (clean.startsWith('/')) {
      clean = clean.substring(1);
    }
    clean = clean.replaceFirst(RegExp(r'\.git$'), '');
    final segments = clean.split('/').where((part) => part.isNotEmpty).toList();
    if (segments.length < 2) {
      return null;
    }

    final GitPullRequestProvider provider;
    final Uri apiBase;
    if (host == 'github.com' || host.startsWith('github.')) {
      provider = GitPullRequestProvider.github;
      apiBase = Uri.parse(
        host == 'github.com'
            ? 'https://api.github.com'
            : 'https://$host/api/v3',
      );
    } else if (host == 'gitlab.com' || host.contains('gitlab')) {
      provider = GitPullRequestProvider.gitlab;
      apiBase = Uri.parse('https://$host/api/v4');
    } else {
      return null;
    }
    final projectPath = provider == GitPullRequestProvider.github
        ? '${segments[0]}/${segments[1]}'
        : segments.join('/');
    return GitPullRequestTarget(
      provider: provider,
      host: host,
      projectPath: projectPath,
      apiBase: apiBase,
    );
  }
}

/// Hasil pembuatan Pull/Merge Request.
class GitPullRequestResult {
  const GitPullRequestResult({
    required this.provider,
    required this.number,
    required this.url,
  });

  final GitPullRequestProvider provider;
  final int number;
  final String url;
}

/// Klien REST GitHub/GitLab untuk membuat Pull/Merge Request.
///
/// Hanya dipanggil atas aksi eksplisit pengguna. Token tidak dikirim ke host
/// lain saat redirect dan tidak pernah ditulis ke file proyek.
class GitPullRequestClient {
  GitPullRequestClient({
    required this.remoteUrl,
    this.credentials = const GitRemoteCredentials(),
    this.requestTimeout = const Duration(seconds: 40),
    this.target,
    HttpClient? client,
  })  : _client = client ??
            (HttpClient()..connectionTimeout = const Duration(seconds: 30)),
        _ownsClient = client == null;

  final String remoteUrl;
  final GitRemoteCredentials credentials;
  final Duration requestTimeout;

  /// Target eksplisit (dipakai tes atau bila hosting dikenali dari sumber lain).
  final GitPullRequestTarget? target;
  final HttpClient _client;
  final bool _ownsClient;

  static const String _userAgent = 'Ncode/1.37.0';
  static const int _maxResponseBytes = 2 * 1024 * 1024;
  static const Set<int> _acceptedStatuses = <int>{200, 201};

  void close() {
    if (_ownsClient) {
      _client.close(force: true);
    }
  }

  Future<GitPullRequestResult> create({
    required String title,
    required String body,
    required String base,
    required String head,
    bool draft = false,
  }) async {
    final target = this.target ?? GitPullRequestTarget.tryParse(remoteUrl);
    if (target == null) {
      throw const GitRemoteException(
        'Remote ini bukan GitHub atau GitLab. Alur Pull Request hanya '
        'mendukung keduanya.',
      );
    }
    final cleanTitle = title.trim();
    final cleanBase = base.trim();
    final cleanHead = head.trim();
    if (cleanTitle.isEmpty) {
      throw const GitRemoteException('Judul Pull Request tidak boleh kosong.');
    }
    if (cleanBase.isEmpty || cleanHead.isEmpty) {
      throw const GitRemoteException(
        'Branch tujuan dan branch sumber Pull Request wajib diisi.',
      );
    }
    if (cleanBase == cleanHead) {
      throw const GitRemoteException(
        'Branch tujuan dan branch sumber tidak boleh sama.',
      );
    }
    final token = credentials.token.trim();
    if (token.isEmpty) {
      throw const GitRemoteException(
        'Token GitHub/GitLab belum diatur untuk remote ini.',
      );
    }

    switch (target.provider) {
      case GitPullRequestProvider.github:
        return _createGitHub(
          target,
          token: token,
          title: cleanTitle,
          body: body,
          base: cleanBase,
          head: cleanHead,
          draft: draft,
        );
      case GitPullRequestProvider.gitlab:
        return _createGitLab(
          target,
          token: token,
          title: cleanTitle,
          body: body,
          base: cleanBase,
          head: cleanHead,
        );
    }
  }

  Future<GitPullRequestResult> _createGitHub(
    GitPullRequestTarget target, {
    required String token,
    required String title,
    required String body,
    required String base,
    required String head,
    required bool draft,
  }) async {
    final uri = target.apiBase.replace(
      path: '${_trimBasePath(target.apiBase.path)}'
          '/repos/${target.projectPath}/pulls',
    );
    final response = await _send(
      method: 'POST',
      uri: uri,
      headers: <String, String>{
        HttpHeaders.authorizationHeader: 'Bearer $token',
        HttpHeaders.acceptHeader: 'application/vnd.github+json',
        HttpHeaders.contentTypeHeader: 'application/json',
        'X-GitHub-Api-Version': '2022-11-28',
      },
      body: utf8.encode(
        jsonEncode(<String, Object?>{
          'title': title,
          'body': body,
          'base': base,
          'head': head,
          'draft': draft,
        }),
      ),
    );
    final decoded = _decodeJson(response.bytes);
    if (decoded is! Map) {
      throw const GitRemoteException(
        'Balasan GitHub untuk Pull Request tidak valid.',
      );
    }
    final url = decoded['html_url'];
    final number = decoded['number'];
    if (url is! String || url.trim().isEmpty) {
      throw const GitRemoteException(
        'GitHub tidak mengembalikan tautan Pull Request.',
      );
    }
    return GitPullRequestResult(
      provider: GitPullRequestProvider.github,
      number: number is int ? number : int.tryParse('$number') ?? 0,
      url: url.trim(),
    );
  }

  Future<GitPullRequestResult> _createGitLab(
    GitPullRequestTarget target, {
    required String token,
    required String title,
    required String body,
    required String base,
    required String head,
  }) async {
    final encodedProject = Uri.encodeComponent(target.projectPath);
    final uri = target.apiBase.replace(
      path: '${_trimBasePath(target.apiBase.path)}'
          '/projects/$encodedProject/merge_requests',
    );
    final response = await _send(
      method: 'POST',
      uri: uri,
      headers: <String, String>{
        'PRIVATE-TOKEN': token,
        HttpHeaders.acceptHeader: 'application/json',
        HttpHeaders.contentTypeHeader: 'application/json',
      },
      body: utf8.encode(
        jsonEncode(<String, Object?>{
          'source_branch': head,
          'target_branch': base,
          'title': title,
          'description': body,
        }),
      ),
    );
    final decoded = _decodeJson(response.bytes);
    if (decoded is! Map) {
      throw const GitRemoteException(
        'Balasan GitLab untuk Merge Request tidak valid.',
      );
    }
    final url = decoded['web_url'];
    final number = decoded['iid'] ?? decoded['id'];
    if (url is! String || url.trim().isEmpty) {
      throw const GitRemoteException(
        'GitLab tidak mengembalikan tautan Merge Request.',
      );
    }
    return GitPullRequestResult(
      provider: GitPullRequestProvider.gitlab,
      number: number is int ? number : int.tryParse('$number') ?? 0,
      url: url.trim(),
    );
  }

  static String _trimBasePath(String path) {
    return path.endsWith('/') ? path.substring(0, path.length - 1) : path;
  }

  Future<_HttpResponse> _send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    List<int>? body,
  }) async {
    final tokenHeaders = Map<String, String>.of(headers);
    try {
      var current = uri;
      var activeHeaders = Map<String, String>.of(tokenHeaders);
      for (var hop = 0; hop <= 5; hop++) {
        final request = await _client
            .openUrl(method, current)
            .timeout(const Duration(seconds: 40));
        request.followRedirects = false;
        request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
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
              'Server {provider} mengalihkan permintaan tanpa alamat tujuan '
              '(HTTP {status}).',
              <String, Object?>{
                'provider': _providerHost(uri),
                'status': status
              },
            );
          }
          final next = current.resolve(location);
          if (next.scheme != current.scheme ||
              next.host.toLowerCase() != current.host.toLowerCase() ||
              next.port != current.port) {
            // Jangan kirim token ke host lain saat dialihkan.
            activeHeaders = <String, String>{
              for (final entry in activeHeaders.entries)
                if (_safeCrossOriginHeaders.contains(entry.key.toLowerCase()))
                  entry.key: entry.value,
            };
          }
          current = next;
          continue;
        }
        final bytes = await _readLimited(response, _maxResponseBytes);
        if (!_acceptedStatuses.contains(status)) {
          throw _httpError(uri, status, bytes);
        }
        return _HttpResponse(status: status, bytes: bytes);
      }
      throw const GitRemoteException(
        'Server terlalu sering mengalihkan permintaan Pull Request.',
      );
    } on GitRemoteException {
      rethrow;
    } on TimeoutException {
      throw const GitRemoteException(
        'Koneksi ke server hosting habis waktu. Periksa jaringan lalu coba '
        'lagi.',
      );
    } on HandshakeException catch (error) {
      throw GitRemoteException(
        'Koneksi aman ke server hosting gagal: {detail}',
        <String, Object?>{'detail': _short(error)},
      );
    } on SocketException catch (error) {
      throw GitRemoteException(
        'Tidak dapat terhubung ke server hosting: {detail}',
        <String, Object?>{'detail': _short(error)},
      );
    } catch (error) {
      throw GitRemoteException(
        'Komunikasi dengan server hosting gagal: {detail}',
        <String, Object?>{'detail': _short(error)},
      );
    }
  }

  static const Set<String> _safeCrossOriginHeaders = <String>{
    'user-agent',
    'accept',
    'content-type',
  };

  static bool _isRedirect(int status) {
    return status == 301 ||
        status == 302 ||
        status == 303 ||
        status == 307 ||
        status == 308;
  }

  static String _providerHost(Uri uri) => uri.host;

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
          'Balasan server hosting terlalu besar untuk diproses.',
        );
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  static dynamic _decodeJson(Uint8List bytes) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const GitRemoteException(
        'Balasan server hosting bukan JSON yang valid.',
      );
    }
  }

  GitRemoteException _httpError(Uri uri, int status, Uint8List bytes) {
    final provider = uri.host.contains('gitlab') ? 'GitLab' : 'GitHub';
    final detail = _errorDetail(bytes);
    if (status == 401 || status == 403) {
      return GitRemoteException(
        'Autentikasi {provider} gagal atau token tidak punya izin (HTTP '
        '{status}). Periksa token di Pengaturan remote.',
        <String, Object?>{'provider': provider, 'status': status},
      );
    }
    if (status == 404) {
      return GitRemoteException(
        '{provider}: repositori atau branch tidak ditemukan (HTTP 404)'
        '{detail}.',
        <String, Object?>{'provider': provider, 'detail': detail},
      );
    }
    if (status == 422 || status == 400 || status == 409) {
      return GitRemoteException(
        '{provider} menolak Pull Request (HTTP {status}){detail}.',
        <String, Object?>{
          'provider': provider,
          'status': status,
          'detail': detail,
        },
      );
    }
    return GitRemoteException(
      '{provider} mengembalikan HTTP {status}{detail}.',
      <String, Object?>{
        'provider': provider,
        'status': status,
        'detail': detail,
      },
    );
  }

  static String _errorDetail(Uint8List bytes) {
    if (bytes.isEmpty) {
      return '';
    }
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) {
        return '';
      }
      final parts = <String>[];
      final message = decoded['message'];
      if (message is String && message.trim().isNotEmpty) {
        parts.add(message.trim());
      } else if (message is List) {
        for (final item in message) {
          final text = item is String
              ? item
              : item is Map
                  ? '${item['message'] ?? item['error'] ?? ''}'
                  : '';
          if (text.trim().isNotEmpty) {
            parts.add(text.trim());
          }
        }
      } else if (message is Map) {
        for (final value in message.values) {
          final text = value is List
              ? value.join(', ')
              : value is String
                  ? value
                  : '$value';
          if (text.trim().isNotEmpty) {
            parts.add(text.trim());
          }
        }
      }
      final errors = decoded['errors'];
      if (errors is List) {
        for (final item in errors) {
          if (item is String && item.trim().isNotEmpty) {
            parts.add(item.trim());
          } else if (item is Map) {
            final field = item['field'];
            final code = item['code'] ?? item['message'];
            final text = <String>[
              if (field is String && field.trim().isNotEmpty) field.trim(),
              if (code is String && code.trim().isNotEmpty) code.trim(),
            ].join(' ');
            if (text.isNotEmpty) {
              parts.add(text);
            }
          }
        }
      }
      final error = decoded['error'];
      if (parts.isEmpty && error is String && error.trim().isNotEmpty) {
        parts.add(error.trim());
      }
      if (parts.isEmpty) {
        return '';
      }
      var detail = parts.join('; ');
      if (detail.length > 240) {
        detail = '${detail.substring(0, 240)}…';
      }
      return ': $detail';
    } catch (_) {
      return '';
    }
  }

  static String _short(Object error) {
    var text = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length > 180) {
      text = '${text.substring(0, 180)}…';
    }
    return text;
  }
}

class _HttpResponse {
  const _HttpResponse({required this.status, required this.bytes});

  final int status;
  final Uint8List bytes;
}
