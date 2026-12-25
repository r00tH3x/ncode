import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/dev_server.dart';
import 'package:ncode/core/dev_server_config.dart';

class _TestResponse {
  _TestResponse(this.status, this.headers, this.bytes, this.text);

  final int status;
  final Map<String, String> headers;
  final List<int> bytes;
  final String text;
}

class _Started {
  _Started(this.server, this.client);

  final DevServer server;
  final HttpClient client;

  String get base => 'http://127.0.0.1:${server.port}';
}

Future<_TestResponse> _request(
  HttpClient client,
  String method,
  String url, {
  Map<String, String> headers = const <String, String>{},
  String? body,
}) async {
  final request = await client.openUrl(method, Uri.parse(url));
  request.followRedirects = false;
  headers.forEach(request.headers.set);
  if (body != null) {
    final bytes = utf8.encode(body);
    request.contentLength = bytes.length;
    request.add(bytes);
  }
  final response = await request.close();
  final chunks = <int>[];
  await for (final chunk in response) {
    chunks.addAll(chunk);
  }
  final headerMap = <String, String>{};
  response.headers.forEach((name, values) {
    headerMap[name.toLowerCase()] = values.join(', ');
  });
  return _TestResponse(
    response.statusCode,
    headerMap,
    chunks,
    utf8.decode(chunks, allowMalformed: true),
  );
}

final List<Future<void> Function()> _cleanups = <Future<void> Function()>[];

void _addCleanup(Future<void> Function() cleanup) {
  _cleanups.add(cleanup);
}

Future<void> _deleteQuietly(Directory directory) async {
  try {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  } catch (_) {
    // Abaikan.
  }
}

