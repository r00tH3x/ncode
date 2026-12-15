/// Ekspor ZIP proyek di isolate terpisah.
///
/// Kompresi ZIP di `archive` berjalan sinkron dan bisa memakan waktu lama.
/// Kalau dijalankan di isolate utama (UI), Android akan menganggap aplikasi
/// tidak merespons lalu mematikannya. Semua pekerjaan berat di file ini
/// dijalankan lewat [Isolate.spawn], lengkap dengan progres dan pembatalan.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

/// Nama folder/file yang tidak ikut diekspor.
const Set<String> kZipIgnoredNames = <String>{
  '.git',
  '.dart_tool',
  '.idea',
  '.vscode',
  '.gradle',
  'node_modules',
  'build',
};

/// Tahap pekerjaan ekspor ZIP.
enum ZipExportPhase { scanning, compressing, finishing }

/// Progres ekspor ZIP yang bisa ditampilkan di dialog.
class ZipExportProgress {
  const ZipExportProgress({
    required this.phase,
    this.filesDone = 0,
    this.totalFiles = 0,
    this.bytesDone = 0,
    this.totalBytes = 0,
    this.currentFile = '',
  });

  final ZipExportPhase phase;
  final int filesDone;
  final int totalFiles;
  final int bytesDone;
  final int totalBytes;
  final String currentFile;

  /// Nilai 0..1 untuk progress bar. Selama pemindaian masih `null`-like
  /// (dikembalikan 0) karena jumlah file belum diketahui.
  double get fraction {
    if (totalBytes > 0) {
      return (bytesDone / totalBytes).clamp(0.0, 1.0).toDouble();
    }
    if (totalFiles > 0) {
      return (filesDone / totalFiles).clamp(0.0, 1.0).toDouble();
    }
    return phase == ZipExportPhase.finishing ? 1 : 0;
  }
}

/// Hasil ekspor ZIP.
class ZipArchiveResult {
  const ZipArchiveResult({
    required this.path,
    required this.fileCount,
    required this.totalBytes,
    required this.archiveBytes,
  });

  final String path;
  final int fileCount;

  /// Total ukuran file sebelum dikompres.
  final int totalBytes;

  /// Ukuran file ZIP yang dihasilkan.
  final int archiveBytes;
}

/// Kesalahan saat mengekspor ZIP.
class ZipExportException implements Exception {
  const ZipExportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Dilempar saat ekspor ZIP dibatalkan pengguna.
class ZipExportCancelled implements Exception {
  const ZipExportCancelled();

  @override
  String toString() => 'Ekspor ZIP dibatalkan';
}

class _ZipEntry {
  const _ZipEntry(this.file, this.relativePath, this.length);

