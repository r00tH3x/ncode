/// Model bersama untuk klien FTP/FTPS dan WebDAV.
///
/// Murni Dart supaya mudah dites dan tidak bergantung pada Flutter.
library;

import 'dart:convert';

/// Protokol koneksi penyimpanan remote.
enum RemoteStorageKind {
  ftp,
  ftps,
  webdav,
  webdavs;

  String get id {
    switch (this) {
      case RemoteStorageKind.ftp:
        return 'ftp';
      case RemoteStorageKind.ftps:
        return 'ftps';
      case RemoteStorageKind.webdav:
        return 'webdav';
      case RemoteStorageKind.webdavs:
        return 'webdavs';
    }
  }

  String get label {
    switch (this) {
      case RemoteStorageKind.ftp:
        return 'FTP';
      case RemoteStorageKind.ftps:
        return 'FTPS';
      case RemoteStorageKind.webdav:
        return 'WebDAV';
      case RemoteStorageKind.webdavs:
        return 'WebDAV HTTPS';
    }
  }

  bool get isFtp =>
      this == RemoteStorageKind.ftp || this == RemoteStorageKind.ftps;

  bool get isWebDav =>
      this == RemoteStorageKind.webdav || this == RemoteStorageKind.webdavs;

  bool get usesTls =>
      this == RemoteStorageKind.ftps || this == RemoteStorageKind.webdavs;

  int get defaultPort {
    switch (this) {
      case RemoteStorageKind.ftp:
      case RemoteStorageKind.ftps:
        return 21;
      case RemoteStorageKind.webdav:
        return 80;
      case RemoteStorageKind.webdavs:
        return 443;
    }
  }

  static RemoteStorageKind fromId(Object? raw) {
    switch ('$raw'.trim().toLowerCase()) {
      case 'ftps':
        return RemoteStorageKind.ftps;
      case 'webdav':
        return RemoteStorageKind.webdav;
      case 'webdavs':
      case 'https':
        return RemoteStorageKind.webdavs;
      default:
        return RemoteStorageKind.ftp;
    }
  }
}

/// Satu item (file/folder) dari daftar direktori remote.
class RemoteEntry {
  const RemoteEntry({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.size,
    this.modified,
  });

  final String name;
  final String path;
  final bool isDirectory;
  final int? size;
  final DateTime? modified;
}

/// Error dari operasi penyimpanan remote dengan kunci terjemahan UI.
class RemoteStorageException implements Exception {
  const RemoteStorageException(
    this.message, [
    this.args = const <String, Object?>{},
    this.code,
  ]);

  final String message;
  final Map<String, Object?> args;

  /// Kode status protokol (FTP/HTTP) bila error berasal dari server.
  final int? code;

  String get formatted {
    var result = message;
    for (final entry in args.entries) {
      result = result.replaceAll('{${entry.key}}', '${entry.value}');
    }
    return result;
  }

  @override
  String toString() => formatted;
}

/// Profil koneksi FTP/FTPS/WebDAV yang disimpan lokal di perangkat.
class RemoteStorageProfile {
  const RemoteStorageProfile({
    required this.id,
    required this.name,
    required this.kind,
    required this.host,
    this.port = 0,
    this.basePath = '/',
    this.username = '',
    this.password = '',
    this.rememberPassword = true,
    this.allowSelfSigned = false,
    this.lastUsed = 0,
  });

  final String id;
  final String name;
  final RemoteStorageKind kind;
  final String host;

  /// 0 berarti pakai port bawaan protokol.
  final int port;

  /// Folder awal remote (WebDAV juga memakai ini sebagai prefix URL).
  final String basePath;
  final String username;
  final String password;
  final bool rememberPassword;
  final bool allowSelfSigned;

  /// Waktu pakai terakhir (microsecondsSinceEpoch), 0 kalau belum pernah.
  final int lastUsed;

  int get effectivePort => port > 0 ? port : kind.defaultPort;

