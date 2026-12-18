import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_lfs.dart';

const String _validPointer = 'version https://git-lfs.github.com/spec/v1\n'
    'oid sha256:4d7a214614ab2935c943f9e0ff69d22eadbb8f32b1258daa'
    'a2e0812e0b5d1234\n'
    'size 123456789\n';

const String _digest =
    '4d7a214614ab2935c943f9e0ff69d22eadbb8f32b1258daaa2e0812e0b5d1234';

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

    test('pembuat pointer kanonik dan validasi digest', () {
      expect(isValidGitLfsDigest(_digest), isTrue);
      expect(isValidGitLfsDigest(_digest.toUpperCase()), isFalse);
      expect(isValidGitLfsDigest('${_digest.substring(1)}g'), isFalse);
      expect(isValidGitLfsDigest('sha256:$_digest'), isFalse);
      expect(buildGitLfsPointerText(_digest, 0), contains('size 0\n'));
      expect(
        () => buildGitLfsPointerText(_digest, -1),
        throwsArgumentError,
      );
      expect(
        () => buildGitLfsPointerText('abc', 1),
        throwsArgumentError,
      );

      final pointer = makeGitLfsPointer(_digest, 42);
      expect(pointer.oid, 'sha256:$_digest');
      expect(pointer.version, 'https://git-lfs.github.com/spec/v1');
      expect(pointer.size, 42);
      expect(pointer.canonicalText(), pointer.raw);
      final parsed = parseGitLfsPointer(pointer.raw)!;
      expect(parsed.digest, _digest);
      expect(parsed.size, 42);
    });

    test('parse byte menolak UTF-8 rusak dan terlalu besar', () {
      final bytes = utf8.encode(
        buildGitLfsPointerText(_digest, 7),
      );
      expect(parseGitLfsPointerBytes(bytes)?.digest, _digest);
      expect(
        parseGitLfsPointerBytes(<int>[...bytes, 0xff]),
        isNull,
      );
      expect(
        parseGitLfsPointerBytes(
          utf8.encode(buildGitLfsPointerText(_digest, 7)) +
              List<int>.filled(kGitLfsPointerMaxBytes, 0x20),
        ),
        isNull,
      );
    });
  });

  group('Git LFS object store', () {
    late Directory temp;
    late GitLfsObjectStore store;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('ncode_lfs_store_');
      store = GitLfsObjectStore(temp.path);
    });

    tearDown(() async {
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });

    test('menulis objek terverifikasi dan membaca kembali', () async {
      final bytes = Uint8List.fromList(List<int>.generate(256, (i) => i));
      final digest = sha256.convert(bytes).toString();
      final ref = GitLfsObjectRef(digest: digest, size: bytes.length);
      expect(ref.isValid, isTrue);
      expect(ref.oid, 'sha256:$digest');
      expect(ref, GitLfsObjectRef(digest: digest, size: bytes.length));

      expect(await store.hasValid(ref), isFalse);
      expect(await store.readValid(ref), isNull);
      expect(await store.listDigests(), isEmpty);

      await store.writeVerified(ref, bytes);
      expect(await store.hasValid(ref), isTrue);
      expect(await store.readValid(ref), bytes);
      expect(
        await store.fileFor(digest).exists(),
        isTrue,
      );
      expect(
        store.fileFor(digest).path.replaceAll('\\', '/'),
        endsWith(
          '/.git/lfs/objects/${digest.substring(0, 2)}/'
          '${digest.substring(2, 4)}/$digest',
        ),
      );
      expect(await store.listDigests(), <String>[digest]);
      expect(
        await store.hasValid(
          GitLfsObjectRef(digest: digest, size: bytes.length + 1),
        ),
        isFalse,
      );
    });

    test('menolak objek dengan ukuran atau hash salah', () async {
      final bytes = utf8.encode('halo lfs\n');
      final digest = sha256.convert(bytes).toString();
      final ref = GitLfsObjectRef(digest: digest, size: bytes.length);

      await expectLater(
        store.writeVerified(ref, utf8.encode('halo lfs!')),
        throwsArgumentError,
      );
      await expectLater(
        store.writeVerified(
          GitLfsObjectRef(
            digest: sha256.convert(utf8.encode('lain')).toString(),
            size: bytes.length,
          ),
          bytes,
        ),
        throwsArgumentError,
      );
      final invalid = GitLfsObjectRef(digest: 'zz', size: 3);
      expect(invalid.isValid, isFalse);
      expect(await store.hasValid(invalid), isFalse);
      expect(await store.readValid(invalid), isNull);
      await expectLater(
          store.writeVerified(invalid, bytes), throwsArgumentError);
      await expectLater(
        store.writeRaw('bukan-digest', bytes),
        throwsArgumentError,
      );
      expect(() => store.fileFor('zz'), throwsArgumentError);
    });

    test('mendeteksi file rusak, menimpa, dan menghapus objek', () async {
      final bytes = Uint8List.fromList(List<int>.filled(64, 7));
      final digest = sha256.convert(bytes).toString();
      final ref = GitLfsObjectRef(digest: digest, size: bytes.length);
      await store.writeVerified(ref, bytes);

      final file = store.fileFor(digest);
      final corrupted = Uint8List.fromList(bytes)..[10] = 8;
      await file.writeAsBytes(corrupted);
      expect(await store.hasValid(ref), isFalse);
      expect(await store.readValid(ref), isNull);

      await store.writeRaw(digest, bytes);
      expect(await store.readValid(ref), bytes);

      await file.writeAsBytes(bytes.sublist(0, 10));
      expect(await store.hasValid(ref), isFalse);

      await store.writeRaw(digest, bytes);
      await store.delete(digest);
      expect(await file.exists(), isFalse);
      expect(await store.listDigests(), isEmpty);
      await store.delete(digest);
    });
  });

  group('Git LFS .gitattributes', () {
    test('mengurai aturan filter=lfs, negasi, dan komentar', () {
      const content = '''
# komentar
*.bin filter=lfs diff=lfs merge=lfs -text
*.txt -filter
!filter
*.tmp filter=other
*.raw filter=lfs -filter
"berkas dengan spasi.dat" filter=lfs
tanpa_atribut
*.log !filter
/anchored.dat filter=lfs
''';
      final rules = parseGitLfsAttributes(content, '');
      expect(rules.length, 7);
      final attrs = GitLfsAttributes(rules);
      expect(attrs.isLfsPath('foto.bin'), isTrue);
      expect(attrs.isLfsPath('sub/foto.bin'), isTrue);
      expect(attrs.isLfsPath('a.txt'), isFalse);
      expect(attrs.isLfsPath('a.tmp'), isFalse);
      expect(attrs.isLfsPath('a.raw'), isFalse);
      expect(attrs.isLfsPath('a.log'), isFalse);
      expect(attrs.isLfsPath('berkas dengan spasi.dat'), isTrue);
      expect(attrs.isLfsPath('anchored.dat'), isTrue);
      expect(attrs.isLfsPath('sub/anchored.dat'), isFalse);
      expect(attrs.isEmpty, isFalse);
      expect(const GitLfsAttributes.empty().isEmpty, isTrue);
      expect(const GitLfsAttributes.empty().isLfsPath('a.bin'), isFalse);
    });

    test('pola glob: bintang, **, ?, kelas karakter, escape', () {
      const content = '''
**/*.log filter=lfs
a/**/b.txt filter=lfs
foto-?.jpg filter=lfs
[ab].dat filter=lfs
[!ab].dat filter=lfs
\\*.literal filter=lfs
dir/*.png filter=lfs
''';
      final attrs = GitLfsAttributes(parseGitLfsAttributes(content, ''));
      expect(attrs.isLfsPath('app.log'), isTrue);
      expect(attrs.isLfsPath('deep/a/b/app.log'), isTrue);
      expect(attrs.isLfsPath('app.log.txt'), isFalse);
      expect(attrs.isLfsPath('a/b.txt'), isTrue);
      expect(attrs.isLfsPath('a/x/y/b.txt'), isTrue);
      expect(attrs.isLfsPath('a/x/b.txt'), isTrue);
      expect(attrs.isLfsPath('b/b.txt'), isFalse);
      expect(attrs.isLfsPath('foto-1.jpg'), isTrue);
      expect(attrs.isLfsPath('foto-12.jpg'), isFalse);
      expect(attrs.isLfsPath('a.dat'), isTrue);
      expect(attrs.isLfsPath('b.dat'), isTrue);
      expect(attrs.isLfsPath('c.dat'), isTrue);
      expect(attrs.isLfsPath('d.dat'), isTrue);
      expect(attrs.isLfsPath('*.literal'), isTrue);
      expect(attrs.isLfsPath('x.literal'), isFalse);
      expect(attrs.isLfsPath('dir/a.png'), isTrue);
      expect(attrs.isLfsPath('sub/dir/a.png'), isFalse);
    });

    test('aturan folder lebih dalam menimpa akar', () {
      final attrs = GitLfsAttributes.fromFiles(<String, String>{
        'nested/.gitattributes': '*.dat -filter\nkhusus.dat filter=lfs\n',
        '.gitattributes': '*.dat filter=lfs\n',
        'nested/sub/.gitattributes': '*.dat filter=lfs\n',
      });
      expect(attrs.isLfsPath('a.dat'), isTrue);
      expect(attrs.isLfsPath('nested/a.dat'), isFalse);
      expect(attrs.isLfsPath('nested/sub/a.dat'), isTrue);
      expect(attrs.isLfsPath('nested/sub/deep/a.dat'), isTrue);
      expect(attrs.isLfsPath('nested/khusus.dat'), isTrue);
      expect(attrs.isLfsPath('nested/sub/khusus.dat'), isTrue);
      expect(attrs.isLfsPath('lain/b.dat'), isTrue);
      // Aturan folder lain tidak bocor ke folder ini.
      final scoped = GitLfsAttributes.fromFiles(<String, String>{
        'docs/.gitattributes': '*.svg filter=lfs\n',
      });
      expect(scoped.isLfsPath('docs/logo.svg'), isTrue);
      expect(scoped.isLfsPath('docs/sub/logo.svg'), isTrue);
      expect(scoped.isLfsPath('gambar/logo.svg'), isFalse);
      expect(scoped.isLfsPath('docs/logo.png'), isFalse);
    });

    test('baris kosong dan filter tidak lengkap diabaikan', () {
      final attrs =
          GitLfsAttributes(parseGitLfsAttributes('  \n# x\n*.a\n', ''));
      expect(attrs.isEmpty, isTrue);
    });
  });
}
