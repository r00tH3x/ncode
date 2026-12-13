import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/file_icons.dart';
import '../core/file_utils.dart';
import '../services/preview_server.dart';
import '../services/workspace_service.dart';

class PreviewScreen extends StatefulWidget {
  const PreviewScreen({super.key, required this.filePath});

  final String filePath;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  final GlobalKey<PreviewPaneState> _previewKey = GlobalKey<PreviewPaneState>();

  @override
  Widget build(BuildContext context) {
    final icon = fileTypeIconForPath(
      widget.filePath,
      fallbackColor: Theme.of(context).colorScheme.primary,
    );
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(icon.icon, size: 17, color: icon.color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                baseNameOf(widget.filePath),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: () => _previewKey.currentState?.reload(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: PreviewPane(key: _previewKey, filePath: widget.filePath),
    );
  }
}

/// WebView preview yang bisa dipakai penuh layar atau sebagai panel split.
class PreviewPane extends StatefulWidget {
  const PreviewPane({
    super.key,
    required this.filePath,
    this.showToolbar = false,
  });

  final String filePath;

  /// Menampilkan bar tipis berisi nama file dan tombol muat ulang.
  final bool showToolbar;

  @override
  State<PreviewPane> createState() => PreviewPaneState();
}

class PreviewPaneState extends State<PreviewPane> {
  WebViewController? _web;
  bool _loading = true;
  String? _error;
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _start();
    });
  }

  @override
  void didUpdateWidget(covariant PreviewPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filePath != widget.filePath) {
      _start();
    }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    if (!mounted) {
      return;
    }
    _timeout?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final workspace = context.read<WorkspaceService>();
      final server = PreviewServer.instance;
      await server.ensureStarted(workspace.rootPath);
      final url = server.previewUrl(widget.filePath);

      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF0F1117))
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (String _) {
              _timeout?.cancel();
              if (mounted) {
                setState(() => _loading = false);
              }
            },
          ),
        )
        ..loadRequest(Uri.parse(url));

      _timeout = Timer(const Duration(seconds: 8), () {
        if (!mounted || !_loading) {
          return;
        }
        setState(() {
          _loading = false;
          _error ??= 'Halaman terlalu lama dimuat. Coba muat ulang.';
        });
      });

      if (!mounted) {
        return;
      }
      setState(() {
        _web = controller;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void reload() {
    PreviewServer.instance.notifyFileChanged();
    _web?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final content = Stack(
      children: [
        if (_web != null) WebViewWidget(controller: _web!),
        if (_loading) const Center(child: CircularProgressIndicator()),
        if (_error != null) _ErrorView(message: _error!, onRetry: _start),
      ],
    );

    if (!widget.showToolbar) {
      return content;
    }

    final scheme = Theme.of(context).colorScheme;
    final icon = fileTypeIconForPath(
      widget.filePath,
      fallbackColor: scheme.primary,
    );
    return Column(
      children: [
        Container(
          height: 36,
          color: scheme.surfaceContainerHighest,
          padding: const EdgeInsets.only(left: 10, right: 2),
          child: Row(
            children: [
              Icon(icon.icon, size: 15, color: icon.color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  baseNameOf(widget.filePath),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang preview',
                visualDensity: VisualDensity.compact,
                iconSize: 17,
                onPressed: reload,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: content),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surface,
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 44, color: scheme.error),
            const SizedBox(height: 12),
            const Text(
              'Preview gagal dimuat',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Text(
              'Pastikan izin INTERNET ada di AndroidManifest.xml '
              '(jalankan tool/bootstrap.sh sekali).',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }
}
