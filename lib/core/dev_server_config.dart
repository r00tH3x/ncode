/// Konfigurasi dan profil Dynamic Dev Server Ncode.
///
/// File ini murni Dart (tanpa Flutter) supaya mudah dites dan dipakai ulang.
library;

import 'dart:convert';

/// Alamat tempat server mengikat socket.
enum DevServerBindMode { localhost, lan, custom }

/// Runtime yang menjalankan profil Dev Server.
///
/// [staticFiles] memakai server HTTP Dart bawaan Ncode. [node] menjalankan
/// aplikasi Node.js pengguna memakai runtime Node.js Mobile tertanam.
enum DevServerRuntime { staticFiles, node }

/// Satu aturan reverse proxy: prefix path lokal diteruskan ke URL target.
class DevServerProxyRule {
  const DevServerProxyRule({
    required this.id,
    required this.prefix,
    required this.target,
    this.stripPrefix = true,
  });

  final String id;
  final String prefix;
  final String target;
  final bool stripPrefix;

  DevServerProxyRule copyWith({
    String? id,
    String? prefix,
    String? target,
    bool? stripPrefix,
  }) {
    return DevServerProxyRule(
      id: id ?? this.id,
      prefix: prefix ?? this.prefix,
      target: target ?? this.target,
      stripPrefix: stripPrefix ?? this.stripPrefix,
    );
  }

  factory DevServerProxyRule.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    return DevServerProxyRule(
      id: _stringValue(map['id']),
      prefix: _stringValue(map['prefix'], fallback: '/'),
      target: _stringValue(map['target']),
      stripPrefix:
          map['stripPrefix'] is bool ? map['stripPrefix'] as bool : true,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'prefix': prefix,
      'target': target,
      'stripPrefix': stripPrefix,
    };
  }
}

/// Konfigurasi satu server pengembangan.
class DevServerConfig {
  const DevServerConfig({
    this.root = '.',
    this.port = defaultPort,
    this.bindMode = DevServerBindMode.localhost,
    this.customHost = '',
    this.spaFallback = true,
    this.cors = false,
    this.authEnabled = false,
    this.username = '',
    this.password = '',
    this.proxies = const <DevServerProxyRule>[],
    this.tlsCertPath = '',
    this.tlsKeyPath = '',
    this.runtime = DevServerRuntime.staticFiles,
    this.nodeEntry = 'server.js',
    this.nodeArgs = '',
    this.nodeCompatMode = false,
  });

  static const int defaultPort = 8080;

  /// Folder yang di-serve, relatif terhadap akar proyek. `.` berarti akar.
  final String root;

  /// Port TCP. `0` berarti pilih port kosong otomatis (dipakai test).
  final int port;

  final DevServerBindMode bindMode;
  final String customHost;
  final bool spaFallback;
  final bool cors;
  final bool authEnabled;
  final String username;
  final String password;
  final List<DevServerProxyRule> proxies;

  /// Path file sertifikat PEM, relatif terhadap akar proyek.
  final String tlsCertPath;

  /// Path file private key PEM, relatif terhadap akar proyek.
  final String tlsKeyPath;

  /// Runtime server: file statis Dart atau Node.js tertanam.
  final DevServerRuntime runtime;

  /// Entry script Node.js relatif terhadap folder kerja (`root`).
  final String nodeEntry;

  /// Argumen tambahan untuk Node.js (dipisah spasi, mendukung tanda kutip).
  final String nodeArgs;

  /// Menonaktifkan JIT V8 (`--jitless`) untuk perangkat yang membuat Node
  /// crash saat startup.
  final bool nodeCompatMode;

  /// Apakah profil menjalankan runtime Node.js.
  bool get runsNode => runtime == DevServerRuntime.node;

  bool get tlsEnabled =>
      tlsCertPath.trim().isNotEmpty || tlsKeyPath.trim().isNotEmpty;

  /// Alamat bind yang ditampilkan di UI/form.
  String get bindHostLabel {
    switch (bindMode) {
      case DevServerBindMode.localhost:
        return '127.0.0.1';
      case DevServerBindMode.lan:
        return '0.0.0.0';
      case DevServerBindMode.custom:
        return customHost.trim();
    }
  }

  /// Apakah server bisa diakses perangkat lain di jaringan.
  bool get exposesToNetwork {
    switch (bindMode) {
      case DevServerBindMode.localhost:
        return false;
      case DevServerBindMode.lan:
        return true;
      case DevServerBindMode.custom:
        final host = customHost.trim().toLowerCase();
        return host.isNotEmpty &&
            host != 'localhost' &&
            host != '127.0.0.1' &&
            host != '::1';
    }
  }

