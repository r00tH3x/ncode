/// Metadata daftar proyek (workspace) yang dikelola aplikasi.
///
/// Setiap proyek adalah folder nyata di penyimpanan internal aplikasi.
/// [WorkspaceInfo.folder] disimpan relatif terhadap folder dokumen aplikasi,
/// supaya daftar proyek tetap valid walau lokasi data aplikasi berubah
/// (misalnya setelah restore cadangan).
library;

import 'dart:convert';

/// Folder proyek bawaan yang dipakai sebelum fitur multi-proyek ada.
const String kDefaultWorkspaceId = 'default';
const String kDefaultWorkspaceFolder = 'Ncode';

/// Induk folder untuk proyek-proyek tambahan.
const String kWorkspacesFolder = 'Ncode-projects';

class WorkspaceInfo {
  const WorkspaceInfo({
    required this.id,
    required this.name,
    required this.folder,
    this.isDefault = false,
  });

  final String id;
  final String name;

  /// Relatif terhadap folder dokumen aplikasi, mis. `Ncode` atau
  /// `Ncode-projects/Blog`.
  final String folder;

  final bool isDefault;

  WorkspaceInfo copyWith({String? name, String? folder}) {
    return WorkspaceInfo(
      id: id,
      name: name ?? this.name,
      folder: folder ?? this.folder,
      isDefault: isDefault,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'folder': folder,
        'default': isDefault,
      };

  static WorkspaceInfo fromJson(Map<String, Object?> json) {
    return WorkspaceInfo(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      folder: '${json['folder'] ?? ''}',
      isDefault: json['default'] == true,
    );
  }
}

/// Proyek bawaan untuk pengguna lama.
WorkspaceInfo defaultWorkspaceInfo() {
  return const WorkspaceInfo(
    id: kDefaultWorkspaceId,
    name: 'Proyek utama',
    folder: kDefaultWorkspaceFolder,
    isDefault: true,
  );
}

String encodeWorkspaces(List<WorkspaceInfo> workspaces) {
  return jsonEncode(<Object?>[
    for (final workspace in workspaces) workspace.toJson(),
  ]);
}

List<WorkspaceInfo> decodeWorkspaces(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return const <WorkspaceInfo>[];
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return const <WorkspaceInfo>[];
    }
    final workspaces = <WorkspaceInfo>[];
    final seen = <String>{};
    for (final item in decoded) {
      if (item is! Map) {
        continue;
      }
      final workspace = WorkspaceInfo.fromJson(
        Map<String, Object?>.from(item),
      );
      if (workspace.id.isEmpty ||
          workspace.folder.isEmpty ||
          workspace.folder.contains('..') ||
          !seen.add(workspace.id)) {
        continue;
      }
      workspaces.add(workspace);
    }
    return workspaces;
  } catch (_) {
    return const <WorkspaceInfo>[];
  }
}

/// Membuat nama folder yang aman dari nama proyek.
String sanitizeWorkspaceFolder(String name) {
  var value = name
      .replaceAll(RegExp(r'[/\\:*?"<>|]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (value.isEmpty) {
    return 'proyek';
  }
  if (value.startsWith('.')) {
    value = 'proyek$value';
  }
  if (value.length > 48) {
    value = value.substring(0, 48).trim();
  }
  return value.isEmpty ? 'proyek' : value;
}

/// Mencari nama folder unik dari daftar folder yang sudah dipakai.
///
/// Perbandingan tidak peka huruf besar/kecil karena penyimpanan Android bisa
/// menganggap `Blog` dan `blog` sebagai folder yang sama.
String uniqueWorkspaceFolder(Iterable<String> existingFolders, String name) {
  final base = sanitizeWorkspaceFolder(name);
  final taken = existingFolders.map((folder) => folder.toLowerCase()).toSet();
  if (!taken.contains(base.toLowerCase())) {
    return base;
  }
  var counter = 2;
  while (taken.contains('$base ($counter)'.toLowerCase())) {
    counter++;
  }
  return '$base ($counter)';
}
