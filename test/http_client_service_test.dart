import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/http_file.dart';
import 'package:ncode/services/http_client_service.dart';

void main() {
  late HttpServer server;
  late String base;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = 'http://127.0.0.1:${server.port}';
    server.listen((request) async {
      final response = request.response;
      switch (request.uri.path) {
        case '/json':
          response.headers.contentType = ContentType.json;
          response.headers.set('x-ncode', 'ok');
          response.write('{"ok":true}');
        case '/echo':
          final body = await utf8.decoder.bind(request).join();
          response.headers.contentType = ContentType.text;
          response.headers.set(
            'x-seen-client',
            request.headers.value('x-client') ?? '-',
          );
          response.write('${request.method}:$body');
        case '/binary':
          response.headers.contentType = ContentType('image', 'png');
          response.add(<int>[0x89, 0x50, 0x4E, 0x47]);
        default:
          response.statusCode = 404;
          response.write('tidak ada');
      }
      await response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  HttpRequestSpec request(
    String method,
    String path, {
    Map<String, String> headers = const <String, String>{},
    String body = '',
  }) {
    return HttpRequestSpec(
      name: '$method $path',
      method: method,
      url: '$base$path',
      headers: headers,
      body: body,
    );
  }

  test('GET mengembalikan status, header, dan JSON', () async {
    final response = await sendHttpRequest(request('GET', '/json'));

    expect(response.statusCode, 200);
    expect(response.isSuccess, isTrue);
    expect(response.body, '{"ok":true}');
    expect(response.headers['x-ncode'], contains('ok'));
    expect(response.contentType, contains('application/json'));
    expect(response.isText, isTrue);
    expect(response.displayBody, contains('\n  "ok": true'));
    expect(response.duration, greaterThanOrEqualTo(Duration.zero));
  });

  test('POST mengirim body dan header', () async {
    final response = await sendHttpRequest(
      request(
        'POST',
        '/echo',
        headers: <String, String>{
          'x-client': 'ncode',
          'content-type': 'text/plain'
        },
        body: 'halo dunia',
      ),
    );

    expect(response.body, 'POST:halo dunia');
    expect(response.headers['x-seen-client'], contains('ncode'));
  });

  test('status 404 tetap dikembalikan sebagai respons', () async {
    final response = await sendHttpRequest(request('GET', '/missing'));
    expect(response.statusCode, 404);
    expect(response.isSuccess, isFalse);
    expect(response.body, 'tidak ada');
  });

  test('body dipotong sesuai batas', () async {
    final response = await sendHttpRequest(
      request('GET', '/json'),
      maxBodyBytes: 5,
    );
    expect(response.truncated, isTrue);
    expect(response.body, '{"ok"');
    expect(response.bodyBytes, 5);
  });

  test('respons biner ditandai bukan teks', () async {
    final response = await sendHttpRequest(request('GET', '/binary'));
    expect(response.isText, isFalse);
    expect(response.bodyBytes, 4);
  });

  test('URL tidak valid ditolak sebelum koneksi', () async {
    await expectLater(
      sendHttpRequest(
        const HttpRequestSpec(
          name: 'salah',
          method: 'GET',
          url: 'bukan-url',
          headers: <String, String>{},
          body: '',
        ),
      ),
      throwsA(isA<HttpRequestException>()),
    );
  });
}
