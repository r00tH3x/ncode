/// Dynamic Dev Server Ncode: server HTTP lokal untuk proyek pengguna.
///
/// Murni Dart (`dart:io`) supaya bisa dites tanpa Flutter dan berjalan di
/// background Android lewat foreground service. Mendukung file statis,
/// fallback SPA, CORS, Basic auth, reverse proxy, HTTPS dengan sertifikat PEM
/// milik pengguna, dan log request.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'dev_server_config.dart';
import 'http_range.dart';

/// Error server dengan kunci teks yang diterjemahkan UI.
class DevServerException implements Exception {
  const DevServerException(this.message,
      [this.args = const <String, Object?>{}]);

  final String message;
  final Map<String, Object?> args;

  @override
  String toString() => message;
}

/// Satu baris log request yang masuk ke server.
class DevServerLogEntry {
  const DevServerLogEntry({
    required this.id,
    required this.timestamp,
    required this.method,
    required this.path,
    required this.query,
    required this.statusCode,
    required this.durationMs,
    required this.bytesSent,
    required this.remoteAddress,
    this.userAgent,
    this.proxiedTo,
  });

  final String id;
  final DateTime timestamp;
  final String method;
  final String path;
  final String query;
  final int statusCode;
  final int durationMs;
  final int bytesSent;
  final String remoteAddress;
  final String? userAgent;
  final String? proxiedTo;

  String get target => query.isEmpty ? path : '$path?$query';

  /// Format teks untuk disalin ke clipboard.
  String toCopyText() {
    final buffer = StringBuffer()
      ..writeln('${timestamp.toIso8601String()} $method $target')
      ..writeln('Status: $statusCode')
      ..writeln('Durasi: $durationMs ms')
      ..writeln('Ukuran: $bytesSent bytes')
      ..writeln('Remote: $remoteAddress');
    if (userAgent != null && userAgent!.isNotEmpty) {
      buffer.writeln('User-Agent: $userAgent');
    }
    if (proxiedTo != null) {
      buffer.writeln('Proxy: $proxiedTo');
    }
    return buffer.toString().trimRight();
  }
}

class _Reply {
  const _Reply(this.status, this.bytes);

  final int status;
  final int bytes;
}

/// Server HTTP proyek. Satu instance melayani satu konfigurasi.
class DevServer {
  DevServer({
    required this.projectRoot,
    required this.config,
    this.onLog,
  });

  final String projectRoot;
  final DevServerConfig config;
  final void Function(DevServerLogEntry entry)? onLog;

  HttpServer? _httpServer;
  HttpClient? _proxyClient;
  final Set<WebSocket> _webSockets = <WebSocket>{};
  String? _staticRootPath;
  String? _resolvedStaticRoot;
  int _logSequence = 0;

  bool get isRunning => _httpServer != null;

  /// Port aktual (berguna kalau konfigurasi memakai port 0).
  int get port => _httpServer?.port ?? config.port;

  bool get isSecure => config.tlsEnabled;

  String get scheme => isSecure ? 'https' : 'http';

  /// Origin loopback yang selalu bisa dibuka dari perangkat sendiri.
  String get localOrigin => '$scheme://127.0.0.1:$port';

  /// Origin sesuai alamat bind (untuk custom host).
  String get origin {
    if (config.bindMode == DevServerBindMode.custom) {
      final host = config.customHost.trim();
      if (host.isNotEmpty) {
        return '$scheme://$host:$port';
      }
    }
    return localOrigin;
  }

  String? get staticRootPath => _staticRootPath;