void main() {
  group('DevServerConfig', () {
    test('normalisasi prefix proxy', () {
      expect(normalizeDevServerProxyPrefix(''), '/');
      expect(normalizeDevServerProxyPrefix('  '), '/');
      expect(normalizeDevServerProxyPrefix('api/'), '/api');
      expect(normalizeDevServerProxyPrefix('/api///'), '/api');
      expect(normalizeDevServerProxyPrefix('/'), '/');
    });

    test('profil proyek bisa di-encode, di-decode, dan diubah', () {
      var project = DevServerProjectProfiles.defaults();
      expect(project.profiles, hasLength(1));
      expect(project.activeProfile.id, 'default');

      final staging = DevServerProfile(
        id: 'staging',
        name: 'Staging',
        config: const DevServerConfig(
          root: 'site',
          port: 9000,
          bindMode: DevServerBindMode.lan,
          spaFallback: false,
          cors: true,
          authEnabled: true,
          username: 'admin',
          password: 'rahasia',
          proxies: <DevServerProxyRule>[
            DevServerProxyRule(
              id: 'p1',
              prefix: '/api/',
              target: 'http://127.0.0.1:3000',
              stripPrefix: false,
            ),
          ],
          tlsCertPath: 'cert.pem',
          tlsKeyPath: 'key.pem',
        ),
      );
      project = project.upsert(staging).withActive('staging');
      expect(project.profiles, hasLength(2));
      expect(project.activeProfile.name, 'Staging');
      expect(project.activeProfile.config.tlsEnabled, isTrue);
      expect(project.activeProfile.config.exposesToNetwork, isTrue);

      final encoded =
          encodeDevServerProjects(<String, DevServerProjectProfiles>{
        'ws-1': project,
      });
      final decoded = decodeDevServerProjects(encoded);
      final restored = decoded['ws-1']!;
      expect(restored.activeProfileId, 'staging');
      expect(restored.activeProfile.config.root, 'site');
      expect(restored.activeProfile.config.port, 9000);
      expect(restored.activeProfile.config.bindMode, DevServerBindMode.lan);
      expect(restored.activeProfile.config.spaFallback, isFalse);
      expect(restored.activeProfile.config.cors, isTrue);
      expect(restored.activeProfile.config.authEnabled, isTrue);
      expect(restored.activeProfile.config.username, 'admin');
      expect(restored.activeProfile.config.password, 'rahasia');
      expect(restored.activeProfile.config.proxies, hasLength(1));
      expect(restored.activeProfile.config.proxies.single.prefix, '/api/');
      expect(
        restored.activeProfile.config.proxies.single.stripPrefix,
        isFalse,
      );
      expect(restored.activeProfile.config.tlsCertPath, 'cert.pem');
      expect(restored.activeProfile.config.tlsKeyPath, 'key.pem');

      final removed = project.remove('staging');
      expect(removed.profiles, hasLength(1));
      expect(removed.activeProfileId, 'default');
      expect(DevServerProjectProfiles.defaults().remove('default').profiles,
          hasLength(1));
      expect(decodeDevServerProjects('{rusak').isEmpty, isTrue);
      expect(restored.activeProfile.config.bindHostLabel, '0.0.0.0');
    });

    test('data JSON rusak jatuh ke default yang aman', () {
      final config = DevServerConfig.fromJson(<String, dynamic>{
        'port': -5,
        'bindMode': 'tidak-dikenal',
        'proxies': <dynamic>[
          'bukan-map',
          <String, dynamic>{'prefix': '/x'},
        ],
      });
      expect(config.port, DevServerConfig.defaultPort);
      expect(config.bindMode, DevServerBindMode.localhost);
      expect(config.root, '.');
      expect(config.spaFallback, isTrue);
      expect(config.proxies, hasLength(1));
      expect(config.proxies.single.id, '');
    });
  });

  group('DevServer', () {
    late Directory temp;
    late Directory site;
    late Directory outside;

    setUp(() async {
      _cleanups.clear();
      temp = await Directory.systemTemp.createTemp('ncode_devserver_');
      site = Directory('${temp.path}/site');
      await site.create(recursive: true);
      await File('${temp.path}/index.html')
          .writeAsString('<!doctype html><h1>Beranda</h1>');
      await File('${temp.path}/assets/style.css').create(recursive: true);
      await File('${temp.path}/assets/style.css')
          .writeAsString('body { color: red; }');
      await File('${temp.path}/assets/app.js')
          .writeAsString('console.log("ok");');
      await File('${temp.path}/assets/data.json').writeAsString('{"ok":true}');
      await File('${temp.path}/assets/logo.png')
          .writeAsBytes(<int>[0x89, 0x50, 0x4E, 0x47]);
      await File('${temp.path}/nested/index.html').create(recursive: true);
      await File('${temp.path}/nested/index.html')
          .writeAsString('Nested index');
      await File('${temp.path}/.git/config').create(recursive: true);
      await File('${temp.path}/.git/config').writeAsString('[core]');
      await File('${temp.path}/.env').writeAsString('SECRET=1');
      await File('${site.path}/index.html').writeAsString('Site index');
      await File('${site.path}/hello.txt').writeAsString('dari site');
      outside = await Directory.systemTemp.createTemp('ncode_devoutside_');
    });

    tearDown(() async {
      for (final cleanup in _cleanups.reversed) {
        await cleanup();
      }
      _cleanups.clear();
      await _deleteQuietly(temp);
      await _deleteQuietly(outside);
    });

    Future<_Started> startServer({
      DevServerConfig config = const DevServerConfig(),
      List<DevServerLogEntry>? logs,
    }) async {
      final effective = config.port == DevServerConfig.defaultPort
          ? config.copyWith(port: 0)
          : config;
      final server = DevServer(
        projectRoot: temp.path,
        config: effective,
        onLog: logs?.add,
      );
      await server.start();
      final client = HttpClient()..autoUncompress = false;
      _addCleanup(() async {
        client.close(force: true);
        await server.stop();
      });
      return _Started(server, client);
    }

    test('menyajikan file statis dengan MIME, HEAD, dan redirect folder',
        () async {
      final started = await startServer();
      final client = started.client;

      final index = await _request(client, 'GET', '${started.base}/');
      expect(index.status, 200);
      expect(index.text, contains('Beranda'));
      expect(index.headers['content-type'], contains('text/html'));
      expect(index.headers['cache-control'], contains('no-cache'));

      final css =
          await _request(client, 'GET', '${started.base}/assets/style.css');
      expect(css.status, 200);
      expect(css.text, 'body { color: red; }');
      expect(css.headers['content-type'], contains('text/css'));

      final js = await _request(client, 'GET', '${started.base}/assets/app.js');
      expect(js.status, 200);
      expect(js.headers['content-type'], contains('javascript'));

      final json =
          await _request(client, 'GET', '${started.base}/assets/data.json');
      expect(json.status, 200);
      expect(json.headers['content-type'], contains('application/json'));

      final png =
          await _request(client, 'GET', '${started.base}/assets/logo.png');
      expect(png.status, 200);
      expect(png.headers['content-type'], contains('image/png'));
      expect(png.bytes, <int>[0x89, 0x50, 0x4E, 0x47]);

      final head =
          await _request(client, 'HEAD', '${started.base}/assets/style.css');
      expect(head.status, 200);
      expect(head.bytes, isEmpty);
      expect(head.headers['content-length'], '${css.bytes.length}');

      final nested = await _request(client, 'GET', '${started.base}/nested/');
      expect(nested.status, 200);
      expect(nested.text, 'Nested index');

      final redirect = await _request(client, 'GET', '${started.base}/nested');
      expect(redirect.status, 301);
      expect(redirect.headers['location'], '/nested/');

      final missingDirIndex =
          await _request(client, 'GET', '${started.base}/assets/');
      expect(missingDirIndex.status, 404);

      final method =
          await _request(client, 'POST', '${started.base}/index.html');
      expect(method.status, 405);
      expect(method.headers['allow'], contains('GET'));
      expect(method.headers['allow'], isNot(contains('OPTIONS')));
    });

    test('range request mendukung 206, akhiran, dan 416', () async {
      final data = List<int>.generate(100, (index) => index);
      await File('${temp.path}/assets/data.bin').writeAsBytes(data);
      final started = await startServer();
      final client = started.client;

      final full =
          await _request(client, 'GET', '${started.base}/assets/data.bin');
      expect(full.status, 200);
      expect(full.headers['accept-ranges'], 'bytes');
      expect(full.headers['content-length'], '100');
      expect(full.bytes, data);

      final partial = await _request(
        client,
        'GET',
        '${started.base}/assets/data.bin',
        headers: const <String, String>{'range': 'bytes=10-19'},
      );
      expect(partial.status, 206);
      expect(partial.headers['content-range'], 'bytes 10-19/100');
      expect(partial.headers['content-length'], '10');
      expect(partial.bytes, data.sublist(10, 20));

      final tail = await _request(
        client,
        'GET',
        '${started.base}/assets/data.bin',
        headers: const <String, String>{'range': 'bytes=-5'},
      );
      expect(tail.status, 206);
      expect(tail.headers['content-range'], 'bytes 95-99/100');
      expect(tail.bytes, data.sublist(95));

      final head = await _request(
        client,
        'HEAD',
        '${started.base}/assets/data.bin',
        headers: const <String, String>{'range': 'bytes=0-49'},
      );
      expect(head.status, 206);
      expect(head.headers['content-range'], 'bytes 0-49/100');
      expect(head.headers['content-length'], '50');
      expect(head.bytes, isEmpty);

      final invalid = await _request(
        client,
        'GET',
        '${started.base}/assets/data.bin',
        headers: const <String, String>{'range': 'bytes=200-'},
      );
      expect(invalid.status, 416);
      expect(invalid.headers['content-range'], 'bytes */100');
      expect(invalid.bytes, isEmpty);

      final ignored = await _request(
        client,
        'GET',
        '${started.base}/assets/data.bin',
        headers: const <String, String>{'range': 'items=0-1'},
      );
      expect(ignored.status, 200);
      expect(ignored.bytes, data);
    });

    test('root subfolder proyek dihormati', () async {
      final started = await startServer(
        config: const DevServerConfig(root: 'site'),
      );
      final root = await _request(started.client, 'GET', '${started.base}/');
      expect(root.status, 200);
      expect(root.text, 'Site index');
      final hello =
          await _request(started.client, 'GET', '${started.base}/hello.txt');
      expect(hello.status, 200);
      expect(hello.text, 'dari site');
    });

    test('path traversal, file tersembunyi, dan symlink keluar ditolak',
        () async {
      final secret = File('${outside.path}/rahasia.txt');
      await secret.writeAsString('jangan bocor');
      final link = Link('${temp.path}/bocor.txt');
      await link.create(secret.path);

      final started = await startServer();
      final client = started.client;
      for (final path in <String>[
        '/.git/config',
        '/.env',
        '/%2e%2e/%2e%2e/etc/passwd',
        '/bocor.txt',
      ]) {
        final response = await _request(client, 'GET', '${started.base}$path');
        expect(response.status, 404, reason: path);
        expect(response.text, isNot(contains('jangan bocor')));
      }
    });

    test('fallback SPA hanya untuk navigasi HTML tanpa ekstensi', () async {
      final started = await startServer();
      final client = started.client;
      final route = await _request(
        client,
        'GET',
        '${started.base}/dashboard/settings',
        headers: <String, String>{'accept': 'text/html'},
      );
      expect(route.status, 200);
      expect(route.text, contains('Beranda'));

      final asset = await _request(
        client,
        'GET',
        '${started.base}/missing.js',
        headers: <String, String>{'accept': 'text/html'},
      );
      expect(asset.status, 404);

      final api = await _request(
        client,
        'GET',
        '${started.base}/dashboard',
        headers: <String, String>{'accept': 'application/json'},
      );
      expect(api.status, 404);

      final disabled = await startServer(
        config: const DevServerConfig(spaFallback: false),
      );
      final disabledRoute = await _request(
        disabled.client,
        'GET',
        '${disabled.base}/dashboard/settings',
        headers: <String, String>{'accept': 'text/html'},
      );
      expect(disabledRoute.status, 404);
    });

    test('CORS menambahkan header dan menjawab preflight OPTIONS', () async {
      final started = await startServer(
        config: const DevServerConfig(cors: true),
      );
      final client = started.client;
      final preflight = await _request(
        client,
        'OPTIONS',
        '${started.base}/apa-saja',
        headers: <String, String>{
          'origin': 'http://localhost:5173',
          'access-control-request-method': 'POST',
          'access-control-request-headers': 'X-Token, Content-Type',
        },
      );
      expect(preflight.status, 204);
      expect(preflight.headers['access-control-allow-origin'], '*');
      expect(
        preflight.headers['access-control-allow-headers'],
        'X-Token, Content-Type',
      );
      expect(
          preflight.headers['access-control-allow-methods'], contains('POST'));

      final normal = await _request(client, 'GET', '${started.base}/');
      expect(normal.status, 200);
      expect(normal.headers['access-control-allow-origin'], '*');
    });

    test('Basic auth menolak tanpa kredensial dan menerima yang benar',
        () async {
      final started = await startServer(
        config: const DevServerConfig(
          authEnabled: true,
          username: 'admin',
          password: 'rahasia',
        ),
      );
      final client = started.client;
      final without = await _request(client, 'GET', '${started.base}/');
      expect(without.status, 401);
      expect(without.headers['www-authenticate'], contains('Basic'));

      final wrong = await _request(
        client,
        'GET',
        '${started.base}/',
        headers: <String, String>{
          'authorization': 'Basic ${base64Encode(utf8.encode('admin:salah'))}',
        },
      );
      expect(wrong.status, 401);

      final valid = await _request(
        client,
        'GET',
        '${started.base}/',
        headers: <String, String>{
          'authorization':
              'Basic ${base64Encode(utf8.encode('admin:rahasia'))}',
        },
      );
      expect(valid.status, 200);
      expect(valid.text, contains('Beranda'));
    });

    test('reverse proxy meneruskan method, path, query, header, dan body',
        () async {
      final target = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final seen = <String>[];
      target.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        final uri = request.uri.hasQuery
            ? '${request.uri.path}?${request.uri.query}'
            : request.uri.path;
        seen.add(
          '${request.method} $uri body=$body '
          'x-test=${request.headers.value('x-test')} '
          'xff=${request.headers.value('x-forwarded-for')} '
          'proto=${request.headers.value('x-forwarded-proto')} '
          'xhost=${request.headers.value('x-forwarded-host')}',
        );
        request.response.statusCode = 201;
        request.response.headers.set('x-from-target', 'ya');
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode(<String, Object?>{
            'method': request.method,
            'path': uri,
            'body': body,
            'xTest': request.headers.value('x-test'),
          }),
        );
        await request.response.close();
      });
      _addCleanup(() async {
        await target.close(force: true);
      });

      final started = await startServer(
        config: DevServerConfig(
          proxies: <DevServerProxyRule>[
            DevServerProxyRule(
              id: 'api',
              prefix: '/api',
              target: 'http://127.0.0.1:${target.port}/base',
            ),
            DevServerProxyRule(
              id: 'v2',
              prefix: '/api/v2',
              target: 'http://127.0.0.1:${target.port}',
              stripPrefix: false,
            ),
          ],
        ),
      );
      final client = started.client;

      final first = await _request(
        client,
        'POST',
        '${started.base}/api/hello?x=1',
        headers: <String, String>{'x-test': 'halo'},
        body: '{"a":1}',
      );
      expect(first.status, 201);
      expect(first.headers['x-from-target'], 'ya');
      final firstJson = jsonDecode(first.text) as Map<String, dynamic>;
      expect(firstJson['method'], 'POST');
      expect(firstJson['path'], '/base/hello?x=1');
      expect(firstJson['body'], '{"a":1}');
      expect(firstJson['xTest'], 'halo');
      expect(seen.first, contains('xff=127.0.0.1'));
      expect(seen.first, contains('proto=http'));
      expect(seen.first, contains('xhost=127.0.0.1:${started.server.port}'));

      final second = await _request(
        client,
        'GET',
        '${started.base}/api/v2/users?q=2',
      );
      expect(second.status, 201);
      final secondJson = jsonDecode(second.text) as Map<String, dynamic>;
      expect(secondJson['path'], '/api/v2/users?q=2');
    });

    test('proxy ke target mati menghasilkan 502', () async {
      final closed = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final closedPort = closed.port;
      await closed.close(force: true);
      final started = await startServer(
        config: DevServerConfig(
          proxies: <DevServerProxyRule>[
            DevServerProxyRule(
              id: 'down',
              prefix: '/down',
              target: 'http://127.0.0.1:$closedPort',
            ),
          ],
        ),
      );
      final response = await _request(
        started.client,
        'GET',
        '${started.base}/down/x',
      );
      expect(response.status, 502);
      expect(response.text, contains('Bad gateway'));
    });

    test('reverse proxy meneruskan WebSocket dua arah', () async {
      final logs = <DevServerLogEntry>[];
      final seen = <String>[];
      final target = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      target.listen((request) async {
        if (!WebSocketTransformer.isUpgradeRequest(request)) {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          return;
        }
        seen.add(
          '${request.uri} '
          'proto=${request.headers.value('sec-websocket-protocol')} '
          'x-test=${request.headers.value('x-test')} '
          'cookie=${request.headers.value('cookie')} '
          'xff=${request.headers.value('x-forwarded-for')}',
        );
        if ((request.headers.value('sec-websocket-protocol') ?? '')
            .contains('chat')) {
          request.response.headers.set('Sec-WebSocket-Protocol', 'chat');
        }
        final socket = await WebSocketTransformer.upgrade(request);
        socket.listen((data) {
          socket.add('echo:$data');
        });
      });
      _addCleanup(() async {
        await target.close(force: true);
      });

      final started = await startServer(
        config: DevServerConfig(
          proxies: <DevServerProxyRule>[
            DevServerProxyRule(
              id: 'ws',
              prefix: '/ws',
              target: 'http://127.0.0.1:${target.port}',
            ),
          ],
        ),
        logs: logs,
      );
      final socket = await WebSocket.connect(
        'ws://127.0.0.1:${started.server.port}/ws/socket?token=1',
        protocols: <String>['chat'],
        headers: <String, String>{
          'x-test': 'ws',
          'cookie': 'sesi=abc',
        },
      );
      _addCleanup(() async {
        await socket.close();
      });
      expect(socket.protocol, 'chat');
      socket.add('halo');
      final reply = await socket.first;
      expect(reply, 'echo:halo');
      expect(seen.single, contains('/socket?token=1'));
      expect(seen.single, contains('proto=chat'));
      expect(seen.single, contains('x-test=ws'));
      expect(seen.single, contains('cookie=sesi=abc'));
      expect(seen.single, contains('xff=127.0.0.1'));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(logs, hasLength(1));
      expect(logs.single.statusCode, 101);
      expect(logs.single.path, '/ws/socket');
      expect(logs.single.query, 'token=1');
      expect(logs.single.proxiedTo, startsWith('ws://'));
      expect(logs.single.proxiedTo, contains('/socket?token=1'));
    });

    test('WebSocket tanpa aturan proxy ditolak 404', () async {
      final started = await startServer();
      final client = started.client;
      final request = await client.getUrl(
        Uri.parse('${started.base}/socket'),
      );
      request.headers.set('connection', 'Upgrade');
      request.headers.set('upgrade', 'websocket');
      request.headers.set('sec-websocket-version', '13');
      request.headers.set(
        'sec-websocket-key',
        base64Encode(List<int>.filled(16, 7)),
      );
      final response = await request.close();
      await response.drain<void>();
      expect(response.statusCode, 404);
    });

    test('log request mencatat method, status, ukuran, remote, dan proxy',
        () async {
      final logs = <DevServerLogEntry>[];
      final target = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      target.listen((request) async {
        request.response.write('ok');
        await request.response.close();
      });
      _addCleanup(() async {
        await target.close(force: true);
      });
      final started = await startServer(
        config: DevServerConfig(
          proxies: <DevServerProxyRule>[
            DevServerProxyRule(
              id: 'p',
              prefix: '/api',
              target: 'http://127.0.0.1:${target.port}',
            ),
          ],
        ),
        logs: logs,
      );
      final response = await _request(
        started.client,
        'GET',
        '${started.base}/assets/style.css?versi=2',
        headers: <String, String>{'user-agent': 'NcodeTest/1.0'},
      );
      expect(response.status, 200);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(logs, hasLength(1));
      final entry = logs.single;
      expect(entry.method, 'GET');
      expect(entry.path, '/assets/style.css');
      expect(entry.query, 'versi=2');
      expect(entry.target, '/assets/style.css?versi=2');
      expect(entry.statusCode, 200);
      expect(entry.bytesSent, response.bytes.length);
      expect(entry.remoteAddress, '127.0.0.1');
      expect(entry.userAgent, 'NcodeTest/1.0');
      expect(entry.proxiedTo, isNull);
      expect(entry.toCopyText(), contains('GET /assets/style.css?versi=2'));
      expect(entry.toCopyText(), contains('Status: 200'));

      await _request(started.client, 'POST', '${started.base}/index.html');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(logs, hasLength(2));
      expect(logs.last.statusCode, 405);

      final proxied = await _request(
        started.client,
        'GET',
        '${started.base}/api/cek',
      );
      expect(proxied.status, 200);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(logs, hasLength(3));
      expect(logs.last.proxiedTo, contains('/cek'));
      expect(logs.last.statusCode, 200);
    });

    test('konfigurasi salah ditolak dengan kunci pesan yang jelas', () async {
      await Link('${temp.path}/tautan-luar').create(outside.path);
      final cases = <(DevServerConfig, String)>[
        (
          const DevServerConfig(root: 'tidak-ada'),
          'Folder root "{root}" tidak ditemukan atau bukan folder',
        ),
        (
          const DevServerConfig(authEnabled: true),
          'Username dan password Basic auth tidak boleh kosong',
        ),
        (
          const DevServerConfig(
            proxies: <DevServerProxyRule>[
              DevServerProxyRule(
                id: 'x',
                prefix: '/api',
                target: 'ftp://contoh',
              ),
            ],
          ),
          'Aturan proxy "{prefix}" butuh URL target http/https yang valid',
        ),
        (
          const DevServerConfig(
            bindMode: DevServerBindMode.custom,
            customHost: 'bukan ip',
          ),
          'Alamat bind kustom tidak valid: {host}',
        ),
        (
          const DevServerConfig(tlsCertPath: 'cert.pem'),
          'Sertifikat dan kunci HTTPS harus diisi keduanya',
        ),
        (
          DevServerConfig(root: '../${outside.path.split('/').last}'),
          'Folder root harus berada di dalam proyek',
        ),
        (
          const DevServerConfig(root: 'tautan-luar'),
          'Folder root harus berada di dalam proyek',
        ),
      ];
      for (final item in cases) {
        final server = DevServer(projectRoot: temp.path, config: item.$1);
        await expectLater(
          server.start(),
          throwsA(
            isA<DevServerException>().having(
              (error) => error.message,
              'message',
              item.$2,
            ),
          ),
        );
        await server.stop();
      }
    });

    test('port yang sudah dipakai menghasilkan error yang bisa diterjemahkan',
        () async {
      final blocker = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _addCleanup(() async {
        await blocker.close(force: true);
      });
      final server = DevServer(
        projectRoot: temp.path,
        config: DevServerConfig(port: blocker.port),
      );
      await expectLater(
        server.start(),
        throwsA(
          isA<DevServerException>()
              .having(
                (error) => error.message,
                'message',
                'Gagal memulai server di port {port}: {error}',
              )
              .having((error) => error.args['port'], 'port', blocker.port),
        ),
      );
      await server.stop();
    });
  });
}
