import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/remote_file.dart';
import '../core/sftp_path.dart';
import '../core/ssh_profile.dart';
import 'ssh_service.dart';

/// Koneksi SSH/SFTP yang tetap hidup walau layar sesi sudah ditutup.
class RemoteConnection {
  RemoteConnection({
    required this.profile,
    required this.client,
    required this.sftp,
  });

  final SshProfile profile;
  final SSHClient client;
  final SftpClient sftp;

  bool get isAlive => !client.isClosed;
}

/// Error yang pesannya aman ditampilkan langsung ke pengguna.
class RemoteEditException implements Exception {
  const RemoteEditException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _UploadTask {
  String? pending;
  bool running = false;
  Completer<bool>? idle;
}

/// Mengelola koneksi SSH yang dipakai editor dan menyimpan file remote.
///
/// File remote dicerminkan ke folder support aplikasi:
/// `<support>/remote_edit/<profileId>/<path remote>`. Path cermin itu yang
/// dibuka oleh [EditorSession]; setiap kali disimpan, isinya diunggah kembali
/// lewat SFTP.
class RemoteEditService extends ChangeNotifier {
  RemoteEditService({SshService? profiles}) : _profiles = profiles;

  /// Batas aman supaya editor HP tidak kehabisan memori saat membuka file
  /// remote. Transfer SFTP manual tetap bisa sampai 64 MB.
  static const int maxEditBytes = 2 * 1024 * 1024;

  final SshService? _profiles;
  final Map<String, RemoteConnection> _connections =
      <String, RemoteConnection>{};
  final Map<String, String> _errors = <String, String>{};
  final Map<String, _UploadTask> _uploads = <String, _UploadTask>{};

  String? _root;
  int _activeUploads = 0;

  String? get rootPath => _root;

  bool get isUploading => _activeUploads > 0;

  /// Folder cache siap dipakai. [initialize] harus dipanggil saat startup.
  Future<void> initialize() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/remote_edit');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    _root = directory.path;
  }

  RemoteConnection? connectionFor(String profileId) {
    final connection = _connections[profileId];
    if (connection == null) {
      return null;
    }
    if (!connection.isAlive) {
      _connections.remove(profileId);
      connection.sftp.close();
      connection.client.close();
      return null;
    }
    return connection;
  }

  bool isConnected(String profileId) => connectionFor(profileId) != null;

  /// Menyimpan koneksi yang baru terautentikasi supaya bisa dipakai editor.
  void adopt(SshProfile profile, SSHClient client, SftpClient sftp) {
    final previous = _connections[profile.id];
    if (previous != null) {
      if (previous.client != client) {
        previous.sftp.close();
        previous.client.close();
      } else if (previous.sftp != sftp) {
        previous.sftp.close();
      }
    }
    _connections[profile.id] = RemoteConnection(
      profile: profile,
      client: client,
      sftp: sftp,
    );
    _errors.remove(profile.id);
    notifyListeners();
  }

  void closeConnection(String profileId) {
    final connection = _connections.remove(profileId);
    if (connection == null) {
      return;
    }
    connection.sftp.close();
    connection.client.close();
    _errors.remove(profileId);
    notifyListeners();
  }

  void closeAll() {
    for (final connection in _connections.values) {
      connection.sftp.close();
      connection.client.close();
    }
    _connections.clear();
    _errors.clear();
    notifyListeners();
  }

  String? localPathFor(RemoteFileRef ref) {
    final root = _root;
    if (root == null) {
      return null;
    }
    return remoteMirrorPath(root, ref.profileId, ref.remotePath);
  }

  bool isRemoteLocalPath(String path) => refForLocalPath(path) != null;

  /// Mengenali file cermin remote dari path-nya, dipakai saat tab dipulihkan.
  RemoteFileRef? refForLocalPath(String path) {
    final root = _root;
    if (root == null) {
      return null;
    }
    final parsed = parseRemoteMirrorPath(root, path);
    if (parsed == null) {
      return null;
    }
    final profile = _profiles?.profileById(parsed.profileId);
    return RemoteFileRef(
      profileId: parsed.profileId,
      remotePath: parsed.remotePath,
      host: profile?.host ?? '',
      username: profile?.username ?? '',
      port: profile?.port ?? 22,
      profileName: profile?.name ?? '',
    );
  }