  /// Memulai server. Melempar [DevServerException] kalau konfigurasi salah.
  Future<void> start() async {
    if (_httpServer != null) {
      await stop();
    }

    final staticRoot = _resolveStaticRoot(config.root);
    if (!await Directory(staticRoot).exists()) {
      throw DevServerException(
        'Folder root "{root}" tidak ditemukan atau bukan folder',
        <String, Object?>{'root': config.root},
      );
    }

    if (config.authEnabled &&
        (config.username.trim().isEmpty || config.password.isEmpty)) {
      throw const DevServerException(
        'Username dan password Basic auth tidak boleh kosong',
      );
    }

    _validateProxyRules(config.proxies);

    SecurityContext? securityContext;
    if (config.tlsEnabled) {
      final certPath = config.tlsCertPath.trim();
      final keyPath = config.tlsKeyPath.trim();
      if (certPath.isEmpty || keyPath.isEmpty) {
        throw const DevServerException(
          'Sertifikat dan kunci HTTPS harus diisi keduanya',
        );
      }
      final certFile = _resolveProjectFile(certPath, 'sertifikat HTTPS');
      final keyFile = _resolveProjectFile(keyPath, 'kunci HTTPS');
      if (!await File(certFile).exists() || !await File(keyFile).exists()) {
        throw const DevServerException(
          'File sertifikat atau kunci HTTPS tidak ditemukan',
        );
      }
      try {
        securityContext = SecurityContext()
          ..useCertificateChain(certFile)
          ..usePrivateKey(keyFile);
      } catch (error) {
        throw DevServerException(
          'Gagal memuat sertifikat HTTPS: {error}',
          <String, Object?>{'error': error},
        );
      }
    }

    final address = _bindAddress();
    if (config.port < 0 || config.port > 65535) {
      throw DevServerException(
        'Port {port} tidak valid',
        <String, Object?>{'port': config.port},
      );
    }

    // Folder root yang berupa symlink ke luar proyek tidak boleh disajikan.
    String resolvedRoot;
    try {
      resolvedRoot = await Directory(staticRoot).resolveSymbolicLinks();
    } catch (_) {
      resolvedRoot = staticRoot;
    }
    var projectBase = _normalizeAbsolute(projectRoot);
    try {
      projectBase = await Directory(projectRoot).resolveSymbolicLinks();
    } catch (_) {
      // Pakai path ternormalisasi kalau proyek tidak bisa di-resolve.
    }
    if (resolvedRoot != projectBase &&
        !resolvedRoot.startsWith('$projectBase/')) {
      throw const DevServerException(
        'Folder root harus berada di dalam proyek',
      );
    }

    HttpServer server;
    try {
      if (securityContext != null) {
        server = await HttpServer.bindSecure(
          address,
          config.port,
          securityContext,
          shared: false,
        );
      } else {
        server = await HttpServer.bind(address, config.port, shared: false);
      }
    } on DevServerException {
      rethrow;
    } catch (error) {
      throw DevServerException(
        'Gagal memulai server di port {port}: {error}',
        <String, Object?>{'port': config.port, 'error': error},
      );
    }

    _staticRootPath = staticRoot;
    _resolvedStaticRoot = resolvedRoot;
    _httpServer = server;
    _proxyClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 30)
      ..autoUncompress = false;

