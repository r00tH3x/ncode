import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Hasil satu perintah terminal lokal.
class LocalTerminalRunResult {
  const LocalTerminalRunResult({
    required this.exitCode,
    required this.stopped,
  });

  final int exitCode;
  final bool stopped;
}

/// Menjalankan perintah shell lokal untuk terminal Ncode.
///
/// Di Android perintah dijalankan lewat `/system/bin/sh -c`, dengan folder
/// kerja proyek dan environment terminal dasar. Ini bukan PTY penuh, jadi
/// aplikasi layar penuh seperti `vim`/`htop` belum didukung.
class LocalTerminalService {
  Process? _process;
  bool _stopRequested = false;

  bool get isRunning => _process != null;

  String get shellPath {
    if (Platform.isAndroid) {
      return '/system/bin/sh';
    }
    final envShell = Platform.environment['SHELL'];
    if (envShell != null && envShell.trim().isNotEmpty) {
      return envShell;
    }
    return '/bin/sh';
  }

  /// Menjalankan [command] dan mengirim setiap potongan output ke [onOutput].
  ///
  /// Melempar [StateError] kalau masih ada perintah lain yang berjalan.
  Future<LocalTerminalRunResult> run({
    required String command,
    required String workingDirectory,
    required void Function(String output) onOutput,
    String? homeDirectory,
  }) async {
    if (_process != null) {
      throw StateError('Terminal sedang menjalankan perintah lain.');
    }

    final process = await Process.start(
      shellPath,
      <String>['-c', command],
      workingDirectory: workingDirectory,
      environment: <String, String>{
        'TERM': 'xterm-256color',
        'COLORTERM': 'truecolor',
        'HOME': homeDirectory ?? workingDirectory,
        'PWD': workingDirectory,
      },
    );
    _process = process;
    _stopRequested = false;

    const decoder = Utf8Decoder(allowMalformed: true);
    var live = true;

    Future<void> pump(Stream<List<int>> stream) async {
      try {
        await stream.transform(decoder).forEach((data) {
          if (live) {
            onOutput(data);
          }
        });
      } catch (error) {
        if (live) {
          onOutput('\n[$error]\n');
        }
      }
    }

    final outFuture = pump(process.stdout);
    final errFuture = pump(process.stderr);
    try {
      final code = await process.exitCode;
      // Proses anak yang mewarisi pipe (mis. `sleep 100 &`) bisa membuat
      // stream tidak pernah tertutup. Jangan biarkan terminal macet.
      try {
        await Future.wait<void>(<Future<void>>[
          outFuture,
          errFuture,
        ]).timeout(const Duration(seconds: 2));
      } on TimeoutException {
        // Output dari proses latar diabaikan setelah shell selesai.
      }
      return LocalTerminalRunResult(
        exitCode: code,
        stopped: _stopRequested,
      );
    } finally {
      live = false;
      if (identical(_process, process)) {
        _process = null;
      }
      _stopRequested = false;
    }
  }

  /// Menghentikan perintah yang sedang berjalan.
  ///
  /// Mengembalikan `false` kalau tidak ada perintah aktif.
  bool stop() {
    final process = _process;
    if (process == null) {
      return false;
    }
    _stopRequested = true;
    process.kill(ProcessSignal.sigkill);
    return true;
  }

  /// Dipanggil saat layar terminal ditutup.
  void dispose() {
    final process = _process;
    if (process != null) {
      _stopRequested = true;
      process.kill(ProcessSignal.sigkill);
      _process = null;
    }
  }
}
