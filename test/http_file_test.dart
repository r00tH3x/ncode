import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/http_file.dart';

void main() {
  group('HttpFile.parse', () {
    test('membaca variabel, dua request, header, dan body', () {
      final file = HttpFile.parse('''
@baseUrl = https://api.contoh.com
@token = rahasia

### Ambil pengguna
GET {{baseUrl}}/users/1
Accept: application/json
Authorization: Bearer {{token}}

### Buat pengguna
POST {{baseUrl}}/users
Content-Type: application/json

{
  "name": "Budi",
  "token": "{{token}}"
}
''');

      expect(file.variables.length, 2);
      expect(file.variables.first.name, 'baseUrl');
      expect(file.requests.length, 2);

      final get = file.requests[0];
      expect(get.name, 'Ambil pengguna');
      expect(get.method, 'GET');
      expect(get.url, 'https://api.contoh.com/users/1');
      expect(get.headers['Authorization'], 'Bearer rahasia');
      expect(get.hasBody, isFalse);

      final post = file.requests[1];
      expect(post.method, 'POST');
      expect(post.url, 'https://api.contoh.com/users');
      expect(post.headers['Content-Type'], 'application/json');
      expect(post.body, contains('"name": "Budi"'));
      expect(post.body, contains('"token": "rahasia"'));
    });

    test('URL tanpa metode dianggap GET', () {
      final file = HttpFile.parse('https://contoh.com/halo');
      expect(file.requests.length, 1);
      expect(file.requests.first.method, 'GET');
      expect(file.requests.first.url, 'https://contoh.com/halo');
    });

    test('nama request memakai METHOD URL kalau ### kosong', () {
      final file = HttpFile.parse('###\nDELETE https://contoh.com/a');
      expect(file.requests.single.name, 'DELETE https://contoh.com/a');
    });

    test('metode tidak dikenal dan blok kosong dilewati', () {
      final file = HttpFile.parse('''
### bukan request
Halo dunia

### ini request
GET https://contoh.com
''');
      expect(file.requests.length, 1);
      expect(file.requests.single.url, 'https://contoh.com');
    });

    test('environment menimpa variabel file', () {
      final file = HttpFile.parse(
        '@baseUrl = https://dev.contoh.com\nGET {{baseUrl}}/users',
        environment: <String, String>{
          'baseUrl': 'https://prod.contoh.com',
        },
      );
      expect(file.requests.single.url, 'https://prod.contoh.com/users');
      expect(file.variables.single.value, 'https://prod.contoh.com');
    });

    test('variabel dari environment bisa dipakai tanpa deklarasi file', () {
      final file = HttpFile.parse(
        'GET {{baseUrl}}/x\nAuthorization: Bearer {{token}}',
        environment: <String, String>{
          'baseUrl': 'https://api.contoh.com',
          'token': 'rahasia',
        },
      );
      expect(file.requests.single.url, 'https://api.contoh.com/x');
      expect(file.requests.single.headers['Authorization'], 'Bearer rahasia');
      expect(file.variables, isEmpty);
    });

    test('komentar dan versi HTTP diabaikan', () {
      final file = HttpFile.parse('''
# komentar
// komentar lain
GET https://contoh.com/data HTTP/1.1
Accept: text/plain
''');
      expect(file.requests.single.url, 'https://contoh.com/data');
      expect(file.requests.single.headers['Accept'], 'text/plain');
    });
  });

  group('substituteHttpVariables', () {
    test('mengganti variabel dan variabel bersarang', () {
      final result =
          substituteHttpVariables('{{base}}/x/{{id}}', <String, String>{
        'base': 'https://contoh.com',
        'id': '{{nomor}}',
        'nomor': '7',
      });
      expect(result, 'https://contoh.com/x/7');
    });

    test('variabel tak dikenal dibiarkan', () {
      expect(
        substituteHttpVariables('{{a}}/{{b}}', <String, String>{'a': '1'}),
        '1/{{b}}',
      );
    });
  });

  group('prettyJsonBody', () {
    test('merapikan JSON dan membiarkan teks biasa', () {
      expect(prettyJsonBody('{"a":1}'), '{\n  "a": 1\n}');
      expect(prettyJsonBody('bukan json'), 'bukan json');
    });
  });
}
