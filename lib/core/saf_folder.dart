/// Model dan aturan path untuk folder eksternal via Storage Access Framework.
///
/// Modul murni Dart (tanpa Flutter/IO) supaya bisa diuji cepat: daftar folder
/// eksternal yang disimpan di preferensi, validasi path relatif/cermin lokal,
/// dan nama item SAF.
library;

import 'dart:convert';

/// Folder eksternal yang izin aksesnya sudah dipilih pengguna lewat SAF.
class SafFolderInfo {
  const SafFolderInfo({
    required this.id,
    required this.name,
    required this.uri,
  });

  final String id;
  final String name;

  /// Tree URI dari `ACTION_OPEN_DOCUMENT_TREE`, mis. `content://.../tree/...`.
  final String uri;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'uri': uri,
      };

  static SafFolderInfo? fromJson(Map<String, Object?> json) {
    final id = '${json['id'] ?? ''}';
    final name = '${json['name'] ?? ''}';
    final uri = '${json['uri'] ?? ''}';
    if (!isValidSafFolderId(id)) {
      return null;
    }
    if (name.trim().isEmpty) {
      return null;
    }
    if (!isSafTreeUriValue(uri)) {
      return null;
    }
    return SafFolderInfo(id: id, name: name.trim(), uri: uri);
  }
}

bool isValidSafFolderId(String id) =>
    id.isNotEmpty &&
    id != '.' &&
    id != '..' &&
    !id.contains('/') &&
    !id.contains(r'\') &&
    !id.contains('\u0000');

bool isSafTreeUriValue(String uri) =>
    uri.startsWith('content://') && uri.length > 'content://'.length;

String encodeSafFolders(List<SafFolderInfo> folders) {
  return jsonEncode(<Object?>[for (final folder in folders) folder.toJson()]);
}

List<SafFolderInfo> decodeSafFolders(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return const <SafFolderInfo>[];
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return const <SafFolderInfo>[];
    }
    final result = <SafFolderInfo>[];
    final ids = <String>{};
    final uris = <String>{};
    for (final item in decoded) {
      if (item is! Map) {
        continue;
      }
      final folder = SafFolderInfo.fromJson(
        Map<String, Object?>.from(item),
      );
      if (folder == null) {
        continue;
      }
      if (!ids.add(folder.id) || !uris.add(folder.uri)) {
        continue;
      }
      result.add(folder);
    }
    return result;
  } catch (_) {
    return const <SafFolderInfo>[];
  }
}

/// Memecah path relatif SAF menjadi segmen aman.
///
/// Mengembalikan `null` kalau path kosong, absolut, mengandung `..`/`.`,
/// backslash, NUL, atau segmen kosong (mis. `a//b`).
List<String>? safPathSegments(String relativePath) {
  if (relativePath.isEmpty || relativePath.contains(r'\')) {
    return null;
  }
  if (relativePath.startsWith('/') || relativePath.contains('\u0000')) {
    return null;
  }
  final parts = relativePath.split('/');
  for (final part in parts) {
    if (part.isEmpty || part == '.' || part == '..') {
      return null;
    }
  }
  return parts;
}

/// Path lokal cermin untuk file SAF di dalam folder [mirrorRoot].
///
/// [folderId] dan [relativePath] divalidasi supaya tidak bisa keluar dari
/// folder cermin. Mengembalikan `null` kalau tidak aman.
String? safMirrorPath(
  String mirrorRoot,
  String folderId,
  String relativePath,
) {
  if (mirrorRoot.isEmpty || !isValidSafFolderId(folderId)) {
    return null;
  }
  final segments = safPathSegments(relativePath);
  if (segments == null) {
    return null;
  }
  final root = mirrorRoot.endsWith('/')
      ? mirrorRoot.substring(0, mirrorRoot.length - 1)
      : mirrorRoot;
  return '$root/$folderId/${segments.join('/')}';
}

/// Path relatif (dengan `/`) di dalam [mirrorRoot] untuk [absolutePath].
///
/// Mengembalikan `null` kalau file berada di luar folder cermin atau path
/// tersebut bukan path cermin SAF yang sah (`<folderId>/<relativePath>`).
String? safMirrorRelativePath(String mirrorRoot, String absolutePath) {
  if (mirrorRoot.isEmpty) {
    return null;
  }
  final root = (mirrorRoot.endsWith('/')
          ? mirrorRoot.substring(0, mirrorRoot.length - 1)
          : mirrorRoot)
      .replaceAll(r'\', '/');
  final path = absolutePath.replaceAll(r'\', '/');
  final prefix = '$root/';
  if (!path.startsWith(prefix)) {
    return null;
  }
  final rest = path.substring(prefix.length);
  final segments = safPathSegments(rest);
  if (segments == null || segments.length < 2) {
    return null;
  }
  return rest;
}

/// Nama file/folder SAF yang sah (tanpa pemisah path atau `.`/`..`).
bool isValidSafEntryName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty || trimmed == '.' || trimmed == '..') {
    return false;
  }
  return !trimmed.contains('/') &&
      !trimmed.contains(r'\') &&
      !trimmed.contains('\u0000') &&
      trimmed.length <= 255;
}

/// Folder induk dari path relatif SAF (string kosong untuk root).
String safParentPath(String relativePath) {
  final index = relativePath.lastIndexOf('/');
  return index < 0 ? '' : relativePath.substring(0, index);
}

/// Nama dasar dari path relatif SAF.
String safBaseName(String relativePath) {
  final index = relativePath.lastIndexOf('/');
  return index < 0 ? relativePath : relativePath.substring(index + 1);
}

/// MIME sederhana berdasarkan ekstensi untuk membuat file baru via SAF.
String safMimeForName(String name) {
  final lower = name.toLowerCase();
  final dot = lower.lastIndexOf('.');
  final ext = dot > 0 ? lower.substring(dot + 1) : '';
  switch (ext) {
    case 'png':
      return 'image/png';
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'gif':
      return 'image/gif';
    case 'webp':
      return 'image/webp';
    case 'svg':
      return 'image/svg+xml';
    case 'txt':
    case 'md':
    case 'json':
    case 'js':
    case 'jsx':
    case 'ts':
    case 'tsx':
    case 'css':
    case 'scss':
    case 'html':
    case 'htm':
    case 'xml':
    case 'yaml':
    case 'yml':
    case 'py':
    case 'java':
    case 'kt':
    case 'c':
    case 'h':
    case 'cpp':
    case 'cs':
    case 'php':
    case 'sql':
    case 'sh':
    case 'dart':
    case 'go':
    case 'rs':
    case 'swift':
    case 'rb':
      return 'text/plain';
    default:
      return 'application/octet-stream';
  }
}
