import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/console_log.dart';
import '../core/file_icons.dart';
import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/preview_viewport.dart';
import '../services/preview_server.dart';
import '../services/workspace_service.dart';
import 'local_terminal_screen.dart';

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
            tooltip: context.tr('Muat ulang'),
            onPressed: () => _previewKey.currentState?.reload(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: context.tr('Console'),
            onPressed: () => _previewKey.currentState?.toggleConsole(),
            icon: const Icon(Icons.list_alt),
          ),
          IconButton(
            tooltip: context.tr('Terminal lokal'),
            onPressed: () {
              final workspace = context.read<WorkspaceService>();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LocalTerminalScreen(
                    projectRoot: workspace.rootPath,
                    projectName: workspace.activeWorkspaceName,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.terminal),
          ),
          _ViewportMenu(
            onSelected: (viewport) =>
                _previewKey.currentState?.setViewport(viewport),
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
    this.onOpenTerminal,
  });

  final String filePath;

  /// Menampilkan bar tipis berisi nama file dan tombol muat ulang.
  final bool showToolbar;

  /// Kalau diisi, toolbar menampilkan tombol untuk membuka panel terminal.
  final VoidCallback? onOpenTerminal;

  @override
  State<PreviewPane> createState() => PreviewPaneState();
}

class PreviewPaneState extends State<PreviewPane> {
  WebViewController? _web;
  bool _loading = true;
  String? _error;
  Timer? _timeout;
  PreviewViewport _viewport = PreviewViewport.full;
  final List<ConsoleEntry> _console = <ConsoleEntry>[];
  bool _consoleOpen = false;
  ConsoleFilter _consoleFilter = ConsoleFilter.all;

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
      _console.clear();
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
        ..setOnConsoleMessage((message) {
          if (!mounted) {
            return;
          }
          final severity = switch (message.level) {
            JavaScriptLogLevel.error => ConsoleSeverity.error,
            JavaScriptLogLevel.warning => ConsoleSeverity.warning,
            _ => ConsoleSeverity.log,
          };
          setState(() {
            appendConsoleEntry(
              _console,
              ConsoleEntry(
                severity: severity,
                message: message.message,
                time: DateTime.now(),
              ),
            );
          });
        })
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
          _error ??= context.tr(
            'Halaman terlalu lama dimuat. Coba muat ulang.',
          );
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

  /// Membuka atau menutup panel console.
  void toggleConsole() {
    setState(() {
      _consoleOpen = !_consoleOpen;
    });
  }

  /// Mengubah lebar viewport tanpa memuat ulang halaman.
  void setViewport(PreviewViewport viewport) {
    if (_viewport == viewport) {
      return;
    }
    setState(() {
      _viewport = viewport;
    });
  }

