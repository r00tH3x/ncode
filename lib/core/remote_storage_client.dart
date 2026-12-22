/// Klien FTP/FTPS dan WebDAV murni Dart.
///
/// Hanya membuka koneksi ketika pengguna memilih profil atau menjalankan aksi
/// di layar penyimpanan remote. Tidak ada koneksi latar belakang dan tidak ada
/// unggahan otomatis.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'app_info.dart';
import 'remote_storage.dart';

/// Batas aman ukuran file yang dibaca/diunggah lewat klien remote.
const int kRemoteStorageMaxFileBytes = 32 * 1024 * 1024;

/// Batas ukuran daftar direktori (MLSD/LIST/XML WebDAV).
const int kRemoteStorageMaxListingBytes = 8 * 1024 * 1024;

/// Klien penyimpanan remote yang sudah terhubung.
abstract class RemoteStorageClient {
  Future<List<RemoteEntry>> list(String path);

  Future<Uint8List> download(
    String path, {
    int maxBytes = kRemoteStorageMaxFileBytes,
  });

  Future<void> upload(String path, List<int> bytes);

  Future<void> createDirectory(String path);

  Future<void> delete(String path, {required bool isDirectory});

  Future<void> rename(String from, String to, {bool isDirectory = false});

  Future<void> close();
}

/// Membuka koneksi sesuai profil. Panggil hanya dari aksi eksplisit pengguna.
Future<RemoteStorageClient> connectRemoteStorage(
  RemoteStorageProfile profile,
) async {
  final host = normalizeRemoteStorageHost(profile.host);
  if (host.isEmpty) {
    throw const RemoteStorageException('Host wajib diisi.');
  }
  if (RegExp(r'\s').hasMatch(host)) {
    throw const RemoteStorageException('Host tidak valid');
  }
  if (profile.effectivePort < 1 || profile.effectivePort > 65535) {
    throw const RemoteStorageException('Port harus angka 1–65535.');
  }
  if (profile.kind.isFtp) {
    final client = FtpRemoteStorageClient(profile);
    await client.connect();
    return client;
  }
  final client = WebDavRemoteStorageClient(profile);
  await client.connect();
  return client;
}

String _safeRemotePath(String raw) {
  if (raw.contains('\n') ||
      raw.contains('\r') ||
      raw.contains('\u0000') ||
      raw.contains('\\')) {
    throw const RemoteStorageException('Path remote tidak valid');
  }
  return normalizeRemotePath(raw);
}

/// Klien FTP (pasif) dan FTPS (AUTH TLS eksplisit).
class FtpRemoteStorageClient implements RemoteStorageClient {
  FtpRemoteStorageClient(this.profile, {this.connectTimeout = _defaultTimeout});

  static const Duration _defaultTimeout = Duration(seconds: 15);

  final RemoteStorageProfile profile;
  final Duration connectTimeout;

  _FtpControl? _control;
  bool _closed = false;

