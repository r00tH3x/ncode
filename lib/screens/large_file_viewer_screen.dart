import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/file_utils.dart';
import '../core/large_file.dart';
import '../services/large_file_service.dart';

/// Penampil file besar: hanya baca, dimuat per halaman supaya aplikasi tidak
/// kehabisan memori saat membuka file puluhan MB.
class LargeFileViewerScreen extends StatefulWidget {
  const LargeFileViewerScreen({super.key, required this.path});

  final String path;

  @override
  State<LargeFileViewerScreen> createState() => _LargeFileViewerScreenState();
}

class _LargeFileViewerScreenState extends State<LargeFileViewerScreen> {
  late final LargeFileReader _reader = LargeFileReader(widget.path);
  final ScrollController _scroll = ScrollController();

  TextChunk? _chunk;
  List<String> _lines = const <String>[];
  bool _loading = true;
  Object? _error;
  String? _highlight;
  int _byteLength = 0;
  double? _dragProgress;

  @override
  void initState() {
    super.initState();
    unawaited(_load(0));
  }

  @override
  void dispose() {
    _scroll.dispose();
    unawaited(_reader.close());
    super.dispose();
  }

  Future<void> _load(int offset, {String? highlight}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _reader.open();
      final chunk = await _reader.readChunk(offset);
      final lines =
          chunk.text.isEmpty ? <String>[] : chunk.text.split('\n').toList();
      if (lines.isNotEmpty && lines.last.isEmpty) {
        lines.removeLast();
      }
      if (!mounted) {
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
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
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
    await _load(chunk.next);
  }

  Future<void> _jumpTo(double progress) async {
    final target = (_byteLength * progress).round().clamp(0, _byteLength - 1);
    await _load(target <= 0 ? 0 : target - 1);
  }

  Future<void> _search() async {
    final result = await showModalBottomSheet<_SearchSelection>(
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
    final offset = result.offset <= 0 ? 0 : result.offset - 1;
    await _load(offset, highlight: result.term);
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
      const SnackBar(content: Text('Halaman ini disalin')),
    );
  }

  Future<void> _share() async {
    await Share.shareXFiles(
      <XFile>[XFile(widget.path)],
      text: 'File dari Ncode',
    );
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
              '${formatByteSize(_byteLength)} · penampil file besar',
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Cari di file',
            icon: const Icon(Icons.search),
            onPressed: _search,
          ),
          IconButton(
            tooltip: 'Salin halaman',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: chunk == null ? null : _copyPage,
          ),
          IconButton(
            tooltip: 'Bagikan file',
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
                      'Hanya baca — dimuat per halaman agar file besar tidak '
                      'membuat aplikasi keluar.',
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
                    tooltip: 'Halaman sebelumnya',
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
                    tooltip: 'Halaman berikutnya',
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
              Text('Gagal membaca file: $error', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _load(_chunk?.start ?? 0),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      );
    }
    if (_lines.isEmpty) {
      return const Center(
          child: Text('File kosong atau tidak bisa ditampilkan'));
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
  const _SearchSelection({required this.offset, required this.term});

  final int offset;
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
      if (!mounted) {
        return;
      }
      setState(() {
        _result = result;
        _running = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _running = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Pencarian gagal: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final result = _result;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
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
                      decoration: const InputDecoration(
                        labelText: 'Cari di file besar',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _running ? null : _run,
                    child: const Text('Cari'),
                  ),
                ],
              ),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: const Text('Bedakan besar/kecil huruf'),
              value: _caseSensitive,
              onChanged: (value) => setState(() => _caseSensitive = value),
            ),
            if (_running) const LinearProgressIndicator(),
            if (result != null)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    result.matches.isEmpty
                        ? 'Tidak ada hasil untuk "$_term"'
                        : '${result.matches.length}${result.limitReached ? '+' : ''}'
                            ' hasil untuk "$_term"',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: result == null
                  ? const Center(
                      child:
                          Text('Ketik kata kunci untuk mencari di file ini.'),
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
                            match.line.isEmpty ? '(baris kosong)' : match.line,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                            ),
                          ),
                          subtitle: Text(
                            widget.fileLength <= 0
                                ? 'Byte ${match.offset}'
                                : '${((match.offset / widget.fileLength) * 100).toStringAsFixed(1)}% dari file',
                          ),
                          onTap: () => Navigator.of(context).pop(
                            _SearchSelection(
                              offset: match.offset,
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
