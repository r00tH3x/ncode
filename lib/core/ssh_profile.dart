/// Profil koneksi SSH/SFTP dan penyimpanan known-hosts.
///
/// Profil disimpan di preferensi privat aplikasi (bukan di file proyek) supaya
/// host, kunci, dan kata sandi tidak ikut ter-commit.
library;

import 'dart:convert';

enum SshAuthMethod {
  password,
  privateKey;

  String get id => this == SshAuthMethod.privateKey ? 'key' : 'password';

  String get label =>
      this == SshAuthMethod.privateKey ? 'Kunci privat' : 'Kata sandi';

  static SshAuthMethod fromId(Object? id) {
    return id == 'key' ? SshAuthMethod.privateKey : SshAuthMethod.password;
  }
}

class SshProfile {
  const SshProfile({
    required this.id,
    required this.name,
    required this.host,
    required this.username,
    this.port = 22,
    this.authMethod = SshAuthMethod.password,
    this.password = '',
    this.privateKey = '',
    this.passphrase = '',
    this.rememberPassword = true,
    this.lastUsed = 0,
  });

  final String id;
  final String name;
  final String host;
  final String username;
  final int port;
  final SshAuthMethod authMethod;
  final String password;
  final String privateKey;
  final String passphrase;
  final bool rememberPassword;

  /// Waktu pakai terakhir (microsecondsSinceEpoch), 0 kalau belum pernah.
  final int lastUsed;

  String get target => '$username@$host:$port';

  bool get hasSavedPassword => password.isNotEmpty;

  SshProfile copyWith({
    String? name,
    String? host,
    String? username,
    int? port,
    SshAuthMethod? authMethod,
    String? password,
    String? privateKey,
    String? passphrase,
    bool? rememberPassword,
    int? lastUsed,
  }) {
    return SshProfile(
      id: id,
      name: name ?? this.name,
      host: host ?? this.host,
      username: username ?? this.username,
      port: port ?? this.port,
      authMethod: authMethod ?? this.authMethod,
      password: password ?? this.password,
      privateKey: privateKey ?? this.privateKey,
      passphrase: passphrase ?? this.passphrase,
      rememberPassword: rememberPassword ?? this.rememberPassword,
      lastUsed: lastUsed ?? this.lastUsed,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'host': host,
        'username': username,
        'port': port,
        'auth': authMethod.id,
        'password': password,
        'privateKey': privateKey,
        'passphrase': passphrase,
        'rememberPassword': rememberPassword,
        'lastUsed': lastUsed,
      };

  static SshProfile fromJson(Map<String, Object?> json) {
    final port = _asInt(json['port']);
    return SshProfile(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      host: '${json['host'] ?? ''}',
      username: '${json['username'] ?? ''}',
      port: port >= 1 && port <= 65535 ? port : 22,
      authMethod: SshAuthMethod.fromId(json['auth']),
      password: '${json['password'] ?? ''}',
      privateKey: '${json['privateKey'] ?? ''}',
      passphrase: '${json['passphrase'] ?? ''}',
      rememberPassword: json['rememberPassword'] != false,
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

/// ID profil baru dari waktu sekarang (mudah dites dengan waktu tetap).
String newSshProfileId(DateTime now) => 'ssh-${now.microsecondsSinceEpoch}';

/// Port valid dari teks, atau null kalau di luar 1–65535.
int? parseSshPort(String raw) {
  final value = int.tryParse(raw.trim());
  if (value == null || value < 1 || value > 65535) {
    return null;
  }
  return value;
}

/// Host tanpa spasi dan tanpa skema `ssh://`.
String normalizeSshHost(String raw) {
  var host = raw.trim();
  if (host.toLowerCase().startsWith('ssh://')) {
    host = host.substring(6);
  }
  if (host.endsWith('/')) {
    host = host.substring(0, host.length - 1);
  }
  return host;
}

/// Kunci known-hosts: `host:port` dengan host huruf kecil.
String sshKnownHostKey(String host, int port) {
  final normalized = host.trim().toLowerCase();
  return '$normalized:$port';
}

String encodeSshProfiles(List<SshProfile> profiles) {
  return jsonEncode(<Object?>[
    for (final profile in profiles) profile.toJson(),
  ]);
}

/// Membaca profil dengan toleran: entri rusak dilewati, ID kosong dibuat unik.
List<SshProfile> decodeSshProfiles(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return <SshProfile>[];
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return <SshProfile>[];
  }
  if (decoded is! List) {
    return <SshProfile>[];
  }

  final profiles = <SshProfile>[];
  final ids = <String>{};
  for (final item in decoded) {
    if (item is! Map) {
      continue;
    }
    final profile = SshProfile.fromJson(Map<String, Object?>.from(item));
    if (profile.host.trim().isEmpty || profile.username.trim().isEmpty) {
      continue;
    }
    var id = profile.id;
    if (id.isEmpty || ids.contains(id)) {
      id = 'ssh-${profiles.length + 1}-${profile.host}';
      while (ids.contains(id)) {
        id = '$id-x';
      }
    }
    ids.add(id);
    profiles.add(
      SshProfile(
        id: id,
        name: profile.name.trim().isEmpty ? profile.target : profile.name,
        host: profile.host,
        username: profile.username,
        port: profile.port,
        authMethod: profile.authMethod,
        password: profile.password,
        privateKey: profile.privateKey,
        passphrase: profile.passphrase,
        rememberPassword: profile.rememberPassword,
        lastUsed: profile.lastUsed,
      ),
    );
  }
  return profiles;
}

Map<String, String> decodeSshKnownHosts(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return <String, String>{};
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return <String, String>{};
  }
  if (decoded is! Map) {
    return <String, String>{};
  }
  final result = <String, String>{};
  decoded.forEach((key, value) {
    final fingerprint = '$value'.trim();
    if (fingerprint.isNotEmpty) {
      result['$key'] = fingerprint;
    }
  });
  return result;
}

String encodeSshKnownHosts(Map<String, String> knownHosts) {
  return jsonEncode(knownHosts);
}

/// Ringkasan singkat kunci host untuk ditampilkan di dialog.
String describeSshFingerprint(String fingerprint) {
  if (fingerprint.startsWith('SHA256:')) {
    return fingerprint;
  }
  return 'SHA256:$fingerprint';
}