  Future<void> connect() async {
    final host = normalizeRemoteStorageHost(profile.host);
    final port = profile.effectivePort;
    Socket socket;
    try {
      socket = await Socket.connect(host, port, timeout: connectTimeout);
    } on TimeoutException {
      throw RemoteStorageException(
        'Timeout saat menghubungi {host}:{port}',
        <String, Object?>{'host': host, 'port': port},
      );
    } on SocketException catch (error) {
      throw RemoteStorageException(
        'Tidak dapat terhubung ke {host}:{port}: {error}',
        <String, Object?>{
          'host': host,
          'port': port,
          'error': error.message,
        },
      );
    }

    var control = _FtpControl();
    control.attach(socket);
    try {
      var greeting = await control.readReply();
      if (greeting.code == 120) {
        greeting = await control.readReply();
      }
      if (greeting.code != 220 && greeting.code != 230) {
        throw RemoteStorageException(
          'Perintah FTP gagal ({code}): {message}',
          <String, Object?>{
            'code': greeting.code,
            'message': greeting.message,
          },
          greeting.code,
        );
      }

      if (profile.kind == RemoteStorageKind.ftps) {
        await control.command('AUTH TLS', <int>[234]);
        final plain = control.detachForUpgrade();
        try {
          final secure = await SecureSocket.secure(
            plain,
            host: host,
            onBadCertificate:
                profile.allowSelfSigned ? (X509Certificate _) => true : null,
          );
          control = _FtpControl();
          control.attach(secure);
        } catch (error) {
          plain.destroy();
          throw RemoteStorageException(
            'Gagal memulai TLS FTP: {error}',
            <String, Object?>{'error': error},
          );
        }
        await control.command('PBSZ 0', <int>[200]);
        await control.command('PROT P', <int>[200]);
      }

      final username = profile.username.trim();
      if (username.isEmpty) {
        final reply =
            await control.command('USER anonymous', <int>[230, 331, 332]);
        if (reply.code == 331) {
          await control.command('PASS anonymous@', <int>[230, 202]);
        } else if (reply.code == 332) {
          throw const RemoteStorageException(
            'Server FTP meminta akun tambahan yang tidak didukung',
          );
        }
      } else {
        if (username.contains('\n') ||
            username.contains('\r') ||
            username.contains('\u0000')) {
          throw const RemoteStorageException('Nama pengguna tidak valid');
        }
        final reply =
            await control.command('USER $username', <int>[230, 331, 332]);
        if (reply.code == 331 || reply.code == 332) {
          final password = profile.password;
          if (password.contains('\n') ||
              password.contains('\r') ||
              password.contains('\u0000')) {
            throw const RemoteStorageException('Kata sandi tidak valid');
          }
          await control.command('PASS $password', <int>[230, 202]);
        }
      }
    } catch (_) {
      await control.close();
      rethrow;
    }

    _control = control;
    // Beberapa server lama tetap memakai Latin-1 setelah login. OPTS UTF8
    // bersifat opsional; kegagalannya tidak boleh menggagalkan koneksi.
    try {
      await control.command('OPTS UTF8 ON', <int>[200]);
    } on RemoteStorageException {
      // Abaikan: server tidak mendukung opsi UTF-8.
    }
  }

  _FtpControl _requireControl() {
    final control = _control;
    if (_closed || control == null) {
      throw const RemoteStorageException('Koneksi FTP ditutup server');
    }
    return control;
  }

  Future<Socket> _openPassive(_FtpControl control) async {
    final host = normalizeRemoteStorageHost(profile.host);
    int? dataPort;
    String? dataHost;

    await control.send('PASV');
    var reply = await control.readReply();
    if (reply.code == 227) {
      final match = RegExp(
        r'\((\d+),(\d+),(\d+),(\d+),(\d+),(\d+)\)',
      ).firstMatch(reply.message);
      if (match != null) {
        final values = <int>[
          for (var i = 1; i <= 6; i++) int.parse(match.group(i)!),
        ];
        if (values.take(4).every((value) => value >= 0 && value <= 255) &&
            values[4] >= 0 &&
            values[4] <= 255 &&
            values[5] >= 0 &&
            values[5] <= 255) {
          dataHost = values.take(4).join('.');
          dataPort = values[4] * 256 + values[5];
        }
      }
    }
    if (dataPort == null || dataPort <= 0) {
      // Server yang hanya mendukung EPSV (umum pada koneksi IPv6).
      await control.send('EPSV');
      reply = await control.readReply();
      if (reply.code == 229) {
        final epsv = RegExp(r'\(\|\|\|(\d+)\|\)').firstMatch(reply.message);
        if (epsv != null) {
          dataPort = int.tryParse(epsv.group(1)!);
          dataHost = control.peerAddress;
        }
      }
    }
    if (dataPort == null || dataPort < 1 || dataPort > 65535) {
      throw RemoteStorageException(
        'Server FTP mengirim respons PASV tidak valid',
        <String, Object?>{'code': reply.code, 'message': reply.message},
        reply.code,
      );
    }
    // Server di balik NAT sering mengirim IP privat yang salah. Alamat kontrol
    // lebih aman dipakai untuk data.
    final peer = control.peerAddress;
    final connectHost = peer.isEmpty ? (dataHost ?? host) : peer;
    final displayHost = connectHost.isEmpty ? host : connectHost;
    try {
      return await Socket.connect(
        connectHost,
        dataPort,
        timeout: connectTimeout,
      );
    } on TimeoutException {
      throw RemoteStorageException(
        'Timeout saat menghubungi {host}:{port}',
        <String, Object?>{'host': displayHost, 'port': dataPort},
      );
    } on SocketException catch (error) {
      throw RemoteStorageException(
        'Tidak dapat terhubung ke {host}:{port}: {error}',
        <String, Object?>{
          'host': displayHost,
          'port': dataPort,
          'error': error.message,
        },
      );
    }
  }