  String get normalizedBasePath => normalizeRemotePath(basePath);

  String get target {
    final portSuffix = port > 0 ? ':$port' : '';
    return '${kind.label} · $host$portSuffix${normalizedBasePath == '/' ? '' : normalizedBasePath}';
  }

  bool get hasSavedPassword => password.isNotEmpty;

  RemoteStorageProfile copyWith({
    String? name,
    RemoteStorageKind? kind,
    String? host,
    int? port,
    String? basePath,
    String? username,
    String? password,
    bool? rememberPassword,
    bool? allowSelfSigned,
    int? lastUsed,
  }) {
    return RemoteStorageProfile(
      id: id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      host: host ?? this.host,
      port: port ?? this.port,
      basePath: basePath ?? this.basePath,
      username: username ?? this.username,
      password: password ?? this.password,
      rememberPassword: rememberPassword ?? this.rememberPassword,
      allowSelfSigned: allowSelfSigned ?? this.allowSelfSigned,
      lastUsed: lastUsed ?? this.lastUsed,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'kind': kind.id,
        'host': host,
        'port': port,
        'basePath': basePath,
        'username': username,
        'password': password,
        'rememberPassword': rememberPassword,
        'allowSelfSigned': allowSelfSigned,
        'lastUsed': lastUsed,
      };

  static RemoteStorageProfile fromJson(Map<String, Object?> json) {
    final rawPort = _asInt(json['port']);
    return RemoteStorageProfile(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      kind: RemoteStorageKind.fromId(json['kind']),
      host: '${json['host'] ?? ''}',
      port: rawPort >= 1 && rawPort <= 65535 ? rawPort : 0,
      basePath: normalizeRemotePath('${json['basePath'] ?? '/'}'),
      username: '${json['username'] ?? ''}',
      password: '${json['password'] ?? ''}',
      rememberPassword: json['rememberPassword'] != false,
      allowSelfSigned: json['allowSelfSigned'] == true,
      lastUsed: _asInt(json['lastUsed']),
    );
  }
}

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse('$value') ?? 0;
}

/// ID profil baru dari waktu sekarang.
String newRemoteStorageProfileId(DateTime now) =>
    'remote-${now.microsecondsSinceEpoch}';

/// Port valid dari teks; null kalau di luar 1–65535 dan bukan kosong.
int? parseRemoteStoragePort(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return 0;
  }
  final value = int.tryParse(trimmed);
  if (value == null || value < 1 || value > 65535) {
    return null;
  }
  return value;
}

/// Host tanpa spasi, skema, atau path.
String normalizeRemoteStorageHost(String raw) {
  var host = raw.trim();
  final scheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').firstMatch(host);
  if (scheme != null) {
    host = host.substring(scheme.end);
  }
  final slash = host.indexOf('/');
  if (slash >= 0) {
    host = host.substring(0, slash);
  }
  while (host.endsWith('/')) {
    host = host.substring(0, host.length - 1);
  }
  return host.trim();
}

/// Path remote absolut yang sudah dinormalisasi (`/` atau `/a/b`).
String normalizeRemotePath(String raw) {
  final replaced = raw.trim().replaceAll('\\', '/');
  final output = <String>[];
  for (final part in replaced.split('/')) {
    if (part.isEmpty || part == '.') {
      continue;
    }
    if (part == '..') {
      if (output.isNotEmpty) {
        output.removeLast();
      }
      continue;
    }
    output.add(part);
  }
  return output.isEmpty ? '/' : '/${output.join('/')}';
}

/// Gabungkan nama item ke folder remote; menolak nama yang tidak aman.
String joinRemotePath(String directory, String name) {
  final error = validateRemoteEntryName(name);
  if (error != null) {
    throw RemoteStorageException(error);
  }
  final dir = normalizeRemotePath(directory);
  return dir == '/' ? '/$name' : '$dir/$name';
}

