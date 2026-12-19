import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/language_registry.dart';

void main() {
  test('ekstensi file dipetakan ke bahasa yang tepat', () {
    expect(languageForPath('/tmp/proyek/index.html').id, 'html');
    expect(languageForPath('/tmp/proyek/style.css').id, 'css');
    expect(languageForPath('/tmp/proyek/app.js').id, 'js');
    expect(languageForPath('/tmp/proyek/App.jsx').id, 'jsx');
    expect(languageForPath('/tmp/proyek/app.ts').id, 'ts');
    expect(languageForPath('/tmp/proyek/App.tsx').id, 'tsx');
    expect(languageForPath('/tmp/proyek/data.json').id, 'json');
    expect(languageForPath('/tmp/proyek/main.dart').id, 'dart');
    expect(languageForPath('/tmp/proyek/script.py').id, 'python');
    expect(languageForPath('/tmp/proyek/README.md').id, 'markdown');
  });

  test('ekstensi tidak dikenal memakai teks biasa', () {
    expect(languageForPath('/tmp/proyek/catatan.xyz').id, 'plaintext');
    expect(languageForPath('/tmp/proyek/TANPA-EKSTENSI').id, 'plaintext');
  });

  test('ekstensi tidak peka huruf besar/kecil', () {
    expect(languageForPath('/tmp/FOTO.HTML').id, 'html');
    expect(languageForPath('/tmp/Aplikasi.JS').id, 'js');
  });

  test('file biner dikenali', () {
    expect(isBinaryFile('/tmp/gambar.png'), isTrue);
    expect(isBinaryFile('/tmp/foto.avif'), isTrue);
    expect(isBinaryFile('/tmp/foto.heic'), isTrue);
    expect(isBinaryFile('/tmp/arsip.zip'), isTrue);
    expect(isBinaryFile('/tmp/kode.dex'), isTrue);
    expect(isBinaryFile('/tmp/modul.wasm'), isTrue);
    expect(isBinaryFile('/tmp/data.sqlite3'), isTrue);
    expect(isBinaryFile('/tmp/index.html'), isFalse);
    expect(isBinaryFile('/tmp/logo.svg'), isFalse);
  });

  test('extensionOf mengambil ekstensi terakhir', () {
    expect(extensionOf('/tmp/a/b.min.js'), 'js');
    expect(extensionOf('/tmp/tanpa-titik'), '');
    expect(extensionOf('C:\\proyek\\file.css'), 'css');
  });

  test('label bahasa dicari berdasarkan id', () {
    expect(languageLabelForId('js'), 'JavaScript');
    expect(languageLabelForId('tsx'), 'TSX');
    expect(languageLabelForId('tidak-ada'), kPlaintextLanguage.label);
  });
}