  Future<Socket> _secureData(Socket data) async {
    if (profile.kind != RemoteStorageKind.ftps) {
      return data;
    }
    try {
      return await SecureSocket.secure(
        data,
        host: normalizeRemoteStorageHost(profile.host),
        onBadCertificate:
            profile.allowSelfSigned ? (X509Certificate _) => true : null,
      );
    } catch (error) {
      data.destroy();
      throw RemoteStorageException(
        'Gagal memulai TLS FTP: {error}',
        <String, Object?>{'error': error},
      );
    }
  }

  Future<Uint8List> _readData(
    Socket data, {
    required int maxBytes,
  }) async {
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in data.timeout(const Duration(seconds: 30))) {
        builder.add(chunk);
        if (builder.length > maxBytes) {
          throw RemoteStorageException(
            'Ukuran file melebihi batas {limit}',
            <String, Object?>{'limit': maxBytes},
          );
        }
      }
    } on TimeoutException {
      throw const RemoteStorageException('Transfer FTP timeout');
    } finally {
      try {
        await data.close();
      } catch (_) {
        // Koneksi data mungkin sudah ditutup server.
      }
      try {
        data.destroy();
      } catch (_) {
        // Abaikan.
      }
    }
    return builder.takeBytes();
  }

  Future<_FtpReply> _startTransfer(
    _FtpControl control,
    String command,
  ) async {
    final reply = await control.command(command, <int>[125, 150]);
    return reply;
  }

  Future<_FtpReply> _finishTransfer(_FtpControl control) async {
    final reply = await control.readReply();
    if (reply.code < 200 || reply.code >= 300) {
      throw RemoteStorageException(
        'Perintah FTP gagal ({code}): {message}',
        <String, Object?>{'code': reply.code, 'message': reply.message},
        reply.code,
      );
    }
    return reply;
  }

  Future<String> _listRaw(
    _FtpControl control,
    String path, {
    required bool useMlsd,
  }) async {
    final rawData = await _openPassive(control);
    Socket? data;
    try {
      await control.command(
        useMlsd ? 'MLSD $path' : 'LIST $path',
        <int>[125, 150],
      );
      data = await _secureData(rawData);
      final bytes = await _readData(
        data,
        maxBytes: kRemoteStorageMaxListingBytes,
      );
      await _finishTransfer(control);
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      try {
        await data?.close();
      } catch (_) {
        // Abaikan.
      }
      try {
        rawData.destroy();
      } catch (_) {
        // Abaikan.
      }
      rethrow;
    }
  }

  @override
  Future<List<RemoteEntry>> list(String path) async {
    final control = _requireControl();
    final normalized = _safeRemotePath(path);
    await control.command('CWD $normalized', <int>[250, 200]);

    String raw;
    var usedMlsd = true;
    try {
      raw = await _listRaw(control, normalized, useMlsd: true);
      if (!_looksLikeMlsd(raw)) {
        usedMlsd = false;
        raw = await _listRaw(control, normalized, useMlsd: false);
      }
    } on RemoteStorageException catch (error) {
      // Server yang tidak mendukung MLSD biasanya menjawab 500/501/502/504.
      final code = error.code;
      if (code != 500 && code != 501 && code != 502 && code != 504) {
        rethrow;
      }
      usedMlsd = false;
      raw = await _listRaw(control, normalized, useMlsd: false);
    }

    return usedMlsd
        ? parseMlsdListing(normalized, raw)
        : parseListListing(normalized, raw);
  }

  bool _looksLikeMlsd(String raw) {
    for (final line in const LineSplitter().convert(raw)) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      // Baris MLSD selalu diawali fakta seperti `type=...;`.
      return RegExp(r'^[A-Za-z0-9-]+=').hasMatch(trimmed);
    }
    return true;
  }

  @override
  Future<Uint8List> download(
    String path, {
    int maxBytes = kRemoteStorageMaxFileBytes,
  }) async {
    final control = _requireControl();
    final normalized = _safeRemotePath(path);
    await control.command('TYPE I', <int>[200]);
    final rawData = await _openPassive(control);
    Socket? data;
    try {
      await _startTransfer(control, 'RETR $normalized');
      data = await _secureData(rawData);
      final bytes = await _readData(data, maxBytes: maxBytes);
      await _finishTransfer(control);
      return bytes;
    } catch (error) {
      try {
        await data?.close();
      } catch (_) {
        // Abaikan.
      }
      try {
        rawData.destroy();
      } catch (_) {
        // Abaikan.
      }
      if (error is RemoteStorageException &&
          error.message == 'Ukuran file melebihi batas {limit}') {
        // Buang balasan akhir transfer agar perintah berikutnya tidak membaca
        // sisa respons 426/226 dari transfer yang dibatalkan.
        try {
          await control.readReply().timeout(const Duration(seconds: 2));
        } catch (_) {
          // Koneksi bisa saja sudah ditutup server.
        }
      }
      rethrow;
    }
  }

  @override
  Future<void> upload(String path, List<int> bytes) async {
    final control = _requireControl();
    final normalized = _safeRemotePath(path);
    if (bytes.length > kRemoteStorageMaxFileBytes) {
      throw RemoteStorageException(
        'Ukuran file melebihi batas {limit}',
        <String, Object?>{'limit': kRemoteStorageMaxFileBytes},
      );
    }
    await control.command('TYPE I', <int>[200]);
    final rawData = await _openPassive(control);
    Socket? data;
    try {
      await _startTransfer(control, 'STOR $normalized');
      data = await _secureData(rawData);
      data.add(bytes);
      await data.flush();
      await data.close();
      data.destroy();
      await _finishTransfer(control);
    } catch (_) {
      try {
        await data?.close();
      } catch (_) {
        // Abaikan.
      }
      try {
        rawData.destroy();
      } catch (_) {
        // Abaikan.
      }
      rethrow;
    }
  }

  @override
  Future<void> createDirectory(String path) async {
    final control = _requireControl();
    final normalized = _safeRemotePath(path);
    await control.command('MKD $normalized', <int>[257, 250]);
  }

  @override
  Future<void> delete(String path, {required bool isDirectory}) async {
    final control = _requireControl();
    final normalized = _safeRemotePath(path);
    await control.command(
      '${isDirectory ? 'RMD' : 'DELE'} $normalized',
      <int>[250, 257],
    );
  }

  @override
  Future<void> rename(
    String from,
    String to, {
    bool isDirectory = false,
  }) async {
    final control = _requireControl();
    final source = _safeRemotePath(from);
    final target = _safeRemotePath(to);
    await control.command('RNFR $source', <int>[350]);
    await control.command('RNTO $target', <int>[250]);
  }

  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    final control = _control;
    _control = null;
    await control?.close();
  }
}