  DevServerConfig copyWith({
    String? root,
    int? port,
    DevServerBindMode? bindMode,
    String? customHost,
    bool? spaFallback,
    bool? cors,
    bool? authEnabled,
    String? username,
    String? password,
    List<DevServerProxyRule>? proxies,
    String? tlsCertPath,
    String? tlsKeyPath,
    DevServerRuntime? runtime,
    String? nodeEntry,
    String? nodeArgs,
    bool? nodeCompatMode,
  }) {
    return DevServerConfig(
      root: root ?? this.root,
      port: port ?? this.port,
      bindMode: bindMode ?? this.bindMode,
      customHost: customHost ?? this.customHost,
      spaFallback: spaFallback ?? this.spaFallback,
      cors: cors ?? this.cors,
      authEnabled: authEnabled ?? this.authEnabled,
      username: username ?? this.username,
      password: password ?? this.password,
      proxies: proxies ?? this.proxies,
      tlsCertPath: tlsCertPath ?? this.tlsCertPath,
      tlsKeyPath: tlsKeyPath ?? this.tlsKeyPath,
      runtime: runtime ?? this.runtime,
      nodeEntry: nodeEntry ?? this.nodeEntry,
      nodeArgs: nodeArgs ?? this.nodeArgs,
      nodeCompatMode: nodeCompatMode ?? this.nodeCompatMode,
    );
  }

  factory DevServerConfig.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final rawPort = map['port'];
    final port = rawPort is int && rawPort >= 0 && rawPort <= 65535
        ? rawPort
        : defaultPort;
    final rawMode = _stringValue(map['bindMode']);
    final bindMode = DevServerBindMode.values.firstWhere(
      (mode) => mode.name == rawMode,
      orElse: () => DevServerBindMode.localhost,
    );
    final rawRuntime = _stringValue(map['runtime']).toLowerCase();
    final runtime = rawRuntime == 'node'
        ? DevServerRuntime.node
        : DevServerRuntime.staticFiles;
    final rawProxies = map['proxies'];
    final proxies = <DevServerProxyRule>[];
    if (rawProxies is List) {
      for (final item in rawProxies) {
        if (item is Map) {
          proxies.add(DevServerProxyRule.fromJson(item));
        }
      }
    }
    return DevServerConfig(
      root: _stringValue(map['root'], fallback: '.'),
      port: port,
      bindMode: bindMode,
      customHost: _stringValue(map['customHost']),
      spaFallback:
          map['spaFallback'] is bool ? map['spaFallback'] as bool : true,
      cors: map['cors'] is bool ? map['cors'] as bool : false,
      authEnabled:
          map['authEnabled'] is bool ? map['authEnabled'] as bool : false,
      username: _stringValue(map['username']),
      password: _stringValue(map['password']),
      proxies: proxies,
      tlsCertPath: _stringValue(map['tlsCertPath']),
      tlsKeyPath: _stringValue(map['tlsKeyPath']),
      runtime: runtime,
      nodeEntry: _stringValue(map['nodeEntry'], fallback: 'server.js'),
      nodeArgs: _stringValue(map['nodeArgs']),
      nodeCompatMode:
          map['nodeCompatMode'] is bool ? map['nodeCompatMode'] as bool : false,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'root': root,
      'port': port,
      'bindMode': bindMode.name,
      'customHost': customHost,
      'spaFallback': spaFallback,
      'cors': cors,
      'authEnabled': authEnabled,
      'username': username,
      'password': password,
      'proxies': <Object?>[for (final rule in proxies) rule.toJson()],
      'tlsCertPath': tlsCertPath,
      'tlsKeyPath': tlsKeyPath,
      'runtime': runtime == DevServerRuntime.node ? 'node' : 'static',
      'nodeEntry': nodeEntry,
      'nodeArgs': nodeArgs,
      'nodeCompatMode': nodeCompatMode,
    };
  }
}

/// Satu profil bernama untuk sebuah proyek.
class DevServerProfile {
  const DevServerProfile({
    required this.id,
    required this.name,
    required this.config,
  });

  final String id;
  final String name;
  final DevServerConfig config;

  DevServerProfile copyWith({
    String? id,
    String? name,
    DevServerConfig? config,
  }) {
    return DevServerProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      config: config ?? this.config,
    );
  }

  factory DevServerProfile.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final id = _stringValue(map['id']);
    final name = _stringValue(map['name']);
    return DevServerProfile(
      id: id.isEmpty ? _newProfileId() : id,
      name: name.isEmpty ? 'Default' : name,
      config: DevServerConfig.fromJson(map['config']),
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'config': config.toJson(),
    };
  }
}

