import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/http_environment.dart';

void main() {
  group('HttpEnvironment', () {
    test('asMap mengabaikan nama kosong dan menyimpan rahasia', () {
      const environment = HttpEnvironment(
        id: 'dev',
        name: 'Development',
        variables: <HttpEnvVariable>[
          HttpEnvVariable(name: 'baseUrl', value: 'https://dev.contoh.com'),
          HttpEnvVariable(name: 'token', value: 'rahasia', secret: true),
          HttpEnvVariable(name: '  ', value: 'abaikan'),
        ],
      );

      expect(environment.asMap, <String, String>{
        'baseUrl': 'https://dev.contoh.com',
        'token': 'rahasia',
      });
      expect(environment.secretValues, <String>['rahasia']);
    });

    test('encode dan decode mempertahankan variabel rahasia', () {
      const environment = HttpEnvironment(
        id: 'prod',
        name: 'Production',
        variables: <HttpEnvVariable>[
          HttpEnvVariable(name: 'baseUrl', value: 'https://api.contoh.com'),
          HttpEnvVariable(name: 'apiKey', value: 'kunci', secret: true),
        ],
      );

      final encoded = encodeHttpEnvironments(<HttpEnvironment>[environment]);
      final decoded = decodeHttpEnvironments(encoded);

      expect(decoded.length, 1);
      expect(decoded.single.id, 'prod');
      expect(decoded.single.name, 'Production');
      expect(decoded.single.variables.length, 2);
      expect(decoded.single.variables[0].name, 'baseUrl');
      expect(decoded.single.variables[1].secret, isTrue);
      expect(decoded.single.variables[1].value, 'kunci');
    });

    test('data rusak/kosong tidak melempar error', () {
      expect(decodeHttpEnvironments(null), isEmpty);
      expect(decodeHttpEnvironments('bukan json'), isEmpty);
      expect(decodeHttpEnvironments('{}'), isEmpty);
      expect(decodeHttpEnvironments('[1, 2]'), isEmpty);
    });

    test('environment contoh berisi dev/staging/prod', () {
      final environments = defaultHttpEnvironments();
      expect(environments.map((item) => item.name), <String>[
        'Development',
        'Staging',
        'Production',
      ]);
      for (final environment in environments) {
        expect(environment.asMap.containsKey('baseUrl'), isTrue);
        expect(environment.secretValues, isEmpty);
      }
    });
  });

  group('maskHttpSecrets', () {
    test('menyamarkan nilai dan mendahulukan yang terpanjang', () {
      final masked = maskHttpSecrets(
        'token abc123 dan abc',
        <String>['abc', 'abc123', ''],
      );
      expect(masked, 'token •••••• dan ••••••');
      expect(masked.contains('abc'), isFalse);
    });

    test('teks tanpa rahasia tidak berubah', () {
      expect(maskHttpSecrets('halo', const <String>[]), 'halo');
    });
  });
}