class _FtpReply {
  const _FtpReply(this.code, this.message);

  final int code;
  final String message;
}

class _FtpControl {
  Socket? _socket;
  StreamSubscription<List<int>>? _subscription;
  final List<int> _buffer = <int>[];
  final List<String> _pendingLines = <String>[];
  final List<Completer<String>> _lineWaiters = <Completer<String>>[];
  Object? _terminalError;
  bool _done = false;
  String peerAddress = '';

  void attach(Socket socket) {
    _socket = socket;
    _subscription = socket.listen(
      _onData,
      onError: _onError,
      onDone: _onDone,
      cancelOnError: false,
    );
    peerAddress = socket.remoteAddress.address;
  }

  void _onData(List<int> bytes) {
    _buffer.addAll(bytes);
    while (true) {
      final newline = _buffer.indexOf(10);
      if (newline < 0) {
        break;
      }
      final lineBytes = _buffer.sublist(0, newline);
      _buffer.removeRange(0, newline + 1);
      if (lineBytes.isNotEmpty && lineBytes.last == 13) {
        lineBytes.removeLast();
      }
      final line = utf8.decode(lineBytes, allowMalformed: true);
      if (_lineWaiters.isNotEmpty) {
        _lineWaiters.removeAt(0).complete(line);
      } else {
        _pendingLines.add(line);
      }
    }
  }

  void _onError(Object error, StackTrace stackTrace) {
    _terminalError = RemoteStorageException(
      'Koneksi FTP bermasalah: {error}',
      <String, Object?>{'error': error},
    );
    _failWaiters(_terminalError!);
  }

  void _onDone() {
    _done = true;
    _failWaiters(
      const RemoteStorageException('Koneksi FTP ditutup server'),
    );
  }

  void _failWaiters(Object error) {
    for (final waiter in _lineWaiters) {
      if (!waiter.isCompleted) {
        waiter.completeError(error);
      }
    }
    _lineWaiters.clear();
  }