  final File file;
  final String relativePath;
  final int length;
}

/// Membuat arsip ZIP dari [rootPath] ke [outputPath].
///
/// Fungsi ini sengaja tidak memakai isolate supaya mudah dites. Pemanggil di
/// aplikasi sebaiknya memakai [startZipExport] agar tidak memblokir UI.
///
/// Melempar [ZipExportCancelled] kalau [isCancelled] menjadi `true`, dan
/// [ZipExportException] kalau folder proyek tidak ada. File ZIP yang setengah
/// jadi dihapus lagi saat gagal/dibatalkan.
Future<ZipArchiveResult> createZipArchive({
  required String rootPath,
  required String outputPath,
  void Function(ZipExportProgress progress)? onProgress,
  bool Function()? isCancelled,
  Set<String> ignoredNames = kZipIgnoredNames,
}) async {
  final root = Directory(rootPath);
  if (!await root.exists()) {
    throw const ZipExportException('Folder proyek tidak ditemukan');
  }

  bool cancelled() => isCancelled?.call() ?? false;

  onProgress?.call(const ZipExportProgress(phase: ZipExportPhase.scanning));

  final entries = <_ZipEntry>[];
  var totalBytes = 0;

  Future<void> walk(Directory directory, String relativePath) async {
    await for (final entity in directory.list(followLinks: false)) {
      if (cancelled()) {
        throw const ZipExportCancelled();
      }
      final name = _baseName(entity.path);
      if (name.isEmpty || ignoredNames.contains(name)) {
        continue;
      }
      final relative = relativePath.isEmpty ? name : '$relativePath/$name';
      if (entity is Directory) {
        await walk(entity, relative);
      } else if (entity is File) {
        final length = await entity.length();
        entries.add(_ZipEntry(entity, relative, length));
        totalBytes += length;
      }
    }
  }

  await walk(root, '');
  entries.sort((a, b) => a.relativePath.compareTo(b.relativePath));

  final outputFile = File(outputPath);
  await outputFile.parent.create(recursive: true);

  final encoder = ZipFileEncoder();
  encoder.create(outputPath);

  var filesDone = 0;
  var bytesDone = 0;
  final stopwatch = Stopwatch()..start();
  var lastReport = 0;

  void report({bool force = false}) {
    final elapsed = stopwatch.elapsedMilliseconds;
    if (!force && elapsed - lastReport < 80) {
      return;
    }
    lastReport = elapsed;
    onProgress?.call(
      ZipExportProgress(
        phase: ZipExportPhase.compressing,
        filesDone: filesDone,
        totalFiles: entries.length,
        bytesDone: bytesDone,
        totalBytes: totalBytes,
        currentFile: entries.isEmpty
            ? ''
            : entries[(filesDone - 1).clamp(0, entries.length - 1)]
                .relativePath,
      ),
    );
  }

  report(force: true);

  try {
    for (final entry in entries) {
      if (cancelled()) {
        throw const ZipExportCancelled();
      }
      await encoder.addFile(entry.file, entry.relativePath);
      filesDone++;
      bytesDone += entry.length;
      report();
    }
    // Pastikan progres terakhir 100% walau semua file selesai dalam <80 ms.
    report(force: true);

    onProgress?.call(
      ZipExportProgress(
        phase: ZipExportPhase.finishing,
        filesDone: filesDone,
        totalFiles: entries.length,
        bytesDone: totalBytes,
        totalBytes: totalBytes,
      ),
    );

    await encoder.close();
    final archiveBytes = await outputFile.length();
    return ZipArchiveResult(
      path: outputPath,
      fileCount: filesDone,
      totalBytes: totalBytes,
      archiveBytes: archiveBytes,
    );
  } catch (error) {
    try {
      encoder.closeSync();
    } catch (_) {
      // Arsip memang tidak selesai; abaikan kegagalan penutupan.
    }
    try {
      if (await outputFile.exists()) {
        await outputFile.delete();
      }
    } catch (_) {
      // Biarkan file sementara; sistem akan membersihkannya nanti.
    }
    rethrow;
  }
}

/// Tugas ekspor ZIP yang berjalan di isolate latar.
///
/// Pantau [progress], tunggu [result], dan panggil [cancel] kalau pengguna
/// menekan tombol batal.
class ZipExportTask {
  ZipExportTask._({
    required Isolate isolate,
    required ReceivePort resultPort,
    required ReceivePort exitPort,
    required this.outputPath,
  })  : _isolate = isolate,
        _resultPort = resultPort,
        _exitPort = exitPort {
    _progress = StreamController<ZipExportProgress>();
    _resultPort.listen(_onMessage);
    _exitPort.listen((_) {
      if (!_exited.isCompleted) {
        _exited.complete();
      }
      if (_finished || _cancelled) {
        return;
      }
      // Pesan hasil dan sinyal keluar isolate bisa tiba berdekatan. Beri
      // sedikit waktu supaya hasil yang sudah dikirim tidak dianggap gagal.
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (!_finished && !_cancelled) {
          _fail(const ZipExportException('Ekspor ZIP berhenti tak terduga'));
        }
      });
    });
  }

  /// Menyalakan isolate ekspor. Melempar error kalau isolate gagal dibuat.
  static Future<ZipExportTask> start({
    required String rootPath,
    required String outputPath,
  }) async {
    final resultPort = ReceivePort();
    final exitPort = ReceivePort();
    final isolate = await Isolate.spawn<_ZipWorkerArgs>(
      _zipWorkerMain,
      _ZipWorkerArgs(
        rootPath: rootPath,
        outputPath: outputPath,
        resultPort: resultPort.sendPort,
      ),
      onExit: exitPort.sendPort,
      errorsAreFatal: true,
      debugName: 'ncode-zip-export',
    );
    return ZipExportTask._(
      isolate: isolate,
      resultPort: resultPort,
      exitPort: exitPort,
      outputPath: outputPath,
    );
  }

  final Isolate _isolate;
  final ReceivePort _resultPort;
  final ReceivePort _exitPort;
  final String outputPath;
  final Completer<ZipArchiveResult> _completer = Completer<ZipArchiveResult>();
  final Completer<void> _exited = Completer<void>();

  late final StreamController<ZipExportProgress> _progress;
  SendPort? _control;
  bool _finished = false;
  bool _cancelled = false;

  /// Aliran progres dari isolate.
  Stream<ZipExportProgress> get progress => _progress.stream;

  /// Hasil akhir; berisi error [ZipExportCancelled] kalau dibatalkan.
  Future<ZipArchiveResult> get result => _completer.future;

  bool get isCancelled => _cancelled;

  void _onMessage(Object? message) {
    if (message is! List || message.isEmpty) {
      return;
    }
    switch (message[0]) {
      case 'ready':
        if (message.length > 1 && message[1] is SendPort) {
          _control = message[1] as SendPort;
        }
      case 'progress':
        if (message.length > 1 && message[1] is ZipExportProgress) {
          if (!_progress.isClosed) {
            _progress.add(message[1] as ZipExportProgress);
          }
        }
      case 'done':
        if (message.length > 1 && message[1] is ZipArchiveResult) {
          _finish(message[1] as ZipArchiveResult);
        }
      case 'cancelled':
        _completeCancel();
      case 'error':
        _fail(
          ZipExportException(
            message.length > 1 ? '${message[1]}' : 'Ekspor ZIP gagal',
          ),
        );
    }
  }

  void _finish(ZipArchiveResult result) {
    if (_finished) {
      return;
    }
    _finished = true;
    _completer.complete(result);
    _closePorts();
  }

  void _fail(Object error) {
    if (_finished) {
      return;
    }
    _finished = true;
    _completer.completeError(error);
    _closePorts();
  }

  void _completeCancel() {
    if (_finished) {
      return;
    }
    _finished = true;
    if (!_completer.isCompleted) {
      _completer.completeError(const ZipExportCancelled());
    }
    _closePorts();
  }

  void _closePorts() {
    _resultPort.close();
    _exitPort.close();
    if (!_progress.isClosed) {
      _progress.close();
    }
  }

  /// Menghentikan isolate dan menghapus file ZIP yang setengah jadi.
  Future<void> cancel() async {
    if (_finished || _cancelled) {
      return;
    }
    _cancelled = true;
    _control?.send('cancel');
    _isolate.kill(priority: Isolate.immediate);
    if (!_exited.isCompleted) {
      await _exited.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () {},
      );
    }
    _completeCancel();
    await _deletePartialFile();
  }

  Future<void> _deletePartialFile() async {
    final file = File(outputPath);
    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        if (await file.exists()) {
          await file.delete();
        }
        return;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
    }
  }

  /// Membersihkan sumber daya; aman dipanggil berkali-kali.
  void dispose() {
    if (!_finished) {
      unawaited(cancel());
    }
  }
}