/// Validasi nama file/folder remote. Mengembalikan kunci error atau null.
String? validateRemoteEntryName(String name) {
  if (name.trim().isEmpty) {
    return 'Nama tidak boleh kosong';
  }
  if (name == '.' || name == '..') {
    return 'Nama tidak valid';
  }
  if (name.contains('/') || name.contains('\\')) {
    return 'Nama tidak boleh mengandung / atau \\';
  }
  if (name.contains('\n') || name.contains('\r') || name.contains('\x00')) {
    return 'Nama tidak valid';
  }
  return null;
}

/// Path induk dari path remote; `/a` menjadi `/`.
String remoteParentPath(String path) {
  final normalized = normalizeRemotePath(path);
  if (normalized == '/') {
    return '/';
  }
  final index = normalized.lastIndexOf('/');
  if (index <= 0) {
    return '/';
  }
  return normalized.substring(0, index);
}

/// Nama file terakhir dari path remote.
String remoteBaseName(String path) {
  final normalized = normalizeRemotePath(path);
  if (normalized == '/') {
    return '/';
  }
  return normalized.substring(normalized.lastIndexOf('/') + 1);
}

String encodeRemoteStorageProfiles(List<RemoteStorageProfile> profiles) {
  return jsonEncode(<Object?>[
    for (final profile in profiles) profile.toJson(),
  ]);
}

/// Membaca profil dengan toleran; entri rusak dilewati.
List<RemoteStorageProfile> decodeRemoteStorageProfiles(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return <RemoteStorageProfile>[];
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return <RemoteStorageProfile>[];
  }
  if (decoded is! List) {
    return <RemoteStorageProfile>[];
  }
  final profiles = <RemoteStorageProfile>[];
  final ids = <String>{};
  for (final item in decoded) {
    if (item is! Map) {
      continue;
    }
    final profile =
        RemoteStorageProfile.fromJson(Map<String, Object?>.from(item));
    if (profile.host.trim().isEmpty) {
      continue;
    }
    var id = profile.id;
    if (id.isEmpty || ids.contains(id)) {
      id = 'remote-${profiles.length + 1}-${profile.host}';
      while (ids.contains(id)) {
        id = '$id-x';
      }
    }
    ids.add(id);
    profiles.add(
      profile.copyWith(
        name: profile.name.trim().isEmpty ? profile.target : profile.name,
      ),
    );
  }
  return profiles;
}

/// URI WebDAV lengkap dari profil + path remote.
Uri buildRemoteWebDavUri(RemoteStorageProfile profile, String remotePath) {
  final basePath = profile.normalizedBasePath;
  final path = normalizeRemotePath(remotePath);
  final combined =
      basePath == '/' ? path : (path == '/' ? basePath : '$basePath$path');
  final scheme = profile.kind == RemoteStorageKind.webdavs ? 'https' : 'http';
  final host = normalizeRemoteStorageHost(profile.host);
  final explicitPort = profile.port > 0 ? profile.port : null;
  return Uri(
    scheme: scheme,
    host: host,
    port: explicitPort,
    path: combined,
  );
}

/// Ambil path remote relatif dari href WebDAV (yang bisa absolut/ter-encode).
String webDavHrefToRemotePath(RemoteStorageProfile profile, String href) {
  final parsed = Uri.tryParse(href.trim());
  if (parsed == null) {
    return '/';
  }
  final decodedSegments = parsed.pathSegments
      .map((segment) => segment.trim())
      .where((segment) => segment.isNotEmpty)
      .toList(growable: false);
  final hrefPath = normalizeRemotePath('/${decodedSegments.join('/')}');
  final basePath = profile.normalizedBasePath;
  if (basePath == '/') {
    return hrefPath;
  }
  if (hrefPath == basePath) {
    return '/';
  }
  if (hrefPath.startsWith('$basePath/')) {
    return normalizeRemotePath(hrefPath.substring(basePath.length));
  }
  return hrefPath;
}
