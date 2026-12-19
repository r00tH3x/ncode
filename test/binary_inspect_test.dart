import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/binary_inspect.dart';

Uint8List _bytes(List<int> values) => Uint8List.fromList(values);

Uint8List _ascii(String text) => Uint8List.fromList(text.codeUnits);

Uint8List _join(List<List<int>> parts) => Uint8List.fromList(
      parts.expand((part) => part).toList(growable: false),
    );

void main() {
  test('mengenali jenis penampil dari ekstensi', () {
    expect(isRasterImagePath('/tmp/FOTO.PNG'), isTrue);
    expect(isRasterImagePath('/tmp/foto.webp'), isTrue);
    expect(isRasterImagePath('/tmp/foto.svg'), isFalse);
    expect(isSvgPath('/tmp/ikon.SVG'), isTrue);
    expect(isSvgPath('/tmp/ikon.svgz'), isFalse);
    expect(isImageViewerPath('/tmp/ikon.svg'), isTrue);
    expect(isImageViewerPath('/tmp/app.dart'), isFalse);
    expect(isBinaryViewerPath('/tmp/apk.apk'), isTrue);
    expect(isBinaryViewerPath('/tmp/anim.svgz'), isTrue);
    expect(isBinaryViewerPath('/tmp/foto.png'), isFalse);
    expect(isBinaryViewerPath('/tmp/logo.svg'), isFalse);
    expect(isBinaryViewerPath('/tmp/main.dart'), isFalse);
  });

  test('batas ukuran mengikuti jenis gambar', () {
    expect(maxImageViewerBytesForPath('/tmp/a.svg'), kSvgImageViewerMaxBytes);
    expect(
      maxImageViewerBytesForPath('/tmp/a.png'),
      kRasterImageViewerMaxBytes,
    );
  });

  test('label format gambar', () {
    expect(imageFormatLabelForPath('/tmp/foto.JPG'), 'JPEG');
    expect(imageFormatLabelForPath('/tmp/foto.jfif'), 'JPEG');
    expect(imageFormatLabelForPath('/tmp/ikon.webp'), 'WebP');
    expect(imageFormatLabelForPath('/tmp/ikon.svg'), 'SVG');
    expect(imageFormatLabelForPath('/tmp/aneh.xyz'), 'XYZ');
    expect(imageFormatLabelForPath('/tmp/tanpa-ekstensi'), '');
  });

  test('lebar baris hex menyesuaikan layar', () {
    expect(binaryBytesPerRowForWidth(360), kBinarySmallBytesPerRow);
    expect(binaryBytesPerRowForWidth(619), kBinarySmallBytesPerRow);
    expect(binaryBytesPerRowForWidth(620), kBinaryBytesPerRow);
    expect(binaryBytesPerRowForWidth(1200), kBinaryBytesPerRow);
  });

  test('mendeteksi byte biner dari NUL', () {
    expect(looksBinaryBytes(_ascii('halo dunia')), isFalse);
    expect(looksBinaryBytes(_bytes([0x41, 0x00, 0x42])), isTrue);
    expect(looksBinaryBytes(_bytes([0x41, 0x42, 0x00]), limit: 2), isFalse);
    expect(looksBinaryBytes(Uint8List(0)), isFalse);
  });

  test('label offset hex 8 digit', () {
    expect(hexOffset(0), '00000000');
    expect(hexOffset(0x1A), '0000001A');
    expect(hexOffset(0xABCDEF), '00ABCDEF');
    expect(hexOffset(-5), '00000000');
  });

  test('buildBinaryRows menyusun hex dan ASCII', () {
    final rows = buildBinaryRows(
      _bytes([0x41, 0x42, 0x00, 0x7F, 0xFF]),
      baseOffset: 0x10,
      bytesPerRow: 4,
    );
    expect(rows.length, 2);
    expect(rows[0].offset, 0x10);
    expect(rows[0].offsetLabel, '00000010');
    expect(rows[0].hex, '41 42 00 7F');
    expect(rows[0].ascii, 'AB..');
    expect(rows[0].byteCount, 4);

    expect(rows[1].offset, 0x14);
    expect(rows[1].hex, 'FF         ');
    expect(rows[1].ascii, '.');
    expect(rows[1].byteCount, 1);
    expect(rows[1].hex.length, rows[0].hex.length);
  });

  test('buildBinaryRows menolak bytesPerRow tidak valid', () {
    expect(
      () => buildBinaryRows(Uint8List(0), baseOffset: 0, bytesPerRow: 0),
      throwsArgumentError,
    );
  });

  test('binaryDumpText siap tempel', () {
    final text = binaryDumpText(
      _bytes([0x41, 0x42, 0x00]),
      baseOffset: 0,
      bytesPerRow: 4,
    );
    expect(text, '00000000  41 42 00  AB.\n');
    expect(binaryDumpText(Uint8List(0), baseOffset: 0), '');
  });

  test('binaryPageAt menghitung halaman dan batasnya', () {
    const empty = BinaryPage(start: 0, end: 0, totalBytes: 0);
    final emptyPage = binaryPageAt(100, 0);
    expect(emptyPage.start, empty.start);
    expect(emptyPage.end, empty.end);
    expect(emptyPage.isEmpty, isTrue);
    expect(emptyPage.hasPrevious, isFalse);
    expect(emptyPage.hasNext, isFalse);

    final first = binaryPageAt(0, 10000);
    expect(first.start, 0);
    expect(first.end, 4096);
    expect(first.length, 4096);
    expect(first.hasPrevious, isFalse);
    expect(first.hasNext, isTrue);
    expect(first.lastByteOffset, 4095);

    final middle = binaryPageAt(5000, 10000);
    expect(middle.start, 4096);
    expect(middle.end, 8192);
    expect(middle.hasPrevious, isTrue);
    expect(middle.hasNext, isTrue);
    expect(middle.lastByteOffset, 8191);

    final last = binaryPageAt(9999, 10000);
    expect(last.start, 8192);
    expect(last.end, 10000);
    expect(last.length, 1808);
    expect(last.hasPrevious, isTrue);
    expect(last.hasNext, isFalse);
    expect(last.lastByteOffset, 9999);

    expect(binaryPageAt(-10, 10000).start, 0);
    expect(binaryPageAt(100000, 10000).start, 8192);

    final custom = binaryPageAt(150, 250, pageBytes: 100);
    expect(custom.start, 100);
    expect(custom.end, 200);
    expect(binaryPageAt(300, 250, pageBytes: 100).start, 200);

    expect(
      () => binaryPageAt(0, 10, pageBytes: 0),
      throwsArgumentError,
    );
  });

  test('parseByteOffset menerima desimal dan heksadesimal', () {
    expect(parseByteOffset('4096'), 4096);
    expect(parseByteOffset('0x1000'), 4096);
    expect(parseByteOffset('0X1_0 00'), 4096);
    expect(parseByteOffset(' 1_024 '), 1024);
    expect(parseByteOffset('0'), 0);
    expect(parseByteOffset(''), isNull);
    expect(parseByteOffset('0x'), isNull);
    expect(parseByteOffset('-1'), isNull);
    expect(parseByteOffset('+1'), isNull);
    expect(parseByteOffset('-0x10'), isNull);
    expect(parseByteOffset('abc'), isNull);
    expect(parseByteOffset('0xZZ'), isNull);
  });

  test('detectBinaryFormat mengenali gambar populer', () {
    final png = detectBinaryFormat(
      _bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
    );
    expect(png?.label, 'PNG');
    expect(png?.isImage, isTrue);

    final jpeg = detectBinaryFormat(_bytes([0xFF, 0xD8, 0xFF, 0xE0]));
    expect(jpeg?.label, 'JPEG');
    expect(jpeg?.isImage, isTrue);

    final gif = detectBinaryFormat(_ascii('GIF89a'));
    expect(gif?.label, 'GIF');
    expect(gif?.isImage, isTrue);

    final webp = detectBinaryFormat(
      _join([
        _ascii('RIFF'),
        _bytes([0, 0, 0, 0]),
        _ascii('WEBP')
      ]),
    );
    expect(webp?.label, 'WebP');
    expect(webp?.isImage, isTrue);

    final wav = detectBinaryFormat(
      _join([
        _ascii('RIFF'),
        _bytes([0, 0, 0, 0]),
        _ascii('WAVE')
      ]),
    );
    expect(wav?.label, 'WAV');
    expect(wav?.isImage, isFalse);

    final ico = detectBinaryFormat(_bytes([0, 0, 1, 0, 1, 0]));
    expect(ico?.label, 'ICO');
    expect(ico?.isImage, isTrue);

    final bmp = detectBinaryFormat(_bytes([0x42, 0x4D, ...List.filled(12, 0)]));
    expect(bmp?.label, 'BMP');
    expect(bmp?.isImage, isTrue);

    final avif = detectBinaryFormat(
      _join([
        _bytes([0, 0, 0, 0x1C]),
        _ascii('ftypavif')
      ]),
    );
    expect(avif?.label, 'AVIF');
    expect(avif?.isImage, isTrue);

    final heic = detectBinaryFormat(
      _join([
        _bytes([0, 0, 0, 0x1C]),
        _ascii('ftypheic')
      ]),
    );
    expect(heic?.label, 'HEIC');
    expect(heic?.isImage, isFalse);
  });

  test('detectBinaryFormat mengenali video, audio, arsip, dan dokumen', () {
    final mp4Bytes = _join([
      _bytes([0, 0, 0, 0x18]),
      _ascii('ftypisom')
    ]);
    expect(detectBinaryFormat(mp4Bytes)?.label, 'MP4');
    expect(detectBinaryFormat(mp4Bytes, path: 'klip.mov')?.label, 'MOV');
    expect(detectBinaryFormat(mp4Bytes, path: 'lagu.m4a')?.label, 'M4A');

    expect(detectBinaryFormat(_ascii('%PDF-1.7'))?.label, 'PDF');
    final zipBytes = _bytes([0x50, 0x4B, 0x03, 0x04]);
    expect(detectBinaryFormat(zipBytes)?.label, 'ZIP');
    expect(detectBinaryFormat(zipBytes, path: 'app.apk')?.label, 'APK');
    expect(detectBinaryFormat(zipBytes, path: 'surat.docx')?.label, 'DOCX');

    expect(detectBinaryFormat(_bytes([0x1F, 0x8B, 0x08]))?.label, 'GZIP');
    expect(detectBinaryFormat(_ascii('BZh9'))?.label, 'BZIP2');
    expect(
      detectBinaryFormat(_bytes([0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C]))?.label,
      '7Z',
    );
    expect(
      detectBinaryFormat(_bytes([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07]))?.label,
      'RAR',
    );
    expect(
      detectBinaryFormat(_ascii('SQLite format 3\u0000'))?.label,
      'SQLite',
    );
    expect(
      detectBinaryFormat(
        _bytes([0x49, 0x44, 0x33, 0x04, 0, 0, 0, 0, 0, 0]),
      )?.label,
      'MP3',
    );
    expect(detectBinaryFormat(_bytes([0xFF, 0xFB, 0x90]))?.label, 'MP3');
    expect(
      detectBinaryFormat(_bytes([0x4F, 0x67, 0x67, 0x53, 0, 2]))?.label,
      'OGG',
    );
    expect(detectBinaryFormat(_ascii('fLaC'))?.label, 'FLAC');

    final mkv = _bytes([0x1A, 0x45, 0xDF, 0xA3]);
    expect(detectBinaryFormat(mkv)?.label, 'MKV');
    expect(detectBinaryFormat(mkv, path: 'video.webm')?.label, 'WebM');
  });

  test('detectBinaryFormat mengenali executable, font, dan tipe biner lain',
      () {
    expect(detectBinaryFormat(_bytes([0x7F, 0x45, 0x4C, 0x46]))?.label, 'ELF');
    expect(detectBinaryFormat(_ascii('dex\n035\u0000'))?.label, 'DEX');
    expect(
      detectBinaryFormat(_bytes([0xCA, 0xFE, 0xBA, 0xBE]))?.label,
      'Class Java',
    );
    expect(
      detectBinaryFormat(_bytes([0xFE, 0xED, 0xFA, 0xCE]))?.label,
      'Mach-O',
    );
    expect(
      detectBinaryFormat(_bytes([0x4D, 0x5A, ...List.filled(64, 0)]))?.label,
      'PE/EXE',
    );
    expect(detectBinaryFormat(_ascii('wOFF'))?.label, 'WOFF');
    expect(detectBinaryFormat(_ascii('wOF2'))?.label, 'WOFF2');
    expect(
      detectBinaryFormat(_bytes([0, 1, 0, 0, ...List.filled(8, 0)]))?.label,
      'TTF/OTF',
    );
    expect(
      detectBinaryFormat(
        _join([_ascii('OTTO'), _bytes(List.filled(8, 0))]),
        path: 'font.otf',
      )?.label,
      'TTF/OTF',
    );
    expect(
      detectBinaryFormat(
        _join([_ascii('true'), _bytes(List.filled(8, 0))]),
        path: 'font.ttf',
      )?.label,
      'TTF/OTF',
    );
    expect(detectBinaryFormat(_ascii('halo dunia')), isNull);
    expect(detectBinaryFormat(_ascii('true story, bukan font')), isNull);
    expect(detectBinaryFormat(_ascii('BMW adalah mobil panjang')), isNull);
  });

  test('binaryFormatLabelForPath memakai header lalu ekstensi', () {
    final png = _bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    expect(binaryFormatLabelForPath('data.bin', png), 'PNG');
    expect(
      binaryFormatLabelForPath(
          '/tmp/app.apk', _bytes([0x50, 0x4B, 0x03, 0x04])),
      'APK',
    );
    expect(binaryFormatLabelForPath('/tmp/data.bin', _ascii('acak')), 'BIN');
    expect(binaryFormatLabelForPath('/tmp/data', _ascii('acak')), '');
  });
}