  Future<String> _readLine() {
    if (_pendingLines.isNotEmpty) {
      return Future<String>.value(_pendingLines.removeAt(0));
    }
    final terminal = _terminalError;
    if (terminal != null) {
      return Future<String>.error(terminal);
    }
    if (_done) {
      return Future<String>.error(
        const RemoteStorageException('Koneksi FTP ditutup server'),
      );
    }
    final completer = Completer<String>();
    _lineWaiters.add(completer);
    return completer.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        _lineWaiters.remove(completer);
        throw const RemoteStorageException('Server FTP tidak merespons');
      },
    );
  }

  Future<_FtpReply> readReply() async {
    final first = await _readLine();
    if (first.length < 3) {
      throw const RemoteStorageException(
        'Server FTP mengirim respons tidak valid',
      );
    }
    final code = int.tryParse(first.substring(0, 3));
    if (code == null || code < 100 || code > 599) {
      throw const RemoteStorageException(
        'Server FTP mengirim respons tidak valid',
      );
    }
    final lines = <String>[first];
    if (first.length > 3 && first[3] == '-') {
      while (true) {
        final next = await _readLine();
        lines.add(next);
        if (next.startsWith('$code ')) {
          break;
        }
      }
    }
    final message = lines.length == 1
        ? (first.length > 4 ? first.substring(4) : '')
        : lines.skip(1).join('\n');
    return _FtpReply(code, message);
  }

  Future<_FtpReply> command(String line, List<int> expected) async {
    await send(line);
    final reply = await readReply();
    if (!expected.contains(reply.code)) {
      throw RemoteStorageException(
        'Perintah FTP gagal ({code}): {message}',
        <String, Object?>{'code': reply.code, 'message': reply.message},
        reply.code,
      );
    }
    return reply;
  }

  Future<void> send(String line) async {
    if (line.contains('\n') || line.contains('\r')) {
      throw const RemoteStorageException('Perintah FTP tidak valid');
    }
    final socket = _socket;
    if (socket == null) {
      throw const RemoteStorageException('Koneksi FTP ditutup server');
    }
    socket.add(utf8.encode('$line\r\n'));
    await socket.flush();
  }

  Socket detachForUpgrade() {
    final socket = _socket!;
    _subscription?.pause();
    _subscription = null;
    _socket = null;
    _pendingLines.clear();
    _buffer.clear();
    return socket;
  }

  Future<void> close() async {
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      try {
        socket.add(utf8.encode('QUIT\r\n'));
        await socket.flush().timeout(const Duration(seconds: 1));
      } catch (_) {
        // Abaikan.
      }
      try {
        await _subscription?.cancel();
      } catch (_) {
        // Abaikan.
      }
      socket.destroy();
    }
    _subscription = null;
  }
}

/// Parse respons MLSD (`type=file;size=123; nama`).
List<RemoteEntry> parseMlsdListing(String directory, String raw) {
  final entries = <RemoteEntry>[];
  for (final line in const LineSplitter().convert(raw)) {
    final trimmed = line.trimRight();
    if (trimmed.trim().isEmpty) {
      continue;
    }
    final space = trimmed.indexOf(' ');
    if (space <= 0) {
      continue;
    }
    final facts = <String, String>{};
    for (final fact in trimmed.substring(0, space).split(';')) {
      final eq = fact.indexOf('=');
      if (eq <= 0) {
        continue;
      }
      facts[fact.substring(0, eq).toLowerCase()] = fact.substring(eq + 1);
    }
    var name = trimmed.substring(space + 1);
    if (name.startsWith(' ')) {
      name = name.trimLeft();
    }
    final type = (facts['type'] ?? '').toLowerCase();
    if (name.isEmpty || name == '.' || name == '..') {
      continue;
    }
    if (type == 'cdir' || type == 'pdir') {
      continue;
    }
    if (name.contains('/') || name.contains('\u0000')) {
      continue;
    }
    final isDirectory = type.startsWith('dir');
    final size = isDirectory ? null : int.tryParse(facts['size'] ?? '');
    final modified = parseFtpTimestamp(facts['modify']);
    entries.add(
      RemoteEntry(
        name: name,
        path: joinRemotePath(directory, name),
        isDirectory: isDirectory,
        size: size,
        modified: modified,
      ),
    );
  }
  return entries;
}