  /// Menyimpan salinan lokal file remote (dipakai saat file dibuka).
  Future<String> writeMirror(RemoteFileRef ref, Uint8List bytes) async {
    final path = localPathFor(ref);
    if (path == null) {
      throw const RemoteEditException(
        'Folder cache file remote belum siap.',
      );
    }
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return path;
  }

  /// Membaca file remote untuk dibuka di editor.
  Future<Uint8List> readFile(RemoteFileRef ref) async {
    final connection = connectionFor(ref.profileId);
    if (connection == null) {
      throw const RemoteEditException(
        'Koneksi SSH tidak aktif. Buka SSH / SFTP untuk menyambung lagi.',
      );
    }
    final path = normalizeSftpPath(ref.remotePath);
    final attrs = await connection.sftp.stat(path);
    final size = attrs.size ?? 0;
    if (size > maxEditBytes) {
      throw const RemoteEditException(
        'File terlalu besar untuk diedit langsung (maksimal 2 MB).',
      );
    }
    final file = await connection.sftp.open(path);
    try {
      final bytes = await file.readBytes();
      if (bytes.length > maxEditBytes) {
        throw const RemoteEditException(
          'File terlalu besar untuk diedit langsung (maksimal 2 MB).',
        );
      }
      return bytes;
    } finally {
      await file.close();
    }
  }

  /// Mengunggah isi editor ke server. Permintaan yang datang saat unggahan
  /// sebelumnya masih berjalan digabung supaya hanya isi terbaru yang dikirim.
  /// Mengembalikan `false` kalau gagal; detailnya ada di [errorFor].
  Future<bool> saveFile(RemoteFileRef ref, String text) async {
    final connection = connectionFor(ref.profileId);
    if (connection == null) {
      _setError(
        ref.profileId,
        'Koneksi SSH tidak aktif. Buka SSH / SFTP untuk menyambung lagi.',
      );
      return false;
    }

    final key = '${ref.profileId}:${normalizeSftpPath(ref.remotePath)}';
    final task = _uploads.putIfAbsent(key, _UploadTask.new);
    task.pending = text;
    if (task.running) {
      // Unggahan yang sedang berjalan akan mengambil isi terbaru setelah
      // selesai; pemanggil ikut menunggu hasil akhirnya.
      final idle = task.idle;
      if (idle != null) {
        return await idle.future;
      }
      return true;
    }
    task.running = true;
    final idle = task.idle = Completer<bool>();
    _activeUploads++;
    _errors.remove(ref.profileId);
    notifyListeners();

    var ok = true;
    try {
      while (task.pending != null) {
        final current = task.pending!;
        task.pending = null;
        await _uploadText(connection, ref, current);
      }
    } catch (error) {
      ok = false;
      task.pending = null;
      _setError(
        ref.profileId,
        'Gagal menyimpan ke server: ${_describe(error)}',
      );
    } finally {
      task.running = false;
      task.idle = null;
      _activeUploads--;
      if (task.pending == null) {
        _uploads.remove(key);
      }
      idle.complete(ok);
      notifyListeners();
    }
    return ok;
  }

  Future<void> _uploadText(
    RemoteConnection connection,
    RemoteFileRef ref,
    String text,
  ) async {
    final path = normalizeSftpPath(ref.remotePath);
    final file = await connection.sftp.open(
      path,
      mode: SftpFileOpenMode.write |
          SftpFileOpenMode.create |
          SftpFileOpenMode.truncate,
    );
    try {
      await file.writeBytes(Uint8List.fromList(utf8.encode(text)));
    } finally {
      await file.close();
    }
  }

  /// Error terakhir untuk profil ini, atau `null` kalau unggahan terakhir
  /// berhasil / belum ada percobaan.
  String? errorFor(String profileId) => _errors[profileId];

  bool isUploadingFor(String profileId) {
    final prefix = '$profileId:';
    return _uploads.keys.any(
      (key) => key.startsWith(prefix) && _uploads[key]!.running,
    );
  }

  void clearError(String profileId) {
    if (_errors.remove(profileId) != null) {
      notifyListeners();
    }
  }

  void _setError(String profileId, String message) {
    _errors[profileId] = message;
    notifyListeners();
  }

  String _describe(Object error) {
    if (error is RemoteEditException) {
      return error.message;
    }
    return error.toString();
  }

  @override
  void dispose() {
    closeAll();
    super.dispose();
  }
}
