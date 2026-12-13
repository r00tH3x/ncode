import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/preview_viewport.dart';

void main() {
  group('PreviewViewport', () {
    test('label dan lebar setiap preset', () {
      expect(PreviewViewport.full.label, contains('100%'));
      expect(PreviewViewport.full.fixedWidth, isNull);
      expect(PreviewViewport.phone.fixedWidth, 360);
      expect(PreviewViewport.tablet.fixedWidth, 768);
      expect(PreviewViewport.phone.label, contains('360'));
      expect(PreviewViewport.tablet.label, contains('768'));
    });

    test('preset penuh mengikuti lebar layar', () {
      expect(effectivePreviewWidth(PreviewViewport.full, 1080), isNull);
    });

    test('preset tetap dipakai kalau layar cukup lebar', () {
      expect(effectivePreviewWidth(PreviewViewport.phone, 1000), 360);
      expect(effectivePreviewWidth(PreviewViewport.tablet, 1000), 768);
    });

    test('preset dipangkas ke lebar layar yang lebih sempit', () {
      expect(effectivePreviewWidth(PreviewViewport.tablet, 500), 500);
      expect(effectivePreviewWidth(PreviewViewport.phone, 320), 320);
    });

    test('lebar tidak diketahui memakai preset asli', () {
      expect(effectivePreviewWidth(PreviewViewport.tablet, 0), 768);
      expect(effectivePreviewWidth(PreviewViewport.phone, -10), 360);
    });
  });
}