/// Parse timestamp `YYYYMMDDHHMMSS[.sss]` dari MLSD (UTC).
DateTime? parseFtpTimestamp(String? raw) {
  if (raw == null) {
    return null;
  }
  final digits = raw.split('.').first.trim();
  if (digits.length < 14) {
    return null;
  }
  final year = int.tryParse(digits.substring(0, 4));
  final month = int.tryParse(digits.substring(4, 6));
  final day = int.tryParse(digits.substring(6, 8));
  final hour = int.tryParse(digits.substring(8, 10));
  final minute = int.tryParse(digits.substring(10, 12));
  final second = int.tryParse(digits.substring(12, 14));
  if (year == null ||
      month == null ||
      day == null ||
      hour == null ||
      minute == null ||
      second == null) {
    return null;
  }
  try {
    return DateTime.utc(year, month, day, hour, minute, second);
  } on ArgumentError {
    return null;
  }
}

/// Parse respons LIST gaya Unix atau DOS.
List<RemoteEntry> parseListListing(String directory, String raw) {
  final entries = <RemoteEntry>[];
  final unix = RegExp(
    r'^([\-dl])[rwxStTs-]{9}[+@.]?\s+\d+\s+\S+\s+\S+\s+(\d+)\s+'
    r'([A-Za-z]{3}\s+\d+\s+[\d:]+)\s+(.+)$',
  );
  final dos = RegExp(
    r'^(\d{2}-\d{2}-\d{2,4})\s+(\d{2}:\d{2}\s*[APap][Mm])?\s*(<DIR>|\d+)\s+(.+)$',
  );
  for (final line in const LineSplitter().convert(raw)) {
    final trimmed = line.trimRight();
    if (trimmed.trim().isEmpty) {
      continue;
    }
    final match = unix.firstMatch(trimmed);
    if (match != null) {
      final type = match.group(1)!;
      var name = match.group(4)!;
      if (type == 'l') {
        final arrow = name.indexOf(' -> ');
        if (arrow >= 0) {
          name = name.substring(0, arrow);
        }
      }
      name = name.trim();
      if (!_isSafeListingName(name)) {
        continue;
      }
      entries.add(
        RemoteEntry(
          name: name,
          path: joinRemotePath(directory, name),
          isDirectory: type == 'd',
          size: type == 'd' ? null : int.tryParse(match.group(2)!),
        ),
      );
      continue;
    }
    final dosMatch = dos.firstMatch(trimmed);
    if (dosMatch != null) {
      final rawSize = dosMatch.group(3)!;
      final isDirectory = rawSize.toUpperCase() == '<DIR>';
      final name = dosMatch.group(4)!.trim();
      if (!_isSafeListingName(name)) {
        continue;
      }
      entries.add(
        RemoteEntry(
          name: name,
          path: joinRemotePath(directory, name),
          isDirectory: isDirectory,
          size: isDirectory ? null : int.tryParse(rawSize),
        ),
      );
    }
  }
  return entries;
}

bool _isSafeListingName(String name) {
  return name.isNotEmpty &&
      name != '.' &&
      name != '..' &&
      !name.contains('/') &&
      !name.contains('\u0000') &&
      !name.contains('\n') &&
      !name.contains('\r');
}

/// Klien WebDAV/WebDAV HTTPS dengan Basic auth.
class WebDavRemoteStorageClient implements RemoteStorageClient {
  WebDavRemoteStorageClient(
    this.profile, {
    this.connectTimeout = const Duration(seconds: 15),
  });

  final RemoteStorageProfile profile;
  final Duration connectTimeout;
  HttpClient? _client;
  bool _closed = false;

  Future<void> connect() async {
    final client = HttpClient()
      ..connectionTimeout = connectTimeout
      ..userAgent = '$kAppName/$kAppVersion'
      ..badCertificateCallback = (certificate, hostname, port) {
        return profile.allowSelfSigned;
      };
    _client = client;
    // Lakukan PROPFIND ringan ke folder awal agar kesalahan host/auth langsung
    // terlihat saat pengguna memilih profil.
    try {
      await _propfind('/', depth: '0');
    } catch (_) {
      client.close(force: true);
      _client = null;
      rethrow;
    }
  }

  HttpClient _requireClient() {
    final client = _client;
    if (_closed || client == null) {
      throw const RemoteStorageException('Koneksi WebDAV sudah ditutup');
    }
    return client;
  }

  Uri _uri(String path, {bool collection = false}) {
    final uri = buildRemoteWebDavUri(profile, _safeRemotePath(path));
    if (!collection) {
      return uri;
    }
    if (uri.path.endsWith('/')) {
      return uri;
    }
    return uri.replace(path: '${uri.path}/');
  }

