import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/http_document.dart';

const String _sample = '''
# komentar awal
@baseUrl = {{scheme}}://contoh.com
@scheme = https

### Ambil pengguna
# komentar request
@id = 7
GET {{baseUrl}}/users/{{id}}?limit=3
Accept: application/json
Authorization: Bearer {{token}}

### Buat pengguna
POST {{baseUrl}}/users
Content-Type: application/json

{
  "name": "Budi",
  "active": true
}
''';

void main() {
  group('HttpRequestTemplate.resolve', () {
    test('mengganti variabel di nama, URL, header, dan body', () {
      final template = HttpRequestTemplate(
        name: 'Coba {{env}}',
        method: 'POST',
        url: '{{baseUrl}}/items/{{id}}',
        headers: const <String, String>{
          'Authorization': 'Bearer {{token}}',
        },
        body: '{"token":"{{token}}"}',
      );
      final spec = template.resolve(const <String, String>{
        'env': 'dev',
        'baseUrl': 'https://contoh.com',
        'id': '9',
        'token': 'rahasia',
      });
      expect(spec.name, 'Coba dev');
      expect(spec.method, 'POST');
      expect(spec.url, 'https://contoh.com/items/9');
      expect(spec.headers['Authorization'], 'Bearer rahasia');
      expect(spec.body, '{"token":"rahasia"}');
    });

    test('nama kosong memakai METHOD URL yang sudah diganti', () {
      final template = HttpRequestTemplate(
        name: '   ',
        method: 'GET',
        url: '{{baseUrl}}/halo',
      );
      final spec = template.resolve(const <String, String>{
        'baseUrl': 'https://contoh.com',
      });
      expect(spec.name, 'GET https://contoh.com/halo');
    });

    test('copyWith tidak berbagi map header yang sama', () {
      final original = HttpRequestTemplate(
        name: 'A',
        method: 'GET',
        url: 'https://contoh.com',
        headers: const <String, String>{'Accept': 'text/plain'},
      );
      final copied = original.copyWith(name: 'B');
      copied.headers['Accept'] = 'application/json';
      expect(original.headers['Accept'], 'text/plain');
      expect(copied.name, 'B');
      expect(copied.url, original.url);
    });
  });

  group('HttpFileDocument.parse', () {
    test('membaca variabel mentah dan request tanpa mengganti {{var}}', () {
      final doc = HttpFileDocument.parse(_sample);
      expect(doc.declaredVariables.map((v) => v.name), <String>[
        'baseUrl',
        'scheme',
        'id',
      ]);
      expect(doc.declaredVariables.first.value, '{{scheme}}://contoh.com');
      expect(doc.requests.length, 2);

      final get = doc.requests[0];
      expect(get.name, 'Ambil pengguna');
      expect(get.method, 'GET');
      expect(get.url, '{{baseUrl}}/users/{{id}}?limit=3');
      expect(get.headers['Accept'], 'application/json');
      expect(get.headers['Authorization'], 'Bearer {{token}}');
      expect(get.body, isEmpty);

      final post = doc.requests[1];
      expect(post.name, 'Buat pengguna');
      expect(post.method, 'POST');
      expect(post.url, '{{baseUrl}}/users');
      expect(post.headers['Content-Type'], 'application/json');
      expect(post.body, contains('"name": "Budi"'));
      expect(post.hasBody, isTrue);
    });

    test('variabel file diselesaikan dengan environment dan bersarang', () {
      final doc = HttpFileDocument.parse(_sample);
      final map = doc.variablesMap(
        environment: const <String, String>{'token': 'rahasia'},
      );
      expect(map['baseUrl'], 'https://contoh.com');
      expect(map['id'], '7');
      expect(map['token'], 'rahasia');

      final overridden = doc.variablesMap(
        environment: const <String, String>{'scheme': 'http'},
      );
      expect(overridden['baseUrl'], 'http://contoh.com');

      final chips = doc.fileVariables(
        environment: const <String, String>{'scheme': 'http'},
      );
      expect(
        chips.firstWhere((v) => v.name == 'baseUrl').value,
        'http://contoh.com',
      );
    });

    test('dokumen kosong dan hanya komentar tidak punya request', () {
      expect(HttpFileDocument.parse('').isEmpty, isTrue);
      expect(HttpFileDocument.parse('').requests, isEmpty);
      expect(HttpFileDocument.parse('# komentar\n@a = 1\n').isEmpty, isTrue);
      expect(HttpFileDocument.empty().isEmpty, isTrue);
      expect(HttpFileDocument.empty().serialize(), isEmpty);
    });

    test('metode TRACE dan CONNECT dikenali sebagai request', () {
      final doc = HttpFileDocument.parse(
        '### Trace\nTRACE https://contoh.com/a\n\n### Connect\nCONNECT https://contoh.com:443\n',
      );
      expect(doc.requests.map((request) => request.method), <String>[
        'TRACE',
        'CONNECT',
      ]);
    });

    test('blok request tanpa judul memakai nama kosong', () {
      final doc = HttpFileDocument.parse('GET https://contoh.com/a');
      expect(doc.requests.single.name, '');
      expect(doc.requests.single.url, 'https://contoh.com/a');
    });
  });

  group('HttpFileDocument.serialize', () {
    test('dokumen yang tidak diubah ditulis apa adanya (kecuali CRLF)', () {
      final doc = HttpFileDocument.parse(_sample);
      expect(doc.serialize(), _sample);
      final crlf =
          HttpFileDocument.parse('GET https://contoh.com\r\nAccept: */*\r\n');
      expect(crlf.serialize(), 'GET https://contoh.com\nAccept: */*\n');
    });

    test(
        'updateRequest mengubah nama, URL, header, body, dan mempertahankan komentar',
        () {
      final doc = HttpFileDocument.parse(_sample);
      final original = doc.requests[0];
      final updated = doc.updateRequest(
        0,
        original.copyWith(
          name: 'Ambil pengguna baru',
          method: 'PATCH',
          url: '{{baseUrl}}/users/{{id}}?limit=5',
          headers: <String, String>{
            'Accept': 'application/json',
            'X-Trace': 'abc',
          },
          body: '{"ok":true}',
        ),
      );
      final text = updated.serialize();
      expect(text, contains('# komentar awal'));
      expect(text, contains('@baseUrl = {{scheme}}://contoh.com'));
      expect(text, contains('### Ambil pengguna baru'));
      expect(text, contains('# komentar request'));
      expect(text, contains('@id = 7'));
      expect(text, contains('PATCH {{baseUrl}}/users/{{id}}?limit=5'));
      expect(text, contains('X-Trace: abc'));
      expect(text, contains('{"ok":true}'));
      expect(text, contains('### Buat pengguna'));

      final reparsed = HttpFileDocument.parse(text);
      expect(reparsed.requests.length, 2);
      expect(reparsed.requests[0].name, 'Ambil pengguna baru');
      expect(reparsed.requests[0].method, 'PATCH');
      expect(reparsed.requests[0].url, '{{baseUrl}}/users/{{id}}?limit=5');
      expect(reparsed.requests[0].headers['X-Trace'], 'abc');
      expect(reparsed.requests[0].body, '{"ok":true}');
      expect(reparsed.requests[1].name, 'Buat pengguna');
    });

    test('nama request tanpa judul menambah heading saat diganti', () {
      final doc = HttpFileDocument.parse(
        '# awal\nGET https://contoh.com/a\n',
      );
      final text = doc
          .updateRequest(
            0,
            doc.requests.single.copyWith(name: 'Baru', body: ''),
          )
          .serialize();
      expect(text, '# awal\n### Baru\nGET https://contoh.com/a');
      expect(HttpFileDocument.parse(text).requests.single.name, 'Baru');
    });

    test('menghapus judul request menulis heading kosong', () {
      final doc =
          HttpFileDocument.parse('### Lama\nGET https://contoh.com/a\n');
      final text = doc
          .updateRequest(0, doc.requests.single.copyWith(name: ''))
          .serialize();
      expect(text, '###\nGET https://contoh.com/a');
    });

    test('body kosong menghapus body lama', () {
      final doc =
          HttpFileDocument.parse('### A\nPOST https://contoh.com\n\nlama');
      final text = doc
          .updateRequest(
            0,
            doc.requests.single.copyWith(
              headers: const <String, String>{'Accept': '*/*'},
              body: '',
            ),
          )
          .serialize();
      expect(text, '### A\nPOST https://contoh.com\nAccept: */*');
    });
  });

  group('HttpFileDocument request management', () {
    test('addRequest menambah request berjudul di akhir dan bisa disimpan', () {
      final doc = HttpFileDocument.parse(_sample);
      final added = doc.addRequest(
        HttpRequestTemplate(
          name: 'Hapus pengguna',
          method: 'DELETE',
          url: '{{baseUrl}}/users/{{id}}',
          headers: const <String, String>{'X-Reason': 'test'},
        ),
      );
      expect(added.requests.length, 3);
      expect(added.requests.last.name, 'Hapus pengguna');
      final reparsed = HttpFileDocument.parse(added.serialize());
      expect(reparsed.requests.length, 3);
      expect(reparsed.requests.last.method, 'DELETE');
      expect(reparsed.requests.last.headers['X-Reason'], 'test');
    });

    test('addRequest tanpa nama tidak menambah heading', () {
      final doc = HttpFileDocument.empty().addRequest(
        HttpRequestTemplate(
          name: '  ',
          method: 'GET',
          url: 'https://contoh.com',
        ),
      );
      expect(doc.requests.length, 1);
      expect(doc.serialize(), 'GET https://contoh.com');
    });

    test('duplicateRequest menyalin tepat setelah sumber', () {
      final doc = HttpFileDocument.parse(_sample);
      final copied = doc.duplicateRequest(0, newName: 'Salinan');
      expect(copied.requests.length, 3);
      expect(copied.requests[0].name, 'Ambil pengguna');
      expect(copied.requests[1].name, 'Salinan');
      expect(copied.requests[1].headers['Authorization'], 'Bearer {{token}}');
      expect(copied.requests[2].name, 'Buat pengguna');
      final reparsed = HttpFileDocument.parse(copied.serialize());
      expect(reparsed.requests[1].name, 'Salinan');
      expect(reparsed.requests[1].url, contains('{{id}}'));
    });

    test('removeRequest menghapus blok yang dipilih saja', () {
      final doc = HttpFileDocument.parse(_sample);
      final removed = doc.removeRequest(0);
      expect(removed.requests.length, 1);
      expect(removed.requests.single.name, 'Buat pengguna');
      final reparsed = HttpFileDocument.parse(removed.serialize());
      expect(reparsed.requests.single.name, 'Buat pengguna');
      expect(
          reparsed.declaredVariables.map((v) => v.name), contains('baseUrl'));
      final empty = removed.removeRequest(0);
      expect(empty.isEmpty, isTrue);
    });

    test('index di luar jangkauan ditolak', () {
      final doc = HttpFileDocument.parse(_sample);
      expect(
        () => doc.updateRequest(
          2,
          doc.requests.first,
        ),
        throwsRangeError,
      );
    });
  });

  group('query helper', () {
    test('splitHttpQuery memisahkan base dan parameter yang didekode', () {
      final split = splitHttpQuery(
        'https://contoh.com/a?nama=Budi%20Santoso&kosong=&flag&q={{kata}}',
      );
      expect(split.base, 'https://contoh.com/a');
      expect(split.params.map((e) => e.key).toList(),
          <String>['nama', 'kosong', 'flag', 'q']);
      expect(split.params[0].value, 'Budi Santoso');
      expect(split.params[1].value, '');
      expect(split.params[2].value, '');
      expect(split.params[3].value, '{{kata}}');
    });

    test('URL tanpa query atau query kosong', () {
      final plain = splitHttpQuery('https://contoh.com/a');
      expect(plain.base, 'https://contoh.com/a');
      expect(plain.params, isEmpty);
      final empty = splitHttpQuery('https://contoh.com/a?');
      expect(empty.base, 'https://contoh.com/a');
      expect(empty.params, isEmpty);
    });

    test('buildHttpUrl meng-encode nilai tetapi mempertahankan {{var}}', () {
      final url = buildHttpUrl(
        'https://contoh.com/a',
        <MapEntry<String, String>>[
          const MapEntry<String, String>('cari', 'a b&c'),
          const MapEntry<String, String>('token', '{{token}}'),
          const MapEntry<String, String>('  ', ''),
        ],
      );
      expect(url, 'https://contoh.com/a?cari=a+b%26c&token={{token}}');
      expect(
        buildHttpUrl(
            'https://contoh.com/a', const <MapEntry<String, String>>[]),
        'https://contoh.com/a',
      );
    });

    test('parameter kosong tetapi nilai ada tetap ditulis', () {
      final url = buildHttpUrl(
        'https://contoh.com',
        const <MapEntry<String, String>>[MapEntry('', 'nilai')],
      );
      expect(url, 'https://contoh.com?=nilai');
    });
  });
}
