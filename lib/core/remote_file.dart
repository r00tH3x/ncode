import 'sftp_path.dart';

/// Referensi ke satu file remote yang sedang dibuka di editor.
///
/// File remote disalin dulu ke folder cache aplikasi; [profileId] dan
/// [remotePath] dipakai untuk mengunggah kembali setiap kali file disimpan.
class RemoteFileRef {
  const RemoteFileRef({
    required this.profileId,
    required this.remotePath,
    this.host = '',
    this.username = '',
    this.port = 22,
    this.profileName = '',
  });

  final String profileId;
  final String remotePath;
  final String host;
  final String username;
  final int port;
  final String profileName;

  /// `pengguna@host:port`, atau path remote saja kalau profilnya sudah hilang.
  String get target {
    if (host.isEmpty) {
      return remotePath;
    }
    final user = username.isEmpty ? '' : '$username@';
    return '$user$host:$port';
  }

  /// Label pendek untuk tooltip dan dialog.
  String get label {
    if (profileName.isNotEmpty) {
      return profileName;
    }
    if (host.isNotEmpty) {
      return host;
    }
    return remotePath;
  }

  RemoteFileRef copyWith({
    String? profileId,
    String? remotePath,
    String? host,
    String? username,
    int? port,
    String? profileName,
  }) {
    return RemoteFileRef(
      profileId: profileId ?? this.profileId,
      remotePath: remotePath ?? this.remotePath,
      host: host ?? this.host,
      username: username ?? this.username,
      port: port ?? this.port,
      profileName: profileName ?? this.profileName,
    );
  }

  @override
  String toString() => 'RemoteFileRef($profileId, $remotePath)';
}

/// Folder cache untuk file remote di dalam folder support aplikasi.
String remoteMirrorPath(String root, String profileId, String remotePath) {
  final base = root.endsWith('/') ? root.substring(0, root.length - 1) : root;
  return '$base/$profileId${normalizeSftpPath(remotePath)}';
}

/// Memecah path cache kembali menjadi pasangan profil + path remote.
///
/// Mengembalikan `null` kalau [localPath] bukan bagian dari [root] atau
/// strukturnya tidak valid.
({String profileId, String remotePath})? parseRemoteMirrorPath(
  String root,
  String localPath,
) {
  final base = root.endsWith('/') ? root.substring(0, root.length - 1) : root;
  if (base.isEmpty || !localPath.startsWith('$base/')) {
    return null;
  }
  final relative = localPath.substring(base.length + 1);
  final slash = relative.indexOf('/');
  if (slash <= 0 || slash == relative.length - 1) {
    return null;
  }
  final profileId = relative.substring(0, slash);
  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(profileId)) {
    return null;
  }
  final remotePath = normalizeSftpPath(relative.substring(slash));
  if (isSftpRoot(remotePath)) {
    return null;
  }
  return (profileId: profileId, remotePath: remotePath);
}

/// Cap waktu + ukuran file remote terakhir yang diketahui sinkron.
class RemoteFileStamp {
  const RemoteFileStamp({this.modifyTime, this.size});

  /// Detik sejak epoch menurut server, atau `null` kalau server tidak
  /// melaporkannya.
  final int? modifyTime;
  final int? size;

  Map<String, Object?> toJson() => <String, Object?>{
        'modifyTime': modifyTime,
        'size': size,
      };

  /// Mengembalikan `null` kalau data rusak atau tanpa `modifyTime`.
  static RemoteFileStamp? fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final modifyTime = raw['modifyTime'];
    if (modifyTime is! int) {
      return null;
    }
    final size = raw['size'];
    return RemoteFileStamp(
      modifyTime: modifyTime,
      size: size is int ? size : null,
    );
  }
}

/// Apakah file di server berubah dibanding cap waktu terakhir yang sinkron?
///
/// Perbandingan memakai `modifyTime` (resolusi detik) dan `size`. Kalau server
/// tidak melaporkan `modifyTime`, perubahan tidak bisa dideteksi dan dianggap
/// tidak berubah.
bool remoteFileStampChanged(
  RemoteFileStamp baseline,
  RemoteFileStamp current,
) {
  final currentTime = current.modifyTime;
  if (currentTime == null) {
    return false;
  }
  final baselineTime = baseline.modifyTime;
  if (baselineTime != null && currentTime != baselineTime) {
    return true;
  }
  final baselineSize = baseline.size;
  final currentSize = current.size;
  if (baselineSize != null &&
      currentSize != null &&
      baselineSize != currentSize) {
    return true;
  }
  return false;
}