  void _addAuth(HttpClientRequest request) {
    final username = profile.username.trim();
    if (username.isEmpty) {
      return;
    }
    final token = base64Encode(
      utf8.encode('$username:${profile.password}'),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Basic $token');
  }

  Future<_DavResponse> _send(
    String method,
    String path, {
    Map<String, String> headers = const <String, String>{},
    List<int>? body,
    int maxBytes = kRemoteStorageMaxListingBytes,
    bool collection = false,
  }) async {
    final client = _requireClient();
    HttpClientRequest request;
    try {
      request =
          await client.openUrl(method, _uri(path, collection: collection));
    } on TimeoutException {
      throw RemoteStorageException(
        'Timeout saat menghubungi {host}:{port}',
        <String, Object?>{
          'host': normalizeRemoteStorageHost(profile.host),
          'port': profile.effectivePort,
        },
      );
    } on SocketException catch (error) {
      throw RemoteStorageException(
        'Tidak dapat terhubung ke {host}:{port}: {error}',
        <String, Object?>{
          'host': normalizeRemoteStorageHost(profile.host),
          'port': profile.effectivePort,
          'error': error.message,
        },
      );
    }
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    _addAuth(request);
    headers.forEach(request.headers.set);
    if (body != null) {
      request.contentLength = body.length;
      request.add(body);
    } else if (method == 'PUT') {
      request.contentLength = 0;
    }
    HttpClientResponse response;
    try {
      response = await request.close().timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const RemoteStorageException('Server WebDAV tidak merespons');
    }
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        builder.add(chunk);
        if (builder.length > maxBytes) {
          throw RemoteStorageException(
            'Ukuran file melebihi batas {limit}',
            <String, Object?>{'limit': maxBytes},
          );
        }
      }
    } on TimeoutException {
      throw const RemoteStorageException('Server WebDAV tidak merespons');
    }
    return _DavResponse(
      response.statusCode,
      response.reasonPhrase,
      response.headers,
      builder.takeBytes(),
    );
  }

  void _ensureStatus(_DavResponse response, List<int> expected) {
    if (expected.contains(response.status)) {
      return;
    }
    throw RemoteStorageException(
      'WebDAV gagal ({status} {reason})',
      <String, Object?>{
        'status': response.status,
        'reason': response.reason,
      },
      response.status,
    );
  }

  Future<Uint8List> _propfind(String path, {String depth = '1'}) async {
    const body = '<?xml version="1.0" encoding="utf-8"?>'
        '<d:propfind xmlns:d="DAV:"><d:prop>'
        '<d:resourcetype/><d:getcontentlength/><d:getlastmodified/>'
        '</d:prop></d:propfind>';
    final response = await _send(
      'PROPFIND',
      path,
      headers: <String, String>{
        'Depth': depth,
        'Content-Type': 'application/xml; charset=utf-8',
      },
      body: utf8.encode(body),
      collection: true,
    );
    _ensureStatus(response, <int>[200, 207]);
    return response.body;
  }

  @override
  Future<List<RemoteEntry>> list(String path) async {
    final normalized = _safeRemotePath(path);
    final bytes = await _propfind(normalized, depth: '1');
    final xml = utf8.decode(bytes, allowMalformed: true);
    return parseWebDavMultistatus(profile, normalized, xml);
  }

  @override
  Future<Uint8List> download(
    String path, {
    int maxBytes = kRemoteStorageMaxFileBytes,
  }) async {
    final response = await _send('GET', path, maxBytes: maxBytes);
    _ensureStatus(response, <int>[200]);
    return response.body;
  }

  @override
  Future<void> upload(String path, List<int> bytes) async {
    if (bytes.length > kRemoteStorageMaxFileBytes) {
      throw RemoteStorageException(
        'Ukuran file melebihi batas {limit}',
        <String, Object?>{'limit': kRemoteStorageMaxFileBytes},
      );
    }
    final response = await _send(
      'PUT',
      path,
      headers: <String, String>{
        'Content-Type': 'application/octet-stream',
      },
      body: bytes,
      maxBytes: 1024 * 1024,
    );
    _ensureStatus(response, <int>[200, 201, 204]);
  }

  @override
  Future<void> createDirectory(String path) async {
    final response = await _send('MKCOL', path, collection: true);
    _ensureStatus(response, <int>[200, 201, 204]);
  }

  @override
  Future<void> delete(String path, {required bool isDirectory}) async {
    final response = await _send(
      'DELETE',
      path,
      collection: isDirectory,
    );
    _ensureStatus(response, <int>[200, 202, 204, 207]);
  }

  @override
  Future<void> rename(
    String from,
    String to, {
    bool isDirectory = false,
  }) async {
    final destination = _uri(to, collection: isDirectory);
    final response = await _send(
      'MOVE',
      from,
      headers: <String, String>{
        'Destination': destination.toString(),
        'Overwrite': 'F',
      },
      collection: isDirectory,
    );
    _ensureStatus(response, <int>[201, 204]);
  }

  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    _client?.close(force: true);
    _client = null;
  }
}

