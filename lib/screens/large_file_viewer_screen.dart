import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/large_file.dart';
import '../core/large_file_splice.dart';
import '../services/large_file_service.dart';
import '../widgets/import_progress_dialog.dart';

/// Penampil file besar: hanya baca, dimuat per halaman supaya aplikasi tidak
/// kehabisan memori saat membuka file puluhan MB.
class LargeFileViewerScreen extends StatefulWidget {
  const LargeFileViewerScreen({super.key, required this.path});

  final String path;

  @override
  State<LargeFileViewerScreen> createState() => _LargeFileViewerScreenState();
}

class _LargeFileViewerScreenState extends State<LargeFileViewerScreen> {
  late LargeFileReader _reader;
  final ScrollController _scroll = ScrollController();

  TextChunk? _chunk;
  List<String> _lines = const <String>[];
  bool _loading = true;
  Object? _error;
  String? _highlight;
  int _byteLength = 0;
  double? _dragProgress;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _reader = LargeFileReader(widget.path);
    unawaited(_load(0));
  }

  @override
  void dispose() {
    _scroll.dispose();
    unawaited(_reader.close());
    super.dispose();
  }

  Future<void> _load(
    int offset, {
    String? highlight,
    bool alignToLine = true,
  }) async {
    final token = ++_loadToken;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _reader.open();
      final chunk = await _reader.readChunk(
        offset,
        alignToLine: alignToLine,
      );
      final lines = _visualLines(chunk.text);
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _byteLength = _reader.length;
        _chunk = chunk;
        _lines = lines;
        if (highlight != null) {
          _highlight = highlight;
        }
        _loading = false;
      });
      if (_scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    } catch (error) {
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  /// Memecah baris yang sangat panjang menjadi potongan pendek supaya Flutter
  /// tidak perlu mengukur satu baris sepanjang ratusan kilobita sekaligus.
  static List<String> _visualLines(String text) {
    if (text.isEmpty) {
      return <String>[];
    }
    final lines = <String>[];
    const maxRow = 2000;
    for (final line in text.split('\n')) {
      if (line.length <= maxRow) {
        lines.add(line);
        continue;
      }
      var start = 0;
      while (start < line.length) {
        var end = start + maxRow;
        if (end > line.length) {
          end = line.length;
        }
        // Jangan membelah pasangan surrogate (emoji, huruf langka).
        if (end < line.length) {
          final unit = line.codeUnitAt(end - 1);
          if (unit >= 0xD800 && unit <= 0xDBFF) {
            end += 1;
          }
        }
        lines.add(line.substring(start, end));
        start = end;
      }
    }
    if (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return lines;
  }

  double get _progress {
    final chunk = _chunk;
    if (chunk == null || _byteLength <= 0) {
      return 0;
    }
    return (chunk.start / _byteLength).clamp(0.0, 1.0);
  }

  Future<void> _previous() async {
    final chunk = _chunk;
    if (chunk == null || chunk.start <= 0) {
      return;
    }
    final target = (chunk.start - FileSizeLimits.viewerPageBytes).clamp(
      0,
      _byteLength,
    );
    await _load(target);
  }

  Future<void> _next() async {
    final chunk = _chunk;
    if (chunk == null || chunk.next >= _byteLength) {
      return;
    }
    // Kalau halaman sebelumnya berhenti di tengah baris panjang, lanjutkan
    // tepat dari byte berikutnya (jangan lompat ke baris setelahnya).
    await _load(chunk.next, alignToLine: chunk.alignedEnd);
  }

  Future<void> _jumpTo(double progress) async {
    if (_byteLength <= 0) {
      return;
    }
    var target = (_byteLength * progress).round();
    final lastPageStart =
        math.max(0, _byteLength - FileSizeLimits.viewerPageBytes);
    if (target > lastPageStart) {
      target = lastPageStart;
    }
    await _load(target);
  }

  void _showSnack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// Membuka editor layar penuh untuk satu halaman, lalu mengganti rentang
  /// byte halaman itu di file tanpa memuat seluruh file.
  Future<void> _editPage() async {
    final chunk = _chunk;
    if (chunk == null) {
      return;
    }
    final start = chunk.start;
    final end = chunk.next;
    String text;
    try {
      final raf = await File(widget.path).open();
      try {
        await raf.setPosition(start);
        final bytes = await raf.read(end - start);
        text = utf8.decode(bytes);
      } finally {
        await raf.close();
      }
    } on FormatException {
      _showSnack(
        context.tr(
          'Halaman ini bukan teks UTF-8 yang valid, jadi belum bisa diedit.',
        ),
      );
      return;
    } catch (error) {
      _showSnack(
        context.tr('Gagal membaca halaman: {error}', {'error': error}),
      );
      return;
    }
    if (!mounted) {
      return;
    }

    final controller = TextEditingController(text: text);
    final edited = await showDialog<String>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: Text(dialogContext.tr('Edit halaman')),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(controller.text),
                child: Text(dialogContext.tr('Simpan')),
              ),
            ],
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    dialogContext.tr(
                      'Perubahan langsung disimpan ke file saat kamu menekan '
                      'Simpan.',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      color:
                          Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        height: 1.4,
                      ),
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        hintText: dialogContext.tr('Isi halaman'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    controller.dispose();
    if (edited == null || edited == text || !mounted) {
      return;
    }

    try {
      final summary = await spliceLargeFile(widget.path, start, end, edited);
      _reader = LargeFileReader(widget.path);
      await _load(start);
      if (!mounted) {
        return;
      }
      _showSnack(
        context.tr('Halaman disimpan ({size})', {
          'size': formatByteSize(summary.bytesWritten),
        }),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showSnack(
        context.tr('Gagal menyimpan halaman: {error}', {'error': error}),
      );
    }
  }

  Future<void> _search() async {
    final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _LargeFileSearchSheet(
        path: widget.path,
        fileLength: _byteLength,
      ),
    );
    if (result == null || !mounted) {
      return;
    }

    if (result is _ReplaceRequest) {
      // Isi file berubah, jadi pembaca lama ditutup dulu agar tidak membaca
      // data lama, lalu dibuka ulang setelah penggantian selesai.
      final offset = _chunk?.start ?? 0;
      await _reader.close();
      if (!mounted) {
        return;
      }
      var message = context.tr('Tidak ada teks yang diganti');
      try {
        final summary = await ImportProgress.run(
          context,
          context.tr('Mengganti teks…'),
          () => replaceLargeFile(
            widget.path,
            result.term,
            result.replacement,
            caseSensitive: result.caseSensitive,
          ),
        );
        if (summary.replacements > 0) {
          message = context.tr('{count} teks diganti di file ini', {
            'count': summary.replacements,
          });
        }
      } catch (error) {
        message = context.tr('Gagal mengganti teks: {error}', {
          'error': error,
        });
      }
      if (!mounted) {
        return;
      }
      _reader = LargeFileReader(widget.path);
      await _load(offset, highlight: result.term);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      return;
    }

    if (result is! _SearchSelection) {
      return;
    }
    final lineLength = result.occurrenceOffset - result.offset;
    if (lineLength <= 2000) {
      // Baris normal: mulai halaman tepat di awal baris.
      await _load(result.offset, highlight: result.term);
      return;
    }
    // Baris sangat panjang (mis. JavaScript hasil minify): mulai sedikit
    // sebelum kemunculan supaya kata yang dicari langsung terlihat di baris
    // pertama, bukan terkubur puluhan KB di bawah.
    final start = math.max(0, result.occurrenceOffset - 512);
    await _load(start, highlight: result.term, alignToLine: false);
  }

  Future<void> _copyPage() async {
    final chunk = _chunk;
    if (chunk == null) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: chunk.text));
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final chunk = _chunk;
    final percent = (_progress * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(baseNameOf(widget.path), overflow: TextOverflow.ellipsis),
            Text(
              context.tr('{size} · penampil file besar', {
                'size': formatByteSize(_byteLength),
              }),
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Cari di file'),
            icon: const Icon(Icons.search),
            onPressed: _search,
          ),
          IconButton(
            tooltip: context.tr('Edit halaman'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: chunk == null ? null : _editPage,
          ),
          IconButton(
            tooltip: context.tr('Salin halaman'),
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: chunk == null ? null : _copyPage,
          ),
          IconButton(
            tooltip: context.tr('Bagikan file'),
            icon: const Icon(Icons.ios_share),
            onPressed: _share,
          ),
        ],
      ),
      body: Column(
        children: [
          Material(
            color: scheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.memory,
                    size: 18,
                    color: scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr(
                        'Dimuat per halaman agar file besar tidak membuat '
                        'aplikasi keluar. Edit satu halaman lewat tombol pensil.',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: _buildBody(scheme)),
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
                    onPressed:
                        chunk == null || chunk.start <= 0 ? null : _previous,
                  ),
                  Expanded(
                    child: Slider(
                      value: _dragProgress ?? _progress,
                      onChanged: (value) =>
                          setState(() => _dragProgress = value),
                      onChangeEnd: (value) {
                        setState(() => _dragProgress = null);
                        _jumpTo(value);
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Halaman berikutnya'),
                    icon: const Icon(Icons.chevron_right),
                    onPressed: chunk == null || chunk.next >= _byteLength
                        ? null
                        : _next,
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '$percent%',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(ColorScheme scheme) {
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
              Icon(Icons.error_outline, color: scheme.error, size: 36),
              const SizedBox(height: 12),
              Text(
                context.tr('Gagal membaca file: {error}', {'error': error}),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _load(_chunk?.start ?? 0),
                child: Text(context.tr('Coba lagi')),
              ),
            ],
          ),
        ),
      );
    }
    if (_lines.isEmpty) {
      return Center(
        child: Text(context.tr('File kosong atau tidak bisa ditampilkan')),
      );
    }

    final textStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12.5,
      height: 1.4,
      color: scheme.onSurface,
    );
    final highlightStyle = TextStyle(
      backgroundColor: scheme.tertiaryContainer,
      color: scheme.onTertiaryContainer,
      fontWeight: FontWeight.w600,
    );

    return SelectionArea(
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        itemCount: _lines.length,
        itemBuilder: (context, index) {
          final line = _lines[index];
          final ranges = _highlight == null
              ? const <(int, int)>[]
              : highlightRanges(line, _highlight!);
          if (ranges.isEmpty) {
            return Text(line.isEmpty ? ' ' : line, style: textStyle);
          }
          return Text.rich(
            TextSpan(
              style: textStyle,
              children: _highlightedSpans(line, ranges, highlightStyle),
            ),
          );
        },
      ),
    );
  }

  List<InlineSpan> _highlightedSpans(
    String line,
    List<(int, int)> ranges,
    TextStyle highlightStyle,
  ) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final (start, end) in ranges) {
      if (start > cursor) {
        spans.add(TextSpan(text: line.substring(cursor, start)));
      }
      spans.add(
        TextSpan(text: line.substring(start, end), style: highlightStyle),
      );
      cursor = end;
    }
    if (cursor < line.length) {
      spans.add(TextSpan(text: line.substring(cursor)));
    }
    return spans;
  }
}

