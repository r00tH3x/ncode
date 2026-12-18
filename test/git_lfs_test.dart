import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_lfs.dart';

const String _validPointer = 'version https://git-lfs.github.com/spec/v1\n'
    'oid sha256:4d7a214614ab2935c943f9e0ff69d22eadbb8f32b1258daa'
    'a2e0812e0b5d1234\n'
    'size 123456789\n';

void main() {
  group('Git LFS pointer', () {
    test('mengurai pointer standar tiga baris', () {
      final pointer = parseGitLfsPointer(_validPointer)!;
      expect(pointer.version, 'https://git-lfs.github.com/spec/v1');
      expect(pointer.algorithm, 'sha256');
      expect(pointer.digest.length, 64);
      expect(pointer.oid, startsWith('sha256:'));
      expect(pointer.size, 123456789);
      expect(pointer.raw, _validPointer);
    });

    test('menoleransi CRLF, baris kosong di ujung, dan versi v2', () {
      final crlf = _validPointer.replaceAll('\n', '\r\n');
      expect(parseGitLfsPointer(crlf)?.size, 123456789);
      expect(parseGitLfsPointer(_validPointer.replaceAll('v1', 'v2'))?.size,
          123456789);
      expect(parseGitLfsPointer('$_validPointer\n\n')?.size, 123456789);
      expect(parseGitLfsPointer('\n'), isNull);
    });

    test('menolak teks biasa, OID rusak, ukuran negatif, dan baris ekstra', () {
      expect(parseGitLfsPointer(''), isNull);
      expect(parseGitLfsPointer('hello world\n'), isNull);
      expect(
        parseGitLfsPointer(
          _validPointer.replaceFirst('sha256:', 'sha256:zz'),
        ),
        isNull,
      );
      expect(
        parseGitLfsPointer(
          _validPointer.replaceFirst('sha256:', 'sha512:'),
        ),
        isNull,
      );
      expect(
        parseGitLfsPointer(
          _validPointer.replaceFirst('size 123456789', 'size -1'),
        ),
        isNull,
      );
      expect(
        parseGitLfsPointer(
          _validPointer.replaceFirst('size 123456789', 'size 0123'),
        ),
        isNull,
      );
      expect(parseGitLfsPointer('${_validPointer}extra line\n'), isNull);
      expect(
        parseGitLfsPointer(
          _validPointer.replaceFirst('https://git-lfs.github.com', 'ftp://x'),
        ),
        isNull,
      );
    });

    test('batas 1024 byte dihitung dalam UTF-8', () {
      const prefix = _validPointer;
      final padding = 'a' * (kGitLfsPointerMaxBytes - prefix.length + 1);
      expect(parseGitLfsPointer(prefix + padding), isNull);
      expect(parseGitLfsPointer('\u{1f600}' * 300), isNull);
      // Pointer dengan komentar Unicode tetap ditolak karena bukan 3 baris.
      expect(parseGitLfsPointer('$prefixé'), isNull);
    });
  });
}
