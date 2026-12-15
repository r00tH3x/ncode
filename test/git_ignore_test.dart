import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_ignore.dart';

void main() {
  group('GitIgnoreMatcher', () {
    test('komentar, pola basename, folder, dan negasi', () {
      final matcher = const GitIgnoreMatcher.empty().extend('', '''
# komentar
*.log
!penting.log
build/
.env
''');
      expect(matcher.isIgnored('app.log', isDirectory: false), isTrue);
      expect(matcher.isIgnored('logs/app.log', isDirectory: false), isTrue);
      expect(matcher.isIgnored('penting.log', isDirectory: false), isFalse);
      expect(matcher.isIgnored('build', isDirectory: true), isTrue);
      expect(matcher.isIgnored('build', isDirectory: false), isFalse);
      expect(matcher.isIgnored('.env', isDirectory: false), isTrue);
      expect(matcher.isIgnored('src/.env', isDirectory: false), isTrue);
    });

    test('pola berakar dan berpola slash hanya cocok relatif folder aturan',
        () {
      final matcher = const GitIgnoreMatcher.empty().extend('', '''
/config.json
docs/*.tmp
**/cache
''').extend('sub', '''
*.txt
!simpan.txt
/root.md
''');
      expect(matcher.isIgnored('config.json', isDirectory: false), isTrue);
      expect(matcher.isIgnored('sub/config.json', isDirectory: false), isFalse);
      expect(matcher.isIgnored('docs/a.tmp', isDirectory: false), isTrue);
      expect(
          matcher.isIgnored('docs/nested/a.tmp', isDirectory: false), isFalse);
      expect(matcher.isIgnored('a/b/cache', isDirectory: true), isTrue);
      expect(matcher.isIgnored('cache', isDirectory: false), isTrue);
      expect(matcher.isIgnored('sub/catatan.txt', isDirectory: false), isTrue);
      expect(matcher.isIgnored('sub/simpan.txt', isDirectory: false), isFalse);
      expect(matcher.isIgnored('sub/root.md', isDirectory: false), isTrue);
      expect(
          matcher.isIgnored('sub/deep/root.md', isDirectory: false), isFalse);
      expect(matcher.isIgnored('sub.txt', isDirectory: false), isFalse);
    });

    test('pola glob bintang, tanda tanya, dan kelas karakter', () {
      final matcher = const GitIgnoreMatcher.empty().extend('', r'''
file?.txt
[ab]cd.txt
deep/**/x.tmp
!deep/keep/y.tmp
''');
      expect(matcher.isIgnored('file1.txt', isDirectory: false), isTrue);
      expect(matcher.isIgnored('file10.txt', isDirectory: false), isFalse);
      expect(matcher.isIgnored('acd.txt', isDirectory: false), isTrue);
      expect(matcher.isIgnored('ccd.txt', isDirectory: false), isFalse);
      expect(matcher.isIgnored('deep/x.tmp', isDirectory: false), isTrue);
      expect(matcher.isIgnored('deep/a/b/x.tmp', isDirectory: false), isTrue);
    });
  });
}
