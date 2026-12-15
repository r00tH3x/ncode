import 'dart:async';

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/large_file.dart' show formatByteSize;
import '../core/zip_export.dart';

/// Hasil dialog ekspor ZIP.
class ZipExportOutcome {
  const ZipExportOutcome.success(this.result)
      : cancelled = false,
        error = null;

  const ZipExportOutcome.cancelled()
      : result = null,
        cancelled = true,
        error = null;

  const ZipExportOutcome.failure(this.error)
      : result = null,
        cancelled = false;

  final ZipArchiveResult? result;
  final bool cancelled;
  final Object? error;
}

/// Dialog progres ekspor ZIP dengan tombol batal.
class ZipExportDialog {
  const ZipExportDialog._();

  /// Menampilkan dialog sampai ekspor selesai, gagal, atau dibatalkan.
  static Future<ZipExportOutcome> run(
    BuildContext context,
    ZipExportTask task,
  ) async {
    final outcome = await showDialog<ZipExportOutcome>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => _ZipExportProgressDialog(task: task),
    );
    return outcome ?? const ZipExportOutcome.cancelled();
  }
}

class _ZipExportProgressDialog extends StatefulWidget {
  const _ZipExportProgressDialog({required this.task});

  final ZipExportTask task;

  @override
  State<_ZipExportProgressDialog> createState() =>
      _ZipExportProgressDialogState();
}

class _ZipExportProgressDialogState extends State<_ZipExportProgressDialog> {
  ZipExportProgress _progress = const ZipExportProgress(
    phase: ZipExportPhase.scanning,
  );
  StreamSubscription<ZipExportProgress>? _subscription;
  bool _cancelling = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _subscription = widget.task.progress.listen((progress) {
      if (mounted) {
        setState(() => _progress = progress);
      }
    });

    widget.task.result.then<void>((result) {
      if (!mounted) {
        return;
      }
      _done = true;
      Navigator.of(context).pop(ZipExportOutcome.success(result));
    }).catchError((Object error) {
      if (!mounted) {
        return;
      }
      _done = true;
      Navigator.of(context).pop(
        error is ZipExportCancelled
            ? const ZipExportOutcome.cancelled()
            : ZipExportOutcome.failure(error),
      );
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    if (!_done) {
      unawaited(widget.task.cancel());
    }
    super.dispose();
  }

  void _cancel() {
    if (_cancelling) {
      return;
    }
    setState(() => _cancelling = true);
    unawaited(widget.task.cancel());
  }

  String _label(BuildContext context) {
    switch (_progress.phase) {
      case ZipExportPhase.scanning:
        return context.tr('Menyiapkan daftar file…');
      case ZipExportPhase.compressing:
        return context.tr('Mengompres {done} dari {total} file', {
          'done': _progress.filesDone,
          'total': _progress.totalFiles,
        });
      case ZipExportPhase.finishing:
        return context.tr('Menyelesaikan ZIP…');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = formatByteSize(_progress.totalBytes);
    final done = formatByteSize(_progress.bytesDone);
    final showFraction = _progress.phase != ZipExportPhase.scanning;

    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(context.tr('Mengekspor ZIP')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            LinearProgressIndicator(
              value: showFraction ? _progress.fraction : null,
            ),
            const SizedBox(height: 14),
            Text(_label(context)),
            const SizedBox(height: 4),
            Text(
              '$done / $total',
              style: theme.textTheme.bodySmall,
            ),
            if (_progress.currentFile.isNotEmpty &&
                _progress.phase == ZipExportPhase.compressing) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _progress.currentFile,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _cancelling ? null : _cancel,
            child: Text(
              context.tr(_cancelling ? 'Membatalkan…' : 'Batal'),
            ),
          ),
        ],
      ),
    );
  }
}
