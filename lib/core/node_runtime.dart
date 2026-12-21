/// Perencanaan runtime Node.js untuk Dynamic Dev Server Ncode.
///
/// File ini murni Dart + `dart:io` (tanpa Flutter) supaya validasi path,
/// argumen, dan environment bisa dites tanpa Android.
library;

import 'dart:io';

import 'dev_server.dart';
import 'dev_server_config.dart';

/// Versi Node.js Mobile yang ditanam di APK Ncode.
const String kEmbeddedNodeVersion = '18.20.4';

/// Nilai [NodeLaunchPlan.environment] yang selalu diisi Ncode.
const List<String> kReservedNodeEnvironmentKeys = <String>[
  'PORT',
  'HOST',
  'NODE_ENV',
  'NCODE',
];

/// Rencana peluncuran Node.js yang sudah tervalidasi.
class NodeLaunchPlan {
  const NodeLaunchPlan({
    required this.cwd,
    required this.entryPath,
    required this.args,
    required this.host,
    required this.port,
    required this.environment,
  });

  /// Folder kerja absolut (cwd) di dalam proyek.
  final String cwd;

  /// Path absolut entry script di dalam folder kerja.
  final String entryPath;

  /// Argumen tambahan setelah path entry.
  final List<String> args;

  /// Alamat bind yang diberikan lewat environment `HOST`.
  final String host;

  /// Port yang diberikan lewat environment `PORT`.
  final int port;

  /// Environment tambahan untuk proses Node.
  final Map<String, String> environment;

  String get localOrigin => 'http://127.0.0.1:$port';
}

/// Memecah argumen Node bergaya shell sederhana.
///
/// Mendukung spasi pemisah, tanda kutip tunggal/ganda, dan escape `\`.
/// Melempar [DevServerException] bila tanda kutip/escape tidak lengkap.
List<String> parseNodeArgs(String raw) {
  if (raw.contains('\u0000')) {
    throw const DevServerException(
      'Argumen Node tidak valid: berisi karakter NUL',
    );
  }
  final result = <String>[];
  final current = StringBuffer();
  var inSingle = false;
  var inDouble = false;
  var escaped = false;
  var tokenStarted = false;

  void pushToken() {
    result.add(current.toString());
    current.clear();
    tokenStarted = false;
  }

  for (final rune in raw.runes) {
    final char = String.fromCharCode(rune);
    if (escaped) {
      current.write(char);
      tokenStarted = true;
      escaped = false;
      continue;
    }
    if (inSingle) {
      if (char == "'") {
        inSingle = false;
      } else {
        current.write(char);
      }
      tokenStarted = true;
      continue;
    }
    if (inDouble) {
      if (char == '"') {
        inDouble = false;
      } else if (char == r'\') {
        escaped = true;
      } else {
        current.write(char);
      }
      tokenStarted = true;
      continue;
    }
    if (char == r'\') {
      escaped = true;
      tokenStarted = true;
    } else if (char == "'") {
      inSingle = true;
      tokenStarted = true;
    } else if (char == '"') {
      inDouble = true;
      tokenStarted = true;
    } else if (char == ' ' || char == '\t' || char == '\n' || char == '\r') {
      if (tokenStarted) {
        pushToken();
      }
    } else {
      current.write(char);
      tokenStarted = true;
    }
  }

  if (inSingle || inDouble) {
    throw const DevServerException(
      'Argumen Node tidak valid: tanda kutip belum ditutup',
    );
  }
  if (escaped) {
    throw const DevServerException(
      'Argumen Node tidak valid: escape di akhir',
    );
  }
  if (tokenStarted) {
    pushToken();
  }
  return result;
}