class _DavResponse {
  const _DavResponse(this.status, this.reason, this.headers, this.body);

  final int status;
  final String reason;
  final HttpHeaders headers;
  final Uint8List body;
}

/// Parse XML multistatus WebDAV tanpa paket XML tambahan.
///
/// Cukup toleran terhadap prefix namespace (`D:`, `d:`, atau tanpa prefix) dan
/// mengabaikan entri direktori saat ini.
List<RemoteEntry> parseWebDavMultistatus(
  RemoteStorageProfile profile,
  String directory,
  String xml,
) {
  final normalizedDir = _safeRemotePath(directory);
  final responsePattern = RegExp(
    r'<(?:\w+:)?response\b[^>]*>(.*?)</(?:\w+:)?response>',
    caseSensitive: false,
    dotAll: true,
  );
  final entries = <RemoteEntry>[];
  final seen = <String>{};
  for (final match in responsePattern.allMatches(xml)) {
    final block = match.group(1) ?? '';
    final hrefMatch = RegExp(
      r'<(?:\w+:)?href\b[^>]*>(.*?)</(?:\w+:)?href>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(block);
    if (hrefMatch == null) {
      continue;
    }
    final href = _decodeXmlText(hrefMatch.group(1) ?? '').trim();
    if (href.isEmpty) {
      continue;
    }
    final remotePath = webDavHrefToRemotePath(profile, href);
    if (remotePath == normalizedDir) {
      continue;
    }
    if (remoteParentPath(remotePath) != normalizedDir) {
      continue;
    }
    final name = remoteBaseName(remotePath);
    if (!_isSafeListingName(name) || !seen.add(remotePath)) {
      continue;
    }
    final collection = RegExp(
      r'<(?:\w+:)?collection\b[^>]*/?>',
      caseSensitive: false,
    ).hasMatch(block);
    final lengthMatch = RegExp(
      r'<(?:\w+:)?getcontentlength\b[^>]*>(.*?)</(?:\w+:)?getcontentlength>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(block);
    final modifiedMatch = RegExp(
      r'<(?:\w+:)?getlastmodified\b[^>]*>(.*?)</(?:\w+:)?getlastmodified>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(block);
    DateTime? modified;
    if (modifiedMatch != null) {
      try {
        modified = HttpDate.parse(
          _decodeXmlText(modifiedMatch.group(1) ?? '').trim(),
        );
      } on FormatException {
        modified = null;
      }
    }
    entries.add(
      RemoteEntry(
        name: name,
        path: remotePath,
        isDirectory: collection,
        size: collection
            ? null
            : int.tryParse(
                _decodeXmlText(lengthMatch?.group(1) ?? '').trim(),
              ),
        modified: modified,
      ),
    );
  }
  return entries;
}

String _decodeXmlText(String raw) {
  final buffer = StringBuffer();
  final entity = RegExp(r'&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos);');
  var index = 0;
  for (final match in entity.allMatches(raw)) {
    buffer.write(raw.substring(index, match.start));
    final name = match.group(1)!;
    switch (name) {
      case 'amp':
        buffer.write('&');
        break;
      case 'lt':
        buffer.write('<');
        break;
      case 'gt':
        buffer.write('>');
        break;
      case 'quot':
        buffer.write('"');
        break;
      case 'apos':
        buffer.write("'");
        break;
      default:
        final code = name.startsWith('#x')
            ? int.tryParse(name.substring(2), radix: 16)
            : int.tryParse(name.substring(1));
        if (code != null && code > 0 && code <= 0x10FFFF) {
          buffer.write(String.fromCharCode(code));
        } else {
          buffer.write(match.group(0));
        }
    }
    index = match.end;
  }
  buffer.write(raw.substring(index));
  return buffer.toString();
}