class _SearchSelection {
  const _SearchSelection({
    required this.offset,
    required this.occurrenceOffset,
    required this.term,
  });

  final int offset;
  final int occurrenceOffset;
  final String term;
}

class _LargeFileSearchSheet extends StatefulWidget {
  const _LargeFileSearchSheet({
    required this.path,
    required this.fileLength,
  });

  final String path;
  final int fileLength;

  @override
  State<_LargeFileSearchSheet> createState() => _LargeFileSearchSheetState();
}

class _LargeFileSearchSheetState extends State<_LargeFileSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  bool _caseSensitive = false;
  bool _running = false;
  int _requestToken = 0;
  String? _term;
  LargeFileSearchResult? _result;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final term = _controller.text.trim();
    if (term.isEmpty) {
      return;
    }
    final token = ++_requestToken;
    setState(() {
      _running = true;
      _term = term;
      _result = null;
    });
    try {
      final result = await searchLargeFile(
        widget.path,
        term,
        caseSensitive: _caseSensitive,
      );
      if (!mounted || token != _requestToken) {
        return;
      }
      setState(() {
        _result = result;
        _running = false;
      });
    } catch (error) {
      if (!mounted || token != _requestToken) {
        return;
      }
      setState(() => _running = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Pencarian gagal: {error}', {'error': error}),
          ),
        ),
      );
    }
  }

  Future<void> _replaceAll() async {
    final term = _term;
    final result = _result;
    if (term == null || term.isEmpty || result == null) {
      return;
    }
    if (result.matches.isEmpty) {
      return;
    }

    final replacement = await showDialog<String>(
      context: context,
      builder: (_) => _ReplaceDialog(term: term, count: result.matches.length),
    );
    if (replacement == null || !mounted) {
      return;
    }

    Navigator.of(context).pop(
      _ReplaceRequest(
        term: term,
        replacement: replacement,
        caseSensitive: _caseSensitive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final result = _result;
    final media = MediaQuery.of(context);
    final available = math.max(
      0.0,
      media.size.height - media.viewInsets.bottom,
    );
    // Tinggi lembar + padding keyboard tidak boleh melebihi layar.
    final sheetHeight = math.min(media.size.height * 0.75, available);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: sheetHeight,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _run(),
                      decoration: InputDecoration(
                        labelText: context.tr('Cari di file besar'),
                        prefixIcon: const Icon(Icons.search),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _running ? null : _run,
                    child: Text(context.tr('Cari')),
                  ),
                ],
              ),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: Text(context.tr('Bedakan besar/kecil huruf')),
              value: _caseSensitive,
              onChanged: (value) => setState(() => _caseSensitive = value),
            ),
            if (_running) const LinearProgressIndicator(),
            if (result != null)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        result.matches.isEmpty
                            ? context.tr('Tidak ada hasil untuk "{term}"', {
                                'term': _term,
                              })
                            : context.tr('{count} hasil untuk "{term}"', {
                                'count': '${result.matches.length}'
                                    '${result.limitReached ? '+' : ''}',
                                'term': _term,
                              }),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (result.matches.isNotEmpty && !_running)
                      TextButton.icon(
                        onPressed: _replaceAll,
                        icon: const Icon(Icons.find_replace, size: 16),
                        label: Text(context.tr('Ganti…')),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: result == null
                  ? Center(
                      child: Text(
                        context.tr(
                          'Ketik kata kunci untuk mencari di file ini.',
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: result.matches.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final match = result.matches[index];
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.notes, size: 18),
                          title: Text(
                            match.line.isEmpty
                                ? context.tr('(baris kosong)')
                                : match.line,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                            ),
                          ),
                          subtitle: Text(
                            widget.fileLength <= 0
                                ? context.tr('Byte {offset}', {
                                    'offset': match.offset,
                                  })
                                : context.tr('{percent}% dari file', {
                                    'percent':
                                        ((match.offset / widget.fileLength) *
                                                100)
                                            .toStringAsFixed(1),
                                  }),
                          ),
                          onTap: () => Navigator.of(context).pop(
                            _SearchSelection(
                              offset: match.offset,
                              occurrenceOffset: match.occurrenceOffset,
                              term: _term ?? '',
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Permintaan penggantian teks; dijalankan oleh penampil setelah sheet
/// ditutup supaya progres punya dialog sendiri dan tidak bisa dibatalkan.
class _ReplaceRequest {
  const _ReplaceRequest({
    required this.term,
    required this.replacement,
    required this.caseSensitive,
  });

  final String term;
  final String replacement;
  final bool caseSensitive;
}

/// Dialog sederhana untuk meminta teks pengganti.
class _ReplaceDialog extends StatefulWidget {
  const _ReplaceDialog({required this.term, required this.count});

  final String term;
  final int count;

  @override
  State<_ReplaceDialog> createState() => _ReplaceDialogState();
}

class _ReplaceDialogState extends State<_ReplaceDialog> {
  final TextEditingController _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('Ganti teks')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr(
              '{count} kemunculan "{term}" akan diganti.\n'
              'Perubahan langsung disimpan ke file.',
              {'count': widget.count, 'term': widget.term},
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _input,
            autofocus: true,
            decoration: InputDecoration(
              labelText: context.tr('Teks pengganti'),
              helperText: context.tr('Kosongkan untuk menghapus teks'),
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Batal')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_input.text),
          child: Text(context.tr('Ganti semua')),
        ),
      ],
    );
  }
}