/// Memulai ekspor ZIP di isolate latar.
Future<ZipExportTask> startZipExport({
  required String rootPath,
  required String outputPath,
}) {
  return ZipExportTask.start(rootPath: rootPath, outputPath: outputPath);
}

class _ZipWorkerArgs {
  const _ZipWorkerArgs({
    required this.rootPath,
    required this.outputPath,
    required this.resultPort,
  });

  final String rootPath;
  final String outputPath;
  final SendPort resultPort;
}

Future<void> _zipWorkerMain(_ZipWorkerArgs args) async {
  final control = ReceivePort();
  var cancelled = false;
  control.listen((message) {
    if (message == 'cancel') {
      cancelled = true;
    }
  });

  args.resultPort.send(<Object?>['ready', control.sendPort]);

  try {
    final result = await createZipArchive(
      rootPath: args.rootPath,
      outputPath: args.outputPath,
      onProgress: (progress) {
        args.resultPort.send(<Object?>['progress', progress]);
      },
      isCancelled: () => cancelled,
    );
    control.close();
    Isolate.exit(args.resultPort, <Object?>['done', result]);
  } on ZipExportCancelled {
    control.close();
    Isolate.exit(args.resultPort, <Object?>['cancelled']);
  } catch (error) {
    control.close();
    Isolate.exit(args.resultPort, <Object?>['error', '$error']);
  }
}

String _baseName(String path) {
  final normalized = path.replaceAll('\\', '/');
  final slash = normalized.lastIndexOf('/');
  return slash < 0 ? normalized : normalized.substring(slash + 1);
}
