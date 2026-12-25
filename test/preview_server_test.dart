import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/services/preview_server.dart';

class _Resp {
  _Resp(this.status, this.headers, this.bytes);

  final int status;
  final Map<String, String> headers;
  final List<int> bytes;

  String get text => utf8.decode(bytes, allowMalformed: true);
}

Future<_Resp> _request(
  HttpClient client,
  String method,
  String url, {
  Map<String, String> headers = const <String, String>{},
}) async {
  final request = await client.openUrl(method, Uri.parse(url));
  request.followRedirects = false;
  headers.forEach(request.headers.set);
  final response = await request.close();
  final bytes = <int>[];
  await for (final chunk in response) {
    bytes.addAll(chunk);
  }
  final headerMap = <String, String>{};
  response.headers.forEach((name, values) {
    headerMap[name.toLowerCase()] = values.join(', ');
  });
  return _Resp(response.statusCode, headerMap, bytes);
}

void main() {
  group('PreviewServer', () {
    late Directory temp;
    late Directory outside;
    late HttpClient client;
    late String base;
    late List<int> data;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('ncode_preview_');
      outside = await Directory.systemTemp.createTemp('ncode_preview_out_');
      await File('${temp.path}/index.html')
          .writeAsString('<html><body><h1>Halo</h1></body></html>');
      data = List<int>.generate(100, (index) => index);
      await File('${temp.path}/video.bin').writeAsBytes(data);
      await File('${outside.path}/rahasia.txt').writeAsString('jangan bocor');
      await Link('${temp.path}/bocor.txt')
          .create('${outside.path}/rahasia.txt');

      await PreviewServer.instance.ensureStarted(temp.path);
      base = PreviewServer.instance.origin;
      client = HttpClient();
    });

    tearDown(() async {
      client.close(force: true);
      await PreviewServer.instance.stop();
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
      if (await outside.exists()) {
        await outside.delete(recursive: true);
      }
    });

    test('menyajikan HTML dengan reload, HEAD, dan menolak POST', () async {
      final index = await _request(client, 'GET', '$base/');
      expect(index.status, 200);
      expect(index.headers['content-type'], contains('text/html'));
      expect(index.headers['cache-control'], contains('no-store'));
      expect(index.text, contains('<h1>Halo</h1>'));
      expect(index.text, contains('/__ncode/version'));

      final head = await _request(client, 'HEAD', '$base/');
      expect(head.status, 200);
      expect(head.bytes, isEmpty);
      expect(head.headers['content-length'], '${index.bytes.length}');

      final version = await _request(client, 'GET', '$base/__ncode/version');
      expect(version.status, 200);
      expect(jsonDecode(version.text), containsPair('version', isA<int>()));

      final post = await _request(client, 'POST', '$base/');
      expect(post.status, 405);
      expect(post.headers['allow'], 'GET, HEAD');
    });

    test('file statis mendukung range, HEAD, dan 416', () async {
      final full = await _request(client, 'GET', '$base/video.bin');
      expect(full.status, 200);
      expect(full.headers['accept-ranges'], 'bytes');
      expect(full.headers['content-length'], '100');
      expect(full.bytes, data);

      final partial = await _request(
        client,
        'GET',
        '$base/video.bin',
        headers: const <String, String>{'range': 'bytes=10-19'},
      );
      expect(partial.status, 206);
      expect(partial.headers['content-range'], 'bytes 10-19/100');
      expect(partial.headers['content-length'], '10');
      expect(partial.bytes, data.sublist(10, 20));

      final suffix = await _request(
        client,
        'GET',
        '$base/video.bin',
        headers: const <String, String>{'range': 'bytes=-5'},
      );
      expect(suffix.status, 206);
      expect(suffix.headers['content-range'], 'bytes 95-99/100');
      expect(suffix.bytes, data.sublist(95));

      final head = await _request(
        client,
        'HEAD',
        '$base/video.bin',
        headers: const <String, String>{'range': 'bytes=0-49'},
      );
      expect(head.status, 206);
      expect(head.headers['content-range'], 'bytes 0-49/100');
      expect(head.headers['content-length'], '50');
      expect(head.bytes, isEmpty);

      final invalid = await _request(
        client,
        'GET',
        '$base/video.bin',
        headers: const <String, String>{'range': 'bytes=200-'},
      );
      expect(invalid.status, 416);
      expect(invalid.headers['content-range'], 'bytes */100');
      expect(invalid.bytes, isEmpty);

      final ignored = await _request(
        client,
        'GET',
        '$base/video.bin',
        headers: const <String, String>{'range': 'items=0-1'},
      );
      expect(ignored.status, 200);
      expect(ignored.bytes, data);
    });

    test('symlink keluar folder dan traversal ditolak', () async {
      final link = await _request(client, 'GET', '$base/bocor.txt');
      expect(link.status, 404);
      expect(link.text, isNot(contains('jangan bocor')));

      final traversal =
          await _request(client, 'GET', '$base/%2e%2e/rahasia.txt');
      expect(traversal.status, 404);
      expect(traversal.text, isNot(contains('jangan bocor')));
    });
  });
}