/// Memvalidasi path entry Node relatif terhadap folder kerja.
///
/// Menolak path absolut, `..`, dan ekstensi selain `.js`, `.cjs`, `.mjs`.
String normalizeNodeEntryPath(String raw) {
  final cleaned = raw.trim().replaceAll(r'\', '/');
  if (cleaned.isEmpty) {
    throw const DevServerException(
      'Entry Node wajib diisi (mis. server.js)',
    );
  }
  if (cleaned.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(cleaned)) {
    throw const DevServerException(
      'Path entry Node harus berada di dalam folder kerja proyek',
    );
  }
  final parts = <String>[];
  for (final part in cleaned.split('/')) {
    if (part.isEmpty || part == '.') {
      continue;
    }
    if (part == '..') {
      throw const DevServerException(
        'Path entry Node harus berada di dalam folder kerja proyek',
      );
    }
    parts.add(part);
  }
  if (parts.isEmpty) {
    throw const DevServerException(
      'Entry Node wajib diisi (mis. server.js)',
    );
  }
  final normalized = parts.join('/');
  final lower = normalized.toLowerCase();
  if (!lower.endsWith('.js') &&
      !lower.endsWith('.cjs') &&
      !lower.endsWith('.mjs')) {
    throw const DevServerException(
      'Entry Node harus berupa file .js, .cjs, atau .mjs',
    );
  }
  return normalized;
}

/// Membangun rencana peluncuran Node.js dari profil proyek.
Future<NodeLaunchPlan> buildNodeLaunchPlan({
  required String projectRoot,
  required DevServerConfig config,
}) async {
  if (config.runtime != DevServerRuntime.node) {
    throw const DevServerException('Profil bukan mode Node.js');
  }
  final port = config.port;
  if (port < 1 || port > 65535) {
    throw DevServerException(
      'Port {port} tidak valid',
      <String, Object?>{'port': port},
    );
  }

  final projectBase = _normalizeAbsolute(projectRoot);
  final rootRelative = _normalizeRelativeRoot(config.root);
  final rootPath = rootRelative.isEmpty
      ? projectBase
      : _normalizeAbsolute('$projectBase/$rootRelative');
  if (rootPath != projectBase && !rootPath.startsWith('$projectBase/')) {
    throw const DevServerException(
      'Folder kerja harus berada di dalam proyek',
    );
  }
  if (!await Directory(rootPath).exists()) {
    throw DevServerException(
      'Folder kerja "{root}" tidak ditemukan atau bukan folder',
      <String, Object?>{'root': config.root},
    );
  }

  String resolvedProject;
  try {
    resolvedProject = await Directory(projectRoot).resolveSymbolicLinks();
  } catch (_) {
    resolvedProject = projectBase;
  }
  String resolvedRoot;
  try {
    resolvedRoot = await Directory(rootPath).resolveSymbolicLinks();
  } catch (_) {
    resolvedRoot = rootPath;
  }
  if (resolvedRoot != resolvedProject &&
      !resolvedRoot.startsWith('$resolvedProject/')) {
    throw const DevServerException(
      'Folder kerja harus berada di dalam proyek',
    );
  }

  final entryRelative = normalizeNodeEntryPath(config.nodeEntry);
  final entryPath = '$resolvedRoot/$entryRelative';
  final entryFile = File(entryPath);
  if (!await entryFile.exists()) {
    throw DevServerException(
      'Entry Node "{entry}" tidak ditemukan',
      <String, Object?>{'entry': entryRelative},
    );
  }
  String resolvedEntry;
  try {
    resolvedEntry = await entryFile.resolveSymbolicLinks();
  } catch (_) {
    resolvedEntry = entryPath;
  }
  if (resolvedEntry != resolvedRoot &&
      !resolvedEntry.startsWith('$resolvedRoot/')) {
    throw const DevServerException(
      'Entry Node harus berada di dalam folder kerja proyek',
    );
  }

  final host = _resolveNodeHost(config);
  final parsedArgs = parseNodeArgs(config.nodeArgs);
  final args = <String>[
    if (config.nodeCompatMode && !parsedArgs.contains('--jitless')) '--jitless',
    ...parsedArgs,
  ];
  final environment = <String, String>{
    'PORT': '$port',
    'HOST': host,
    'NODE_ENV': 'development',
    'NCODE': '1',
  };
  return NodeLaunchPlan(
    cwd: resolvedRoot,
    entryPath: entryPath,
    args: List<String>.unmodifiable(args),
    host: host,
    port: port,
    environment: Map<String, String>.unmodifiable(environment),
  );
}

String _normalizeRelativeRoot(String raw) {
  final cleaned = raw.trim().replaceAll(r'\', '/');
  if (cleaned.isEmpty || cleaned == '.') {
    return '';
  }
  if (cleaned.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(cleaned)) {
    throw const DevServerException(
      'Folder kerja harus berada di dalam proyek',
    );
  }
  final parts = <String>[];
  for (final part in cleaned.split('/')) {
    if (part.isEmpty || part == '.') {
      continue;
    }
    if (part == '..') {
      throw const DevServerException(
        'Folder kerja harus berada di dalam proyek',
      );
    }
    parts.add(part);
  }
  return parts.join('/');
}

String _resolveNodeHost(DevServerConfig config) {
  switch (config.bindMode) {
    case DevServerBindMode.localhost:
      return '127.0.0.1';
    case DevServerBindMode.lan:
      return '0.0.0.0';
    case DevServerBindMode.custom:
      final host = config.customHost.trim();
      if (host.isEmpty) {
        throw const DevServerException(
          'Alamat bind kustom tidak boleh kosong',
        );
      }
      if (host.toLowerCase() == 'localhost') {
        return '127.0.0.1';
      }
      if (InternetAddress.tryParse(host) == null) {
        throw DevServerException(
          'Alamat bind kustom tidak valid: {host}',
          <String, Object?>{'host': host},
        );
      }
      return host;
  }
}

String _normalizeAbsolute(String path) {
  final replaced = path.replaceAll(r'\', '/');
  final driveMatch = RegExp(r'^[A-Za-z]:').firstMatch(replaced);
  final prefix = driveMatch?.group(0) ?? '';
  final rest = prefix.isEmpty ? replaced : replaced.substring(prefix.length);
  final output = <String>[];
  for (final part in rest.split('/')) {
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
  if (prefix.isNotEmpty) {
    return '$prefix/${output.join('/')}';
  }
  return '/${output.join('/')}';
}
