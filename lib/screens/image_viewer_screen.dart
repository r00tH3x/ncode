import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/binary_inspect.dart';
import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/large_file.dart';
import '../services/file_open_service.dart';

/// Penampil gambar lokal: gambar raster (PNG/JPEG/GIF/WebP/BMP/ICO/AVIF)
/// lewat [Image] yang bisa di-zoom, dan SVG lewat WebView tanpa JavaScript.
class ImageViewerScreen extends StatefulWidget {
  const ImageViewerScreen({
    super.key,
    required this.path,
    this.remotePreview = false,
    this.sourceLabel,
  });

  final String path;

  /// True kalau [path] hanya salinan sementara file remote.
  final bool remotePreview;

  /// Path asli yang ditampilkan di dialog info (mis. path remote).
  final String? sourceLabel;

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  static const Color _canvasColor = Color(0xFF101218);

  Uint8List? _bytes;
  WebViewController? _svgController;
  bool _loading = true;
  String? _error;
  String _formatLabel = '';
  int _byteLength = 0;
  int? _imageWidth;
  int? _imageHeight;
  DateTime? _modified;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    setState(() {
      _loading = true;
      _error = null;
      _bytes = null;
      _svgController = null;
      _imageWidth = null;
      _imageHeight = null;
    });
    try {
      final file = File(widget.path);
      final stat = await file.stat();
      final length = await file.length();
      if (!mounted || token != _loadToken) {
        return;
      }
      _byteLength = length;
      _modified = stat.modified;
      _formatLabel = imageFormatLabelForPath(widget.path);

      final maxBytes = maxImageViewerBytesForPath(widget.path);
      if (length > maxBytes) {
        final limitLabel = '${maxBytes ~/ (1024 * 1024)} MB';
        setState(() {
          _loading = false;
          _error = context.tr(
            'Gambar terlalu besar untuk ditampilkan (maksimal {size}).',
            {'size': limitLabel},
          );
        });
        return;
      }

      final bytes = await file.readAsBytes();
      if (!mounted || token != _loadToken) {
        return;
      }
      final header = bytes.length > kBinaryHeaderBytes
          ? Uint8List.sublistView(bytes, 0, kBinaryHeaderBytes)
          : Uint8List.fromList(bytes);
      final detected = binaryFormatLabelForPath(widget.path, header);
      _formatLabel =
          detected.isEmpty ? imageFormatLabelForPath(widget.path) : detected;

      if (isSvgPath(widget.path)) {
        final controller = WebViewController()
          ..setJavaScriptMode(JavaScriptMode.disabled)
          ..setBackgroundColor(_canvasColor)
          ..enableZoom(true)
          ..setNavigationDelegate(
            NavigationDelegate(
              onNavigationRequest: (request) {
                final url = request.url;
                if (url == 'about:blank' || url.startsWith('data:')) {
                  return NavigationDecision.navigate;
                }
                return NavigationDecision.prevent;
              },
              onWebResourceError: (error) {
                if (!mounted || token != _loadToken) {
                  return;
                }
                if (error.isForMainFrame == false) {
                  return;
                }
                setState(() {
                  _loading = false;
                  _error = context.tr('Gambar SVG tidak bisa ditampilkan');
                });
              },
            ),
          );
        final html = _svgHtml(bytes);
        await controller.loadHtmlString(html);
        if (!mounted || token != _loadToken) {
          return;
        }
        setState(() {
          _formatLabel = 'SVG';
          _svgController = controller;
          _loading = false;
        });
        return;
      }

      setState(() {
        _bytes = bytes;
        _loading = false;
      });
      _resolveDimensions(bytes, token);
    } catch (error) {
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _loading = false;
        _error = context.tr('Gagal membaca file: {error}', {'error': error});
      });
    }
  }

  void _resolveDimensions(Uint8List bytes, int token) {
    final stream = MemoryImage(bytes).resolve(ImageConfiguration.empty);
    late ImageStreamListener listener;
    var finished = false;
    void finish() {
      if (finished) {
        return;
      }
      finished = true;
      stream.removeListener(listener);
    }

    listener = ImageStreamListener(
      (info, _) {
        finish();
        final width = info.image.width;
        final height = info.image.height;
        info.dispose();
        if (!mounted || token != _loadToken) {
          return;
        }
        setState(() {
          _imageWidth = width;
          _imageHeight = height;
        });
      },
      onError: (Object _, StackTrace? __) => finish(),
    );
    stream.addListener(listener);
  }

  String _svgHtml(Uint8List bytes) {
    final data = base64Encode(bytes);
    return '''<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=8.0, user-scalable=yes">
<style>
  html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #101218; overflow: hidden; }
  body { display: flex; align-items: center; justify-content: center; }
  img { display: block; max-width: 100%; max-height: 100%; object-fit: contain; }
</style>
</head>
<body><img alt="" src="data:image/svg+xml;base64,$data"></body>
</html>''';
  }

  Future<void> _share() async {
    try {
      await Share.shareXFiles(
        <XFile>[XFile(widget.path)],
        text: context.tr('File dari Ncode'),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal membagikan file: {error}', {'error': error}),
          ),
        ),
      );
    }
  }

  Future<void> _showInfo() async {
    final rows = <String>[
      context.tr('Path: {path}', {'path': widget.sourceLabel ?? widget.path}),
      if (_formatLabel.isNotEmpty)
        context.tr('Format: {format}', {'format': _formatLabel}),
      context.tr('Ukuran: {size}', {'size': formatByteSize(_byteLength)}),
      if (_imageWidth != null && _imageHeight != null)
        context.tr('Dimensi: {width} × {height}', {
          'width': _imageWidth,
          'height': _imageHeight,
        }),
      if (_modified != null)
        context.tr('Diubah: {time}', {'time': _formatTime(_modified!)}),
    ];
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(baseNameOf(widget.path)),
        content: SelectableText(rows.join('\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(dialogContext.tr('Tutup')),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _openAsText() async {
    await FileOpenService.openEditor(
      context,
      widget.path,
      pushEditor: true,
      forceText: true,
      replaceRoute: true,
    );
  }

  Widget _errorView(BuildContext context, String message) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_outlined, size: 44, color: scheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton(
                  onPressed: _load,
                  child: Text(context.tr('Coba lagi')),
                ),
                if (!widget.remotePreview)
                  OutlinedButton(
                    onPressed: _openAsText,
                    child: Text(context.tr('Buka sebagai teks')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCanvas(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null) {
      return _errorView(context, error);
    }
    final svg = _svgController;
    if (svg != null) {
      return ColoredBox(
        color: _canvasColor,
        child: WebViewWidget(controller: svg),
      );
    }
    final bytes = _bytes;
    if (bytes == null) {
      return _errorView(context, context.tr('Gambar tidak bisa ditampilkan'));
    }
    return ColoredBox(
      color: _canvasColor,
      child: LayoutBuilder(
        builder: (context, constraints) => InteractiveViewer(
          minScale: 0.5,
          maxScale: 8,
          boundaryMargin: const EdgeInsets.all(48),
          child: SizedBox(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) => _errorView(
                  context, context.tr('Gambar tidak bisa ditampilkan')),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = _loading
        ? context.tr('Memuat…')
        : <String>[
            if (_formatLabel.isNotEmpty) _formatLabel,
            if (_byteLength > 0) formatByteSize(_byteLength),
            if (_imageWidth != null && _imageHeight != null)
              '$_imageWidth × $_imageHeight',
          ].join(' · ');
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(baseNameOf(widget.path), overflow: TextOverflow.ellipsis),
            if (subtitle.isNotEmpty)
              Text(
                subtitle,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Muat ulang'),
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: context.tr('Bagikan file'),
            onPressed: _share,
            icon: const Icon(Icons.ios_share),
          ),
          PopupMenuButton<String>(
            tooltip: context.tr('Aksi file'),
            onSelected: (value) {
              if (value == 'info') {
                _showInfo();
              } else if (value == 'edit_text' && !widget.remotePreview) {
                _openAsText();
              }
            },
            itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'info',
                child: Text(menuContext.tr('Info')),
              ),
              if (!widget.remotePreview && isSvgPath(widget.path))
                PopupMenuItem<String>(
                  value: 'edit_text',
                  child: Text(menuContext.tr('Edit sebagai teks')),
                ),
            ],
          ),
        ],
      ),
      body: _buildCanvas(context),
    );
  }
}