    server.listen(
      (request) {
        if (WebSocketTransformer.isUpgradeRequest(request)) {
          unawaited(_handleWebSocket(request));
        } else {
          unawaited(_handleRequest(request));
        }
      },
      onError: (Object _) {
        // Koneksi klien yang diputus bukan error fatal bagi server.
      },
    );
  }

  /// Menghentikan server dan membebaskan port.
  Future<void> stop() async {
    final server = _httpServer;
    final client = _proxyClient;
    _httpServer = null;
    _proxyClient = null;
    _staticRootPath = null;
    _resolvedStaticRoot = null;
    for (final socket in _webSockets.toList()) {
      try {
        await socket.close(WebSocketStatus.goingAway, 'Server dihentikan');
      } catch (_) {
        // Koneksi mungkin sudah tertutup.
      }
    }
    _webSockets.clear();
    if (client != null) {
      try {
        client.close(force: true);
      } catch (_) {
        // Abaikan.
      }
    }
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {
        // Abaikan.
      }
    }
  }

  InternetAddress _bindAddress() {
    switch (config.bindMode) {
      case DevServerBindMode.localhost:
        return InternetAddress.loopbackIPv4;
      case DevServerBindMode.lan:
        return InternetAddress.anyIPv4;
      case DevServerBindMode.custom:
        final host = config.customHost.trim();
        if (host.isEmpty) {
          throw const DevServerException(
              'Alamat bind kustom tidak boleh kosong');
        }
        if (host.toLowerCase() == 'localhost') {
          return InternetAddress.loopbackIPv4;
        }
        final parsed = InternetAddress.tryParse(host);
        if (parsed == null) {
          throw DevServerException(
            'Alamat bind kustom tidak valid: {host}',
            <String, Object?>{'host': host},
          );
        }
        return parsed;
    }
  }

  void _validateProxyRules(List<DevServerProxyRule> rules) {
    for (final rule in rules) {
      final prefix = normalizeDevServerProxyPrefix(rule.prefix);
      final target = Uri.tryParse(rule.target.trim());
      if (target == null ||
          !target.hasScheme ||
          (target.scheme != 'http' && target.scheme != 'https') ||
          target.host.isEmpty) {
        throw DevServerException(
          'Aturan proxy "{prefix}" butuh URL target http/https yang valid',
          <String, Object?>{'prefix': prefix},
        );
      }
    }
  }

  String _resolveStaticRoot(String relativeRoot) {
    final base = _normalizeAbsolute(projectRoot);
    var cleaned = relativeRoot.trim().replaceAll('\\', '/');
    if (cleaned.isEmpty || cleaned == '.') {
      return base;
    }
    if (cleaned.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(cleaned)) {
      throw DevServerException(
        'Folder root harus berada di dalam proyek',
      );
    }
    cleaned = _normalizeAbsolute('$base/$cleaned');
    if (cleaned != base && !cleaned.startsWith('$base/')) {
      throw DevServerException(
        'Folder root harus berada di dalam proyek',
      );
    }
    return cleaned;
  }

  String _resolveProjectFile(String relativePath, String label) {
    final base = _normalizeAbsolute(projectRoot);
    final cleaned = relativePath.trim().replaceAll('\\', '/');
    if (cleaned.isEmpty ||
        cleaned.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(cleaned)) {
      throw DevServerException(
        'Path {label} harus berada di dalam proyek',
        <String, Object?>{'label': label},
      );
    }
    final normalized = _normalizeAbsolute('$base/$cleaned');
    if (normalized != base && !normalized.startsWith('$base/')) {
      throw DevServerException(
        'Path {label} harus berada di dalam proyek',
        <String, Object?>{'label': label},
      );
    }
    return normalized;
  }

  String _normalizeAbsolute(String path) {
    final replaced = path.replaceAll('\\', '/');
    final driveMatch = RegExp(r'^[A-Za-z]:').firstMatch(replaced);
    final prefix = driveMatch?.group(0) ?? '';
    final rest = prefix.isEmpty ? replaced : replaced.substring(prefix.length);
    final output = <String>[];
    for (final part in rest.split('/')) {
      if (part.isEmpty || part == '.') {
        continue;
      }
      if (part == '..') {
        if (output.isNotEmpty) {
          output.removeLast();
        }
        continue;
      }
      output.add(part);
    }
    if (prefix.isNotEmpty) {
      return '$prefix/${output.join('/')}';
    }
    return '/${output.join('/')}';
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final stopwatch = Stopwatch()..start();
    final method = request.method.toUpperCase();
    final remote = request.connectionInfo?.remoteAddress.address ?? '-';
    final path = _decodePath(request.uri.path);
    var reply = const _Reply(HttpStatus.internalServerError, 0);
    String? proxiedTo;

    try {
      if (config.cors) {
        _applyCorsHeaders(request, request.response);
      }

      if (method == 'OPTIONS' && config.cors) {
        reply = await _sendEmpty(request.response, HttpStatus.noContent);
      } else if (config.authEnabled && !_isAuthorized(request)) {
        reply = await _sendText(
          request.response,
          HttpStatus.unauthorized,
          '401 - Unauthorized',
          headers: <String, String>{
            HttpHeaders.wwwAuthenticateHeader: 'Basic realm="Ncode Dev Server"',
          },
        );
      } else {
        final rule = _matchProxyRule(path);
        if (rule != null) {
          final target = _buildProxyUri(rule, path, request.uri);
          proxiedTo = target.toString();
          reply = await _proxyRequest(
            request,
            request.response,
            target,
            method,
            remote,
          );
        } else {
          reply = await _serveStatic(request, request.response, path, method);
        }
      }
    } catch (error) {
      reply = await _safeServerError(request.response, error);
    } finally {
      _emitLog(
        stopwatch: stopwatch,
        method: method,
        path: path,
        query: request.uri.query,
        statusCode: reply.status,
        bytesSent: reply.bytes,
        remote: remote,
        userAgent: _firstHeader(request.headers, HttpHeaders.userAgentHeader),
        proxiedTo: proxiedTo,
      );
    }
  }

  void _emitLog({
    required Stopwatch stopwatch,
    required String method,
    required String path,
    required String query,
    required int statusCode,
    required int bytesSent,
    required String remote,
    String? userAgent,
    String? proxiedTo,
  }) {
    stopwatch.stop();
    final entry = DevServerLogEntry(
      id: 'log-${DateTime.now().microsecondsSinceEpoch}-${_logSequence++}',
      timestamp: DateTime.now(),
      method: method,
      path: path.isEmpty ? '/' : path,
      query: query,
      statusCode: statusCode,
      durationMs: stopwatch.elapsedMilliseconds,
      bytesSent: bytesSent,
      remoteAddress: remote,
      userAgent: userAgent,
      proxiedTo: proxiedTo,
    );
    try {
      onLog?.call(entry);
    } catch (_) {
      // Jangan biarkan listener log mematikan respons.
    }
  }

  Future<void> _handleWebSocket(HttpRequest request) async {
    final stopwatch = Stopwatch()..start();
    final method = request.method.toUpperCase();
    final remote = request.connectionInfo?.remoteAddress.address ?? '-';
    final path = _decodePath(request.uri.path);
    var statusCode = HttpStatus.badRequest;
    String? proxiedTo;
    WebSocket? upstream;
    WebSocket? client;
    try {
      if (method != 'GET') {
        await _sendText(
          request.response,
          HttpStatus.badRequest,
          '400 - Bad request',
        );
        return;
      }
      if (config.authEnabled && !_isAuthorized(request)) {
        await _sendText(
          request.response,
          HttpStatus.unauthorized,
          '401 - Unauthorized',
          headers: <String, String>{
            HttpHeaders.wwwAuthenticateHeader: 'Basic realm="Ncode Dev Server"',
          },
        );
        statusCode = HttpStatus.unauthorized;
        return;
      }
      final rule = _matchProxyRule(path);
      if (rule == null) {
        await _sendText(
          request.response,
          HttpStatus.notFound,
          '404 - WebSocket proxy is not configured for this path',
        );
        statusCode = HttpStatus.notFound;
        return;
      }
      final target = _buildWebSocketUri(rule, path, request.uri);
      proxiedTo = target.toString();
      final protocols = _webSocketProtocols(request);
      try {
        upstream = await WebSocket.connect(
          target.toString(),
          protocols: protocols.isEmpty ? null : protocols,
          headers: _webSocketForwardHeaders(request, remote),
        );
      } catch (error) {
        await _sendText(
          request.response,
          HttpStatus.badGateway,
          '502 - Bad gateway: $error',
        );
        statusCode = HttpStatus.badGateway;
        return;
      }
      final selectedProtocol = upstream.protocol;
      if (selectedProtocol != null && selectedProtocol.isNotEmpty) {
        request.response.headers.set(
          'Sec-WebSocket-Protocol',
          selectedProtocol,
        );
      }
      client = await WebSocketTransformer.upgrade(request);
      _webSockets.add(client);
      _webSockets.add(upstream);
      statusCode = HttpStatus.switchingProtocols;
      _emitLog(
        stopwatch: stopwatch,
        method: method,
        path: path,
        query: request.uri.query,
        statusCode: statusCode,
        bytesSent: 0,
        remote: remote,
        userAgent: _firstHeader(request.headers, HttpHeaders.userAgentHeader),
        proxiedTo: proxiedTo,
      );
      await _relayWebSocket(client, upstream);
    } catch (_) {
      // Koneksi terputus di tengah handshake/relay; tidak fatal.
    } finally {
      if (client == null) {
        try {
          await request.response.close();
        } catch (_) {
          // Respons mungkin sudah dikirim.
        }
        if (upstream != null) {
          try {
            await upstream.close();
          } catch (_) {
            // Target mungkin sudah menutup koneksi.
          }
        }
      }
      if (client != null) {
        _webSockets.remove(client);
      }
      if (upstream != null) {
        _webSockets.remove(upstream);
      }
      if (statusCode != HttpStatus.switchingProtocols) {
        _emitLog(
          stopwatch: stopwatch,
          method: method,
          path: path,
          query: request.uri.query,
          statusCode: statusCode,
          bytesSent: 0,
          remote: remote,
          userAgent: _firstHeader(request.headers, HttpHeaders.userAgentHeader),
          proxiedTo: proxiedTo,
        );
      }
    }
  }

  Future<void> _relayWebSocket(WebSocket client, WebSocket upstream) async {
    Future<void> pump(WebSocket source, WebSocket target) async {
      try {
        await for (final data in source) {
          if (data is String) {
            target.add(data);
          } else if (data is List<int>) {
            target.add(data);
          }
        }
        final code = source.closeCode;
        if (code == null || code == WebSocketStatus.noStatusReceived) {
          await target.close();
        } else {
          await target.close(code, source.closeReason);
        }
      } catch (_) {
        try {
          await target.close();
        } catch (_) {
          // Target mungkin sudah tertutup.
        }
      }
    }

    await Future.wait(<Future<void>>[
      pump(client, upstream),
      pump(upstream, client),
    ]);
  }

  Uri _buildWebSocketUri(
    DevServerProxyRule rule,
    String path,
    Uri originalUri,
  ) {
    final http = _buildProxyUri(rule, path, originalUri);
    return http.replace(scheme: http.scheme == 'https' ? 'wss' : 'ws');
  }

  List<String> _webSocketProtocols(HttpRequest request) {
    final raw = _firstHeader(request.headers, 'sec-websocket-protocol');
    if (raw == null || raw.trim().isEmpty) {
      return const <String>[];
    }
    return raw
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
  }

  Map<String, String> _webSocketForwardHeaders(
    HttpRequest request,
    String remote,
  ) {
    const excluded = <String>{
      'connection',
      'keep-alive',
      'proxy-authenticate',
      'proxy-authorization',
      'proxy-connection',
      'te',
      'trailer',
      'transfer-encoding',
      'upgrade',
      'host',
      'content-length',
      'sec-websocket-key',
      'sec-websocket-version',
      'sec-websocket-extensions',
      'sec-websocket-protocol',
      'sec-websocket-accept',
    };
    final headers = <String, String>{};
    request.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (excluded.contains(lower) || values.isEmpty) {
        return;
      }
      headers[lower] = values.join(lower == 'cookie' ? '; ' : ', ');
    });
    headers['x-forwarded-for'] = remote;
    headers['x-forwarded-proto'] = scheme;
    final hostHeader = _firstHeader(request.headers, HttpHeaders.hostHeader);
    if (hostHeader != null && hostHeader.isNotEmpty) {
      headers['x-forwarded-host'] = hostHeader;
    }
    return headers;
  }

  bool _isAuthorized(HttpRequest request) {
    final header =
        _firstHeader(request.headers, HttpHeaders.authorizationHeader);
    if (header == null || !header.toLowerCase().startsWith('basic ')) {
      return false;
    }
    try {
      final decoded = utf8.decode(base64.decode(header.substring(6).trim()));
      return decoded == '${config.username}:${config.password}';
    } catch (_) {
      return false;
    }
  }

  void _applyCorsHeaders(HttpRequest request, HttpResponse response) {
    response.headers.set('Access-Control-Allow-Origin', '*');
    response.headers.set(
      'Access-Control-Allow-Methods',
      'GET, POST, PUT, PATCH, DELETE, OPTIONS, HEAD',
    );
    final requested =
        _firstHeader(request.headers, 'access-control-request-headers');
    response.headers.set(
      'Access-Control-Allow-Headers',
      requested == null || requested.isEmpty
          ? 'Content-Type, Authorization'
          : requested,
    );
    response.headers.set('Access-Control-Max-Age', '86400');
    if (_firstHeader(
            request.headers, 'access-control-request-private-network') ==
        'true') {
      response.headers.set('Access-Control-Allow-Private-Network', 'true');
    }
  }

  DevServerProxyRule? _matchProxyRule(String path) {
    DevServerProxyRule? best;
    var bestLength = -1;
    for (final rule in config.proxies) {
      final prefix = normalizeDevServerProxyPrefix(rule.prefix);
      final matches =
          prefix == '/' || path == prefix || path.startsWith('$prefix/');
      if (matches && prefix.length > bestLength) {
        best = rule;
        bestLength = prefix.length;
      }
    }
    return best;
  }

  Uri _buildProxyUri(
    DevServerProxyRule rule,
    String path,
    Uri originalUri,
  ) {
    final target = Uri.parse(rule.target.trim());
    final prefix = normalizeDevServerProxyPrefix(rule.prefix);
    var forwardedPath = path;
    if (rule.stripPrefix && prefix != '/') {
      forwardedPath =
          path.length <= prefix.length ? '/' : path.substring(prefix.length);
      if (forwardedPath.isEmpty) {
        forwardedPath = '/';
      } else if (!forwardedPath.startsWith('/')) {
        forwardedPath = '/$forwardedPath';
      }
    }
    var basePath = target.path;
    while (basePath.endsWith('/')) {
      basePath = basePath.substring(0, basePath.length - 1);
    }
    var joined = '$basePath$forwardedPath';
    if (joined.isEmpty) {
      joined = '/';
    } else if (!joined.startsWith('/')) {
      joined = '/$joined';
    }
    return Uri(
      scheme: target.scheme.toLowerCase(),
      userInfo: target.userInfo,
      host: target.host,
      port: target.hasPort ? target.port : null,
      path: joined,
      query: originalUri.hasQuery ? originalUri.query : null,
    );
  }

  Future<_Reply> _proxyRequest(
    HttpRequest request,
    HttpResponse response,
    Uri target,
    String method,
    String remote,
  ) async {
    final client = _proxyClient;
    if (client == null) {
      return _sendText(
        response,
        HttpStatus.badGateway,
        '502 - Bad gateway',
      );
    }
    try {
      final clientRequest = await client.openUrl(method, target);
      clientRequest.followRedirects = false;

      const hopByHop = <String>{
        'connection',
        'keep-alive',
        'proxy-authenticate',
        'proxy-authorization',
        'proxy-connection',
        'te',
        'trailer',
        'transfer-encoding',
        'upgrade',
        'host',
        'content-length',
      };
      request.headers.forEach((name, values) {
        final lower = name.toLowerCase();
        if (hopByHop.contains(lower)) {
          return;
        }
        for (final value in values) {
          clientRequest.headers.add(name, value);
        }
      });
      clientRequest.headers.set('x-forwarded-for', remote);
      clientRequest.headers.set('x-forwarded-proto', scheme);
      final hostHeader = _firstHeader(request.headers, HttpHeaders.hostHeader);
      if (hostHeader != null && hostHeader.isNotEmpty) {
        clientRequest.headers.set('x-forwarded-host', hostHeader);
      }
      if (request.contentLength >= 0) {
        clientRequest.contentLength = request.contentLength;
      }

      await clientRequest.addStream(request);
      final clientResponse = await clientRequest.close();

      response.statusCode = clientResponse.statusCode;
      const responseHopByHop = <String>{...hopByHop};
      clientResponse.headers.forEach((name, values) {
        if (responseHopByHop.contains(name.toLowerCase())) {
          return;
        }
        for (final value in values) {
          response.headers.add(name, value);
        }
      });
      if (clientResponse.contentLength >= 0) {
        response.contentLength = clientResponse.contentLength;
      }

      var bytes = 0;
      if (method == 'HEAD') {
        await response.close();
      } else {
        await for (final chunk in clientResponse) {
          response.add(chunk);
          bytes += chunk.length;
        }
        await response.close();
      }
      return _Reply(clientResponse.statusCode, bytes);
    } catch (error) {
      try {
        return await _sendText(
          response,
          HttpStatus.badGateway,
          '502 - Bad gateway: $error',
        );
      } catch (_) {
        return const _Reply(HttpStatus.badGateway, 0);
      }
    }
  }

  Future<_Reply> _serveStatic(
    HttpRequest request,
    HttpResponse response,
    String path,
    String method,
  ) async {
    if (method != 'GET' && method != 'HEAD') {
      return _sendText(
        response,
        HttpStatus.methodNotAllowed,
        '405 - Method not allowed',
        headers: <String, String>{
          HttpHeaders.allowHeader:
              config.cors ? 'GET, HEAD, OPTIONS' : 'GET, HEAD',
        },
      );
    }

    final root = _staticRootPath;
    final resolvedRoot = _resolvedStaticRoot;
    if (root == null || resolvedRoot == null) {
      return _sendText(response, HttpStatus.notFound, '404 - Not found');
    }

    final trailingSlash = path.endsWith('/');
    final segments = <String>[
      for (final segment in path.split('/'))
        if (segment.isNotEmpty) segment,
    ];
    for (final segment in segments) {
      if (segment == '.' ||
          segment == '..' ||
          segment.startsWith('.') ||
          segment.contains('\u0000')) {
        return _sendText(response, HttpStatus.notFound, '404 - Not found');
      }
    }

    final relative = segments.join('/');
    var fsPath = relative.isEmpty ? root : '$root/$relative';
    final isDirectory = await FileSystemEntity.isDirectory(fsPath);

    if (trailingSlash && !isDirectory) {
      return _sendText(response, HttpStatus.notFound, '404 - Not found');
    }

    if (isDirectory) {
      if (!trailingSlash) {
        final location = Uri(
          path: '${request.uri.path}/',
          query: request.uri.hasQuery ? request.uri.query : null,
        ).toString();
        response.statusCode = HttpStatus.movedPermanently;
        response.headers.set(HttpHeaders.locationHeader, location);
        return _sendEmpty(response, HttpStatus.movedPermanently);
      }
      fsPath = '$fsPath/index.html';
    }

    var file = File(fsPath);
    if (!await file.exists()) {
      final fallback = await _trySpaFallback(
        request,
        response,
        root,
        resolvedRoot,
        relative,
        method,
      );
      if (fallback != null) {
        return fallback;
      }
      return _sendText(response, HttpStatus.notFound, '404 - Not found');
    }

    if (await FileSystemEntity.isDirectory(file.path)) {
      return _sendText(response, HttpStatus.notFound, '404 - Not found');
    }

    // Cegah symlink keluar dari folder root proyek.
    try {
      final resolvedFile = await file.resolveSymbolicLinks();
      if (resolvedFile != resolvedRoot &&
          !resolvedFile.startsWith('$resolvedRoot/')) {
        return _sendText(response, HttpStatus.notFound, '404 - Not found');
      }
    } catch (_) {
      return _sendText(response, HttpStatus.notFound, '404 - Not found');
    }

    return _sendFile(request, response, file, method);
  }

  Future<_Reply?> _trySpaFallback(
    HttpRequest request,
    HttpResponse response,
    String root,
    String resolvedRoot,
    String relative,
    String method,
  ) async {
    if (!config.spaFallback) {
      return null;
    }
    final accept =
        (_firstHeader(request.headers, HttpHeaders.acceptHeader) ?? '')
            .toLowerCase();
    if (!accept.contains('text/html')) {
      return null;
    }
    final extension = _extensionOf(relative);
    if (extension.isNotEmpty) {
      return null;
    }
    final index = File('$root/index.html');
    if (!await index.exists()) {
      return null;
    }
    try {
      final resolvedIndex = await index.resolveSymbolicLinks();
      if (resolvedIndex != resolvedRoot &&
          !resolvedIndex.startsWith('$resolvedRoot/')) {
        return null;
      }
    } catch (_) {
      return null;
    }
    return _sendFile(request, response, index, method);
  }

  Future<_Reply> _sendFile(
    HttpRequest request,
    HttpResponse response,
    File file,
    String method,
  ) async {
    final stat = await file.stat();
    final length = stat.size;
    final range = parseHttpRange(
      _firstHeader(request.headers, HttpHeaders.rangeHeader),
      length,
    );
    response.headers.contentType = _contentTypeFor(file.path);
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    response.headers.set('accept-ranges', 'bytes');

    if (range.isUnsatisfiable) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      response.headers.set('content-range', 'bytes */$length');
      response.contentLength = 0;
      await response.close();
      return const _Reply(HttpStatus.requestedRangeNotSatisfiable, 0);
    }

    final start = range.isPartial ? range.start! : 0;
    final end = range.isPartial ? range.end! : length - 1;
    final bytesToSend = range.isPartial ? range.length : length;

    response.statusCode =
        range.isPartial ? HttpStatus.partialContent : HttpStatus.ok;
    if (range.isPartial) {
      response.headers.set('content-range', 'bytes $start-$end/$length');
    }
    response.contentLength = bytesToSend;
    if (method == 'HEAD') {
      await response.close();
      return _Reply(response.statusCode, 0);
    }
    var bytes = 0;
    if (bytesToSend > 0) {
      await for (final chunk in file.openRead(start, end + 1)) {
        response.add(chunk);
        bytes += chunk.length;
      }
    }
    await response.close();
    return _Reply(response.statusCode, bytes);
  }

  Future<_Reply> _sendText(
    HttpResponse response,
    int statusCode,
    String text, {
    Map<String, String>? headers,
  }) async {
    final bytes = utf8.encode(text);
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.text;
    if (headers != null) {
      headers.forEach((name, value) {
        response.headers.set(name, value);
      });
    }
    response.contentLength = bytes.length;
    response.add(bytes);
    await response.close();
    return _Reply(statusCode, bytes.length);
  }

  Future<_Reply> _sendEmpty(HttpResponse response, int statusCode) async {
    response.statusCode = statusCode;
    response.contentLength = 0;
    await response.close();
    return _Reply(statusCode, 0);
  }

  Future<_Reply> _safeServerError(HttpResponse response, Object error) async {
    try {
      return await _sendText(
        response,
        HttpStatus.internalServerError,
        '500 - Internal server error: $error',
      );
    } catch (_) {
      return const _Reply(HttpStatus.internalServerError, 0);
    }
  }

  String _decodePath(String path) {
    try {
      return Uri.decodeComponent(path);
    } on FormatException {
      return path;
    } on ArgumentError {
      return path;
    }
  }

  String _extensionOf(String path) {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) {
      return '';
    }
    return name.substring(dot + 1).toLowerCase();
  }

  String? _firstHeader(HttpHeaders headers, String name) {
    final values = headers[name];
    if (values == null || values.isEmpty) {
      return null;
    }
    return values.first;
  }

  ContentType _contentTypeFor(String path) {
    final ext = _extensionOf(path);
    switch (ext) {
      case 'html':
      case 'htm':
        return ContentType.html;
      case 'css':
        return ContentType('text', 'css', charset: 'utf-8');
      case 'js':
      case 'mjs':
      case 'cjs':
      case 'jsx':
        return ContentType('text', 'javascript', charset: 'utf-8');
      case 'json':
      case 'map':
        return ContentType('application', 'json', charset: 'utf-8');
      case 'xml':
        return ContentType('application', 'xml', charset: 'utf-8');
      case 'txt':
      case 'md':
      case 'markdown':
      case 'csv':
      case 'log':
      case 'env':
        return ContentType('text', 'plain', charset: 'utf-8');
      case 'svg':
        return ContentType('image', 'svg+xml', charset: 'utf-8');
      case 'png':
        return ContentType('image', 'png');
      case 'jpg':
      case 'jpeg':
        return ContentType('image', 'jpeg');
      case 'gif':
        return ContentType('image', 'gif');
      case 'webp':
        return ContentType('image', 'webp');
      case 'avif':
        return ContentType('image', 'avif');
      case 'ico':
        return ContentType('image', 'x-icon');
      case 'bmp':
        return ContentType('image', 'bmp');
      case 'woff':
        return ContentType('font', 'woff');
      case 'woff2':
        return ContentType('font', 'woff2');
      case 'ttf':
        return ContentType('font', 'ttf');
      case 'otf':
        return ContentType('font', 'otf');
      case 'eot':
        return ContentType('application', 'vnd.ms-fontobject');
      case 'wasm':
        return ContentType('application', 'wasm');
      case 'pdf':
        return ContentType('application', 'pdf');
      case 'zip':
        return ContentType('application', 'zip');
      case 'mp4':
        return ContentType('video', 'mp4');
      case 'webm':
        return ContentType('video', 'webm');
      case 'mp3':
        return ContentType('audio', 'mpeg');
      case 'wav':
        return ContentType('audio', 'wav');
      case 'ogg':
        return ContentType('audio', 'ogg');
      default:
        return ContentType('text', 'plain', charset: 'utf-8');
    }
  }
}