/// Kumpulan profil milik satu proyek beserta profil yang sedang aktif.
class DevServerProjectProfiles {
  const DevServerProjectProfiles({
    required this.activeProfileId,
    required this.profiles,
  });

  final String activeProfileId;
  final List<DevServerProfile> profiles;

  factory DevServerProjectProfiles.defaults() {
    return const DevServerProjectProfiles(
      activeProfileId: 'default',
      profiles: <DevServerProfile>[
        DevServerProfile(
          id: 'default',
          name: 'Default',
          config: DevServerConfig(),
        ),
      ],
    );
  }

  DevServerProfile get activeProfile {
    if (profiles.isEmpty) {
      return DevServerProjectProfiles.defaults().profiles.first;
    }
    for (final profile in profiles) {
      if (profile.id == activeProfileId) {
        return profile;
      }
    }
    return profiles.first;
  }

  DevServerProjectProfiles withActive(String id) {
    if (!profiles.any((profile) => profile.id == id)) {
      return this;
    }
    return DevServerProjectProfiles(
      activeProfileId: id,
      profiles: profiles,
    );
  }

  DevServerProjectProfiles upsert(DevServerProfile profile) {
    final next = List<DevServerProfile>.of(profiles);
    final index = next.indexWhere((item) => item.id == profile.id);
    if (index >= 0) {
      next[index] = profile;
    } else {
      next.add(profile);
    }
    return DevServerProjectProfiles(
      activeProfileId: activeProfileId,
      profiles: next,
    );
  }

  DevServerProjectProfiles remove(String id) {
    if (profiles.length <= 1) {
      return this;
    }
    final next = profiles.where((profile) => profile.id != id).toList();
    if (next.length == profiles.length) {
      return this;
    }
    return DevServerProjectProfiles(
      activeProfileId: activeProfileId == id ? next.first.id : activeProfileId,
      profiles: next,
    );
  }

  factory DevServerProjectProfiles.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final profiles = <DevServerProfile>[];
    final rawProfiles = map['profiles'];
    if (rawProfiles is List) {
      for (final item in rawProfiles) {
        if (item is Map) {
          profiles.add(DevServerProfile.fromJson(item));
        }
      }
    }
    if (profiles.isEmpty) {
      return DevServerProjectProfiles.defaults();
    }
    final rawActive = _stringValue(map['activeProfileId']);
    final active = profiles.any((profile) => profile.id == rawActive)
        ? rawActive
        : profiles.first.id;
    return DevServerProjectProfiles(
      activeProfileId: active,
      profiles: profiles,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'activeProfileId': activeProfileId,
      'profiles': <Object?>[for (final profile in profiles) profile.toJson()],
    };
  }
}

/// Normalisasi prefix proxy: selalu diawali `/` dan tanpa `/` di ujung.
String normalizeDevServerProxyPrefix(String prefix) {
  var result = prefix.trim();
  if (result.isEmpty) {
    return '/';
  }
  if (!result.startsWith('/')) {
    result = '/$result';
  }
  while (result.length > 1 && result.endsWith('/')) {
    result = result.substring(0, result.length - 1);
  }
  return result;
}

String _newProfileId() {
  return 'profile-${DateTime.now().microsecondsSinceEpoch}';
}

/// ID profil unik untuk profil baru.
String newDevServerProfileId() => _newProfileId();

/// Encode semua profil proyek ke JSON untuk SharedPreferences.
String encodeDevServerProjects(
  Map<String, DevServerProjectProfiles> projects,
) {
  final encoded = <String, Object?>{
    for (final entry in projects.entries) entry.key: entry.value.toJson(),
  };
  return jsonEncode(encoded);
}

/// Decode profil proyek dari JSON; data rusak jatuh ke peta kosong.
Map<String, DevServerProjectProfiles> decodeDevServerProjects(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return <String, DevServerProjectProfiles>{};
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return <String, DevServerProjectProfiles>{};
    }
    final projects = <String, DevServerProjectProfiles>{};
    for (final entry in decoded.entries) {
      final key = entry.key;
      if (key is String && entry.value is Map) {
        projects[key] = DevServerProjectProfiles.fromJson(entry.value);
      }
    }
    return projects;
  } catch (_) {
    return <String, DevServerProjectProfiles>{};
  }
}

String _stringValue(Object? value, {String fallback = ''}) {
  if (value is String) {
    return value;
  }
  if (value == null) {
    return fallback;
  }
  return '$value';
}
