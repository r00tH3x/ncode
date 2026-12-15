import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/http_history.dart';

HttpHistoryEntry _entry({
  String id = 'id-1',
  String responseBody = '{"ok":true}',
  String error = '',
}) {
  return HttpHistoryEntry.create(
    id: id,
    timestamp: DateTime.utc(2026, 12, 15, 10, 30),
    name: 'Ambil data',
    method: 'GET',
    url: 'https://contoh.com/data?token=rahasia123',
    requestHeaders: const <String, String>{
      'Authorization': 'Bearer rahasia123',
      'X-Trace': 'normal',
    },
    requestBody: '{"token":"rahasia123"}',
    environmentName: 'Development',
    duration: const Duration(milliseconds: 123),
    secrets: const <String>['rahasia123'],
    statusCode: error.isEmpty ? 200 : null,
    reasonPhrase: error.isEmpty ? 'OK' : '',
    bodyBytes: 11,
    contentType: 'application/json',
    responseIsText: error.isEmpty,
    responseBody: error.isEmpty ? responseBody : '',
    responseHeaders: const <String, List<String>>{
      'set-cookie': <String>['session=rahasia123', 'path=/'],
    },
    error: error.isEmpty ? null : error,
  );
}

void main() {
  group('HttpHistoryEntry.create', () {
    test('menyamarkan nilai rahasia di URL, header, body, dan respons', () {
      final entry = _entry();
      expect(entry.url.contains('rahasia123'), isFalse);
      expect(entry.url, contains('token=••••••'));
      expect(entry.requestHeaders['Authorization'], 'Bearer ••••••');
      expect(entry.requestHeaders['X-Trace'], 'normal');
      expect(entry.requestBody.contains('rahasia123'), isFalse);
      expect(entry.responseBody, '{"ok":true}');
      expect(entry.responseHeaders['set-cookie'], 'session=••••••, path=/');
      expect(entry.environmentName, 'Development');
      expect(entry.durationMs, 123);
      expect(entry.bodyBytes, 11);
      expect(entry.statusCode, 200);
      expect(entry.reasonPhrase, 'OK');
      expect(entry.isSuccess, isTrue);
      expect(entry.isError, isFalse);
      expect(entry.truncated, isFalse);
    });

    test('authorization literal Disamarkan walau bukan rahasia environment',
        () {
      final entry = HttpHistoryEntry.create(
        id: 'literal',
        timestamp: DateTime.utc(2026),
        name: 'n',
        method: 'GET',
        url: 'https://contoh.com',
        requestHeaders: const <String, String>{
          'Authorization': 'Basic dXNlcjpwYXNz',
          'Proxy-Authorization': 'Bearer tokencetak',
        },
        requestBody: '',
        environmentName: null,
        duration: const Duration(milliseconds: 1),
        secrets: const <String>[],
        statusCode: 200,
      );
      expect(entry.requestHeaders['Authorization'], 'Basic ••••••');
      expect(entry.requestHeaders['Proxy-Authorization'], 'Bearer ••••••');
    });

    test('error request tetap menyamarkan rahasia', () {
      final entry = _entry(error: 'Gagal memakai rahasia123');
      expect(entry.isError, isTrue);
      expect(entry.isSuccess, isFalse);
      expect(entry.statusCode, isNull);
      expect(entry.error, 'Gagal memakai ••••••');
      expect(entry.responseIsText, isFalse);
    });

    test('body respons besar dipotong dan ditandai truncated', () {
      final big = String.fromCharCodes(
          List<int>.filled(kHttpHistoryBodyLimit + 50, 97));
      final entry = _entry(responseBody: big);
      expect(entry.responseBody.length, kHttpHistoryBodyLimit);
      expect(entry.truncated, isTrue);
    });

    test('pemotongan tidak membelah pasangan surrogate UTF-16', () {
      // 2 unit per emoji; batas genap, jadi 1 emoji dikorbankan agar aman.
      const emoji = '\u{1F600}';
      final body = emoji * (kHttpHistoryBodyLimit ~/ 2 + 2);
      final entry = _entry(responseBody: body);
      expect(entry.responseBody.length, kHttpHistoryBodyLimit);
      expect(entry.responseBody.length.isEven, isTrue);
      expect(entry.responseBody.runes.every((rune) => rune == 0x1F600), isTrue);
    });

    test('truncated dari respons asli dipertahankan', () {
      final entry = HttpHistoryEntry.create(
        id: 'x',
        timestamp: DateTime.utc(2026),
        name: 'n',
        method: 'GET',
        url: 'https://contoh.com',
        requestHeaders: const <String, String>{},
        requestBody: '',
        environmentName: null,
        duration: const Duration(milliseconds: 1),
        secrets: const <String>[],
        statusCode: 200,
        truncated: true,
        responseBody: 'ok',
      );
      expect(entry.truncated, isTrue);
      expect(entry.isSuccess, isTrue);
    });
  });

  group('encode/decode riwayat', () {
    test('roundtrip mempertahankan field penting', () {
      final entry = _entry();
      final decoded = decodeHttpHistory(
        encodeHttpHistory(<HttpHistoryEntry>[entry]),
      );
      expect(decoded.length, 1);
      final copy = decoded.single;
      expect(copy.id, entry.id);
      expect(copy.timestamp.toUtc(), entry.timestamp.toUtc());
      expect(copy.name, entry.name);
      expect(copy.method, entry.method);
      expect(copy.url, entry.url);
      expect(copy.requestHeaders, entry.requestHeaders);
      expect(copy.requestBody, entry.requestBody);
      expect(copy.environmentName, entry.environmentName);
      expect(copy.durationMs, entry.durationMs);
      expect(copy.bodyBytes, entry.bodyBytes);
      expect(copy.truncated, entry.truncated);
      expect(copy.contentType, entry.contentType);
      expect(copy.responseIsText, entry.responseIsText);
      expect(copy.responseBody, entry.responseBody);
      expect(copy.responseHeaders, entry.responseHeaders);
      expect(copy.statusCode, entry.statusCode);
      expect(copy.reasonPhrase, entry.reasonPhrase);
      expect(copy.error, entry.error);
    });

    test('data rusak, kosong, dan entri tanpa id dilewati', () {
      expect(decodeHttpHistory(null), isEmpty);
      expect(decodeHttpHistory('  '), isEmpty);
      expect(decodeHttpHistory('bukan json'), isEmpty);
      expect(decodeHttpHistory('{}'), isEmpty);
      expect(decodeHttpHistory('[1, "x", {"id": ""}]'), isEmpty);

      const raw = '[{"id": "ok", "timestamp": "2026-12-15T10:00:00.000Z"},'
          '{"id": "tanpa-waktu"}]';
      final decoded = decodeHttpHistory(raw);
      expect(decoded.length, 1);
      expect(decoded.single.id, 'ok');
      expect(decoded.single.method, 'GET');
      expect(decoded.single.responseIsText, isTrue);
      expect(decoded.single.durationMs, 0);
      expect(decoded.single.error, isNull);
    });
  });
}
