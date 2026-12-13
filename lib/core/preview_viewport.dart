/// Pilihan lebar viewport untuk preview web.
///
/// Preview tetap memakai satu WebView; mengubah lebar hanya mengubah ukuran
/// kotaknya, jadi halaman ikut menyesuaikan seperti di browser desktop.
enum PreviewViewport { full, phone, tablet }

extension PreviewViewportInfo on PreviewViewport {
  String get label => switch (this) {
        PreviewViewport.full => 'Penuh (100%)',
        PreviewViewport.phone => 'Ponsel · 360 px',
        PreviewViewport.tablet => 'Tablet · 768 px',
      };

  /// Lebar tetap untuk preview, atau `null` kalau mengikuti lebar layar.
  double? get fixedWidth => switch (this) {
        PreviewViewport.full => null,
        PreviewViewport.phone => 360,
        PreviewViewport.tablet => 768,
      };
}

/// Lebar yang benar-benar dipakai preview.
///
/// Kalau layar lebih sempit dari preset, preview memakai lebar layar supaya
/// tidak ada bagian yang terpotong.
double? effectivePreviewWidth(PreviewViewport viewport, double available) {
  final width = viewport.fixedWidth;
  if (width == null) {
    return null;
  }
  if (available <= 0) {
    return width;
  }
  return width > available ? available : width;
}
