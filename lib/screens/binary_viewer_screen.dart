import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/binary_inspect.dart';
import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/large_file.dart';
import '../services/file_open_service.dart';

/// Penampil file biner heksadesimal: hanya baca, dimuat per halaman 4 KB
/// supaya file besar tidak perlu masuk memori sekaligus.
class BinaryViewerScreen extends StatefulWidget {
  const BinaryViewerScreen({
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
  State<BinaryViewerScreen> createState() => _BinaryViewerScreenState();
}

class _BinaryViewerScreenState extends State<BinaryViewerScreen> {
  static const double _rowHeight = 20;

  final ScrollController _scroll = ScrollController();

  bool _loading = true;
  String? _error;
  int _totalBytes = 0;
  BinaryPage? _page;
  Uint8List _bytes = Uint8List(0);
  String _formatLabel = '';
  DateTime? _modified;
  int _focusOffset = -1;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load(0));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load(int offset, {int? focusOffset}) async {
    final token = ++_loadToken;
    setState(() {
      _loading = true;
      _error = null;
    });
    RandomAccessFile? raf;
    try {
      final file = File(widget.path);
      final stat = await file.stat();
      raf = await file.open();
      final length = await raf.length();
      final headerLength =
          length < kBinaryHeaderBytes ? length : kBinaryHeaderBytes;
      var header = Uint8List(0);
      if (headerLength > 0) {
        await raf.setPosition(0);
        header = await raf.read(headerLength);
      }
      final page = binaryPageAt(offset, length);
      var pageBytes = Uint8List(0);
      if (page.length > 0) {
        await raf.setPosition(page.start);
        pageBytes = await raf.read(page.length);
      }
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _totalBytes = length;
        _page = page;
        _bytes = pageBytes;
        _formatLabel = binaryFormatLabelForPath(widget.path, header);
        _modified = stat.modified;
        _focusOffset = focusOffset ?? -1;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        if (!_scroll.hasClients) {
          return;
        }
        if (_focusOffset >= 0) {
          _scrollToFocus();
        } else {
          _scroll.jumpTo(0);
        }
      });
    } catch (error) {
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _loading = false;
        _error = context.tr('Gagal membaca file: {error}', {'error': error});
      });
    } finally {
      await raf?.close();
    }
  }

  void _scrollToFocus() {
    final page = _page;
    if (page == null || _focusOffset < 0 || !_scroll.hasClients) {
      return;
    }
    final bytesPerRow = binaryBytesPerRowForWidth(
      MediaQuery.sizeOf(context).width,
    );
    final rowIndex = (_focusOffset - page.start) ~/ bytesPerRow;
    if (rowIndex < 0) {
      return;
    }
    final target = (rowIndex * _rowHeight).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    _scroll.jumpTo(target);
  }

  Future<void> _jumpDialog() async {
    if (_totalBytes <= 0) {
      return;
    }
    final controller = TextEditingController();
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        String? errorText;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void submit() {
              final parsed = parseByteOffset(controller.text);
              if (parsed == null) {
                setDialogState(() {
                  errorText = dialogContext.tr('Offset tidak valid');
                });
                return;
              }
              if (parsed < 0 || parsed >= _totalBytes) {
                setDialogState(() {
                  errorText = dialogContext.tr(
                    'Offset harus antara 0 dan {max}',
                    {'max': _totalBytes - 1},
                  );
                });
                return;
              }
              Navigator.of(dialogContext).pop(parsed);
            }

            return AlertDialog(
              title: Text(dialogContext.tr('Lompat ke offset')),
              content: TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.text,
                decoration: InputDecoration(
                  labelText: dialogContext.tr('Offset byte'),
                  hintText: dialogContext.tr('Contoh: 0x1000 atau 4096'),
                  errorText: errorText,
                ),
                onSubmitted: (_) => submit(),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(dialogContext.tr('Batal')),
                ),
                FilledButton(
                  onPressed: submit,
                  child: Text(dialogContext.tr('Lompat')),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
    if (result == null || !mounted) {
      return;
    }
    await _load(result, focusOffset: result);
  }

  Future<void> _copyPage() async {
    final page = _page;
    if (page == null || _bytes.isEmpty) {
      return;
    }
    final bytesPerRow = binaryBytesPerRowForWidth(
      MediaQuery.sizeOf(context).width,
    );
    final text = binaryDumpText(
      _bytes,
      baseOffset: page.start,
      bytesPerRow: bytesPerRow,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('Halaman ini disalin'))),
    );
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
    final formatLabel =
        _formatLabel.isEmpty ? context.tr('Tidak dikenal') : _formatLabel;
    final rows = <String>[
      context.tr('Path: {path}', {'path': widget.sourceLabel ?? widget.path}),
      context.tr('Format: {format}', {'format': formatLabel}),
      context.tr('Ukuran: {size}', {'size': formatByteSize(_totalBytes)}),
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

  Widget _buildBody(BuildContext context, ColorScheme scheme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, color: scheme.error, size: 40),
              const SizedBox(height: 12),
              Text(error, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _load(_page?.start ?? 0),
                child: Text(context.tr('Coba lagi')),
              ),
            ],
          ),
        ),
      );
    }
    if (_totalBytes <= 0) {
      return Center(
        child: Text(context.tr('File kosong')),
      );
    }
    final page = _page;
    if (page == null || _bytes.isEmpty) {
      return Center(
        child: Text(context.tr('File kosong atau tidak bisa ditampilkan')),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final bytesPerRow = binaryBytesPerRowForWidth(constraints.maxWidth);
        final rows = buildBinaryRows(
          _bytes,
          baseOffset: page.start,
          bytesPerRow: bytesPerRow,
        );
        return SelectionArea(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
            itemExtent: _rowHeight,
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              final focused = _focusOffset >= row.offset &&
                  _focusOffset < row.offset + row.byteCount;
              final rowColor =
                  focused ? scheme.onTertiaryContainer : scheme.onSurface;
              return Container(
                color: focused ? scheme.tertiaryContainer : null,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      height: 1.35,
                      color: rowColor,
                    ),
                    children: [
                      TextSpan(
                        text: row.offsetLabel,
                        style: TextStyle(
                          color: focused
                              ? scheme.onTertiaryContainer
                              : scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const TextSpan(text: '  '),
                      TextSpan(text: row.hex),
                      const TextSpan(text: '  '),
                      TextSpan(
                        text: row.ascii,
                        style: TextStyle(
                          color: focused
                              ? scheme.onTertiaryContainer
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  softWrap: false,
                ),
              );
            },
          ),
        );
      },
    );
  }

  String _rangeLabel(BuildContext context) {
    final page = _page;
    if (page == null || _totalBytes <= 0) {
      return context.tr('File kosong');
    }
    return context.tr('Byte {start}–{end} dari {total}', {
      'start': page.start,
      'end': page.lastByteOffset,
      'total': formatByteSize(_totalBytes),
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final page = _page;
    final formatLabel =
        _formatLabel.isEmpty ? context.tr('Tidak dikenal') : _formatLabel;
    final subtitle = _loading && page == null
        ? context.tr('Memuat…')
        : '$formatLabel · ${formatByteSize(_totalBytes)}';
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(baseNameOf(widget.path), overflow: TextOverflow.ellipsis),
            Text(
              subtitle,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Lompat ke offset'),
            onPressed: _totalBytes <= 0 || _loading ? null : _jumpDialog,
            icon: const Icon(Icons.my_location),
          ),
          IconButton(
            tooltip: context.tr('Salin halaman'),
            onPressed: _bytes.isEmpty || _loading ? null : _copyPage,
            icon: const Icon(Icons.copy_all_outlined),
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
              } else if (value == 'open_text' && !widget.remotePreview) {
                _openAsText();
              }
            },
            itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'info',
                child: Text(menuContext.tr('Info')),
              ),
              if (!widget.remotePreview)
                PopupMenuItem<String>(
                  value: 'open_text',
                  child: Text(menuContext.tr('Buka sebagai teks')),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _buildBody(context, scheme)),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: context.tr('Halaman sebelumnya'),
                    icon: const Icon(Icons.chevron_left),
                    onPressed: page != null && page.hasPrevious && !_loading
                        ? () => _load(page.start - kBinaryPageBytes)
                        : null,
                  ),
                  Expanded(
                    child: TextButton.icon(
                      onPressed:
                          _totalBytes <= 0 || _loading ? null : _jumpDialog,
                      icon: const Icon(Icons.tag, size: 16),
                      label: Text(
                        _rangeLabel(context),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Halaman berikutnya'),
                    icon: const Icon(Icons.chevron_right),
                    onPressed: page != null && page.hasNext && !_loading
                        ? () => _load(page.start + kBinaryPageBytes)
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
