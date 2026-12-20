import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/saf_folder.dart';

void main() {
  const folder = SafFolderInfo(
    id: 'saf-1',
    name: 'Dokumen',
    uri:
        'content://com.android.externalstorage.documents/tree/primary%3ADokumen',
  );

  test('encode/decode folder list mempertahankan data valid', () {
    final raw = encodeSafFolders(const <SafFolderInfo>[folder]);
    final decoded = decodeSafFolders(raw);
    expect(decoded, hasLength(1));
    expect(decoded.single.id, 'saf-1');
    expect(decoded.single.name, 'Dokumen');
    expect(decoded.single.uri, folder.uri);
  });

  test('decode menolak data rusak dan duplikat', () {
    expect(decodeSafFolders('bukan json'), isEmpty);
    expect(decodeSafFolders('{"id":"x"}'), isEmpty);
    expect(
      decodeSafFolders(
        '[{"id":"a","name":"A","uri":"content://tree/1"},'
        '{"id":"a","name":"B","uri":"content://tree/2"},'
        '{"id":"c","name":"C","uri":"content://tree/1"},'
        '{"id":"..","name":"D","uri":"content://tree/3"}]',
      ),
      hasLength(1),
    );
    expect(isSafTreeUriValue('file:///sdcard'), isFalse);
    expect(isSafTreeUriValue('content://'), isFalse);
  });

  test('validasi id folder dan nama entry', () {
    expect(isValidSafFolderId('saf-1'), isTrue);
    expect(isValidSafFolderId('..'), isFalse);
    expect(isValidSafFolderId('a/b'), isFalse);
    expect(isValidSafFolderId('a\\b'), isFalse);
    expect(isValidSafEntryName('app.js'), isTrue);
    expect(isValidSafEntryName('..'), isFalse);
    expect(isValidSafEntryName('a/b'), isFalse);
    expect(isValidSafEntryName(List.filled(256, 'a').join()), isFalse);
  });

  test('segmen path menolak traversal dan path absolut', () {
    expect(safPathSegments('src/main.dart'), <String>['src', 'main.dart']);
    expect(safPathSegments('../rahasia.txt'), isNull);
    expect(safPathSegments('/data.txt'), isNull);
    expect(safPathSegments('a//b'), isNull);
    expect(safPathSegments(r'a\b'), isNull);
    expect(safMirrorPath('/app/saf_mirror', 'saf-1', 'src/a.dart'),
        '/app/saf_mirror/saf-1/src/a.dart');
    expect(safMirrorPath('/app/saf_mirror', '../x', 'a.dart'), isNull);
    expect(safMirrorPath('/app/saf_mirror', 'saf-1', '../a.dart'), isNull);
  });

  test('path relatif cermin hanya menerima folder yang valid', () {
    expect(
      safMirrorRelativePath('/app/saf_mirror', '/app/saf_mirror/saf-1/a/b.txt'),
      'saf-1/a/b.txt',
    );
    expect(
      safMirrorRelativePath('/app/saf_mirror', '/app/saf_mirror/file.txt'),
      isNull,
    );
    expect(
      safMirrorRelativePath('/app/saf_mirror', '/app/lain/file.txt'),
      isNull,
    );
    expect(
      safMirrorRelativePath('/app/saf_mirror', '/app/saf_mirror/saf-1/../x'),
      isNull,
    );
  });

  test('helper nama, induk, dan MIME', () {
    expect(safParentPath('src/lib/main.dart'), 'src/lib');
    expect(safParentPath('index.html'), '');
    expect(safBaseName('src/lib/main.dart'), 'main.dart');
    expect(safBaseName('index.html'), 'index.html');
    expect(safMimeForName('foto.PNG'), 'image/png');
    expect(safMimeForName('app.dart'), 'text/plain');
    expect(safMimeForName('data.bin'), 'application/octet-stream');
  });
}