  /// Membingkai WebView selebar preset kalau layar lebih lebar.
  Widget _applyViewport(Widget child, ColorScheme scheme) {
    if (_viewport == PreviewViewport.full) {
      return child;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = effectivePreviewWidth(_viewport, constraints.maxWidth) ??
            constraints.maxWidth;
        final framed = width < constraints.maxWidth - 2;
        return ColoredBox(
          color: framed ? scheme.surfaceContainerHighest : scheme.surface,
          child: Center(
            child: Container(
              width: width,
              height: constraints.maxHeight,
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(
                border: framed
                    ? Border.symmetric(
                        vertical: BorderSide(color: scheme.outlineVariant),
                      )
                    : null,
                boxShadow: framed
                    ? const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 12,
                          offset: Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rawContent = Stack(
      children: [
        if (_web != null) WebViewWidget(controller: _web!),
        if (_loading) const Center(child: CircularProgressIndicator()),
        if (_error != null) _ErrorView(message: _error!, onRetry: _start),
      ],
    );
    final content = _applyViewport(rawContent, scheme);

    if (!widget.showToolbar) {
      return _withConsole(content);
    }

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
                tooltip: context.tr('Console'),
                visualDensity: VisualDensity.compact,
                iconSize: 17,
                onPressed: toggleConsole,
                icon: const Icon(Icons.list_alt),
              ),
              if (widget.onOpenTerminal != null)
                IconButton(
                  tooltip: context.tr('Terminal lokal'),
                  visualDensity: VisualDensity.compact,
                  iconSize: 17,
                  onPressed: widget.onOpenTerminal,
                  icon: const Icon(Icons.terminal),
                ),
              _ViewportMenu(
                compact: true,
                onSelected: setViewport,
              ),
              IconButton(
                tooltip: context.tr('Muat ulang preview'),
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

  /// Menambahkan panel console di bawah preview kalau sedang dibuka.
  Widget _withConsole(Widget base) {
    if (!_consoleOpen) {
      return base;
    }
    return Column(
      children: [
        Expanded(child: base),
        const Divider(height: 1),
        SizedBox(
          height: 168,
          child: _ConsolePanel(
            entries: _console,
            filter: _consoleFilter,
            onFilterChanged: (filter) {
              setState(() {
                _consoleFilter = filter;
              });
            },
            onClear: () {
              setState(_console.clear);
            },
            onClose: toggleConsole,
          ),
        ),
      ],
    );
  }
}

/// Panel console ringkas untuk menampilkan log JavaScript halaman preview.
class _ConsolePanel extends StatelessWidget {
  const _ConsolePanel({
    required this.entries,
    required this.filter,
    required this.onFilterChanged,
    required this.onClear,
    required this.onClose,
  });

  final List<ConsoleEntry> entries;
  final ConsoleFilter filter;
  final ValueChanged<ConsoleFilter> onFilterChanged;
  final VoidCallback onClear;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = filterConsoleEntries(entries, filter);
    final errors = countConsoleSeverity(entries, ConsoleSeverity.error);

    return Column(
      children: [
        Container(
          height: 36,
          color: scheme.surfaceContainerHighest,
          padding: const EdgeInsets.only(left: 10, right: 2),
          child: Row(
            children: [
              Icon(Icons.list_alt, size: 15, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                context.tr('Console'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                entries.isEmpty
                    ? context.tr('kosong')
                    : context.tr('{count} pesan', {'count': entries.length}),
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (errors > 0) ...[
                const SizedBox(width: 6),
                Text(
                  context.tr('{count} error', {'count': errors}),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: scheme.error,
                  ),
                ),
              ],
              const Spacer(),
              PopupMenuButton<ConsoleFilter>(
                tooltip: context.tr('Filter console'),
                padding: EdgeInsets.zero,
                onSelected: onFilterChanged,
                itemBuilder: (context) => [
                  for (final option in ConsoleFilter.values)
                    PopupMenuItem<ConsoleFilter>(
                      value: option,
                      child: Text(context.tr(option.label)),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      Text(
                        context.tr(filter.label),
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Icon(
                        Icons.arrow_drop_down,
                        size: 16,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: 32,
                height: 34,
                child: IconButton(
                  tooltip: context.tr('Bersihkan console'),
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  onPressed: entries.isEmpty ? null : onClear,
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
              ),
              SizedBox(
                width: 32,
                height: 34,
                child: IconButton(
                  tooltip: context.tr('Tutup console'),
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  onPressed: onClose,
                  icon: const Icon(Icons.close),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      entries.isEmpty
                          ? context.tr(
                              'Belum ada pesan. Panggil console.log() dari '
                              'halaman untuk melihat hasilnya di sini.',
                            )
                          : context.tr(
                              'Tidak ada pesan untuk filter ini.',
                            ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  reverse: true,
                  padding: EdgeInsets.zero,
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final entry = filtered[filtered.length - 1 - index];
                    return _ConsoleRow(entry: entry);
                  },
                ),
        ),
      ],
    );
  }
}

class _ConsoleRow extends StatelessWidget {
  const _ConsoleRow({required this.entry});

  final ConsoleEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (entry.severity) {
      ConsoleSeverity.error => scheme.error,
      ConsoleSeverity.warning => const Color(0xFFF9A825),
      ConsoleSeverity.log => scheme.onSurfaceVariant,
    };
    final icon = switch (entry.severity) {
      ConsoleSeverity.error => Icons.error_outline,
      ConsoleSeverity.warning => Icons.warning_amber_rounded,
      ConsoleSeverity.log => Icons.chevron_right,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: SelectableText(
              entry.message,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                height: 1.4,
                color: entry.severity == ConsoleSeverity.log
                    ? scheme.onSurface
                    : color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Menu pilihan lebar viewport; dipakai app bar penuh dan toolbar split.
class _ViewportMenu extends StatelessWidget {
  const _ViewportMenu({
    required this.onSelected,
    this.compact = false,
  });

  final ValueChanged<PreviewViewport> onSelected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final menu = PopupMenuButton<PreviewViewport>(
      tooltip: context.tr('Ukuran viewport'),
      icon: Icon(compact ? Icons.aspect_ratio : Icons.devices),
      iconSize: compact ? 17 : 24,
      padding: compact ? EdgeInsets.zero : const EdgeInsets.all(8),
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final viewport in PreviewViewport.values)
          PopupMenuItem<PreviewViewport>(
            value: viewport,
            child: Row(
              children: [
                Icon(_iconFor(viewport), size: 18),
                const SizedBox(width: 10),
                Text(context.tr(viewport.label)),
              ],
            ),
          ),
      ],
    );
    if (!compact) {
      return menu;
    }
    return SizedBox(width: 32, height: 34, child: menu);
  }

  IconData _iconFor(PreviewViewport viewport) {
    return switch (viewport) {
      PreviewViewport.full => Icons.fullscreen,
      PreviewViewport.phone => Icons.smartphone,
      PreviewViewport.tablet => Icons.tablet_android,
    };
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
            Text(
              context.tr('Preview gagal dimuat'),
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
              context.tr(
                'Pastikan izin INTERNET ada di AndroidManifest.xml '
                '(jalankan tool/bootstrap.sh sekali).',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(context.tr('Coba lagi')),
            ),
          ],
        ),
      ),
    );
  }
}
