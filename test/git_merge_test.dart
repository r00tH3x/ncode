import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_merge.dart';

void main() {
  group('merge teks tiga arah', () {
    test('perubahan tidak tumpang tindih digabung otomatis', () {
      const base = 'satu\ndua\ntiga\nempat\n';
      const local = 'satu lokal\ndua\ntiga\nempat\n';
      const remote = 'satu\ndua\ntiga\nempat remote\n';
      final result = mergeTextThreeWay(
        base: base,
        local: local,
        remote: remote,
        localLabel: 'HEAD',
        remoteLabel: 'origin/main',
      );
      expect(result.conflicted, isFalse);
      expect(result.conflictCount, 0);
      expect(result.text, 'satu lokal\ndua\ntiga\nempat remote\n');
    });

    test('perubahan pada baris sama menghasilkan penanda konflik', () {
      final result = mergeTextThreeWay(
        base: 'a\nnilai lama\nc\n',
        local: 'a\nnilai lokal\nc\n',
        remote: 'a\nnilai remote\nc\n',
        localLabel: 'HEAD',
        remoteLabel: 'origin/main',
      );
      expect(result.conflicted, isTrue);
      expect(result.conflictCount, 1);
      expect(
        result.text,
        'a\n<<<<<<< HEAD\nnilai lokal\n=======\nnilai remote\n'
        '>>>>>>> origin/main\nc\n',
      );
    });

    test('perubahan identik di kedua sisi tidak dianggap konflik', () {
      final result = mergeTextThreeWay(
        base: 'a\nb\nc\n',
        local: 'a\nsama\nc\n',
        remote: 'a\nsama\nc\n',
      );
      expect(result.conflicted, isFalse);
      expect(result.text, 'a\nsama\nc\n');
    });

    test('penambahan dan penghapusan berbeda baris aman', () {
      const base = 'a\nb\nc\nd\n';
      const local = 'a\nb lokal\nc\nd\nbaru\n';
      const remote = 'a\nb\nc remote\nd\n';
      final result =
          mergeTextThreeWay(base: base, local: local, remote: remote);
      expect(result.conflicted, isFalse);
      expect(result.text, 'a\nb lokal\nc remote\nd\nbaru\n');
    });

    test('konflik mempertahankan baris CRLF dan label dibersihkan', () {
      final result = mergeTextThreeWay(
        base: 'a\r\nlama\r\n',
        local: 'a\r\nlokal\r\n',
        remote: 'a\r\nremote\r\n',
        remoteLabel: 'origin/main\naneh',
      );
      expect(result.conflicted, isTrue);
      expect(
        result.text,
        'a\r\n<<<<<<< HEAD\r\nlokal\r\n=======\r\nremote\r\n'
        '>>>>>>> origin/main aneh\r\n',
      );
    });
  });
}
