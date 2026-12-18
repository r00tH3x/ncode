import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/settings_search.dart';

void main() {
  group('pencarian pengaturan', () {
    test('query kosong selalu cocok', () {
      expect(settingsMatchesQuery('', const <String>[]), isTrue);
      expect(settingsMatchesQuery('   ', const <String>['Git lokal']), isTrue);
    });

    test('tidak peka besar-kecil huruf dan semua kata harus muncul', () {
      final texts = <String>['Git lokal', 'Buat commit dan lihat diff'];
      expect(settingsMatchesQuery('GIT LOKAL', texts), isTrue);
      expect(settingsMatchesQuery('git   diff', texts), isTrue);
      expect(settingsMatchesQuery('git remote', texts), isFalse);
      expect(settingsMatchesQuery('lokal git', texts), isTrue);
    });

    test('token boleh cocok di teks berbeda', () {
      const texts = <String>['Tema editor', 'Monokai Sublime'];
      expect(settingsMatchesQuery('tema monokai', texts), isTrue);
      expect(settingsMatchesQuery('editor gelap', texts), isFalse);
    });
  });
}
