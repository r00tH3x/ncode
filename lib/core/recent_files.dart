import 'dart:convert';

/// Satu file yang pernah dibuka pengguna.
class RecentFile {
  const RecentFile({required this.path, required this.openedAt});

  final String path;
  final DateTime openedAt;

  Map<String, Object?> toJson() => <String, Object?>{
        'path': path,
        'openedAt': openedAt.toIso8601String(),
      };

  /// Mengembalikan null kalau datanya rusak/tidak lengkap.
  static RecentFile? fromJson(Object? value) {
    if (value is! Map) {
      return null;
    }
    final path = value['path'];
    final at = value['openedAt'];
    if (path is! String || path.isEmpty) {
      return null;
    }
    final openedAt = at is String ? DateTime.tryParse(at) : null;
    if (openedAt == null) {
      return null;
    }
    return RecentFile(path: path, openedAt: openedAt);
  }
}

/// Menaruh [path] di urutan teratas, membuang duplikat, dan memotong daftar
/// sesuai [max].
List<RecentFile> mergeRecentFiles(
  List<RecentFile> current,
  String path,
  DateTime openedAt, {
  int max = 20,
}) {
  if (path.isEmpty) {
    return List<RecentFile>.of(current);
  }
  final merged = <RecentFile>[
    RecentFile(path: path, openedAt: openedAt),
    ...current.where((entry) => entry.path != path),
  ];
  if (max <= 0) {
    return const <RecentFile>[];
  }
  return merged.length > max ? merged.sublist(0, max) : merged;
}

/// Menyimpan daftar riwayat sebagai JSON.
String encodeRecentFiles(List<RecentFile> files) {
  return jsonEncode(files.map((file) => file.toJson()).toList());
}

/// Membaca kembali riwayat; entri rusak dilewati tanpa membuat aplikasi gagal.
List<RecentFile> decodeRecentFiles(String? raw) {
  if (raw == null || raw.isEmpty) {
    return const <RecentFile>[];
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return const <RecentFile>[];
  }
  if (decoded is! List) {
    return const <RecentFile>[];
  }
  final files = <RecentFile>[];
  for (final item in decoded) {
    final file = RecentFile.fromJson(item);
    if (file != null) {
      files.add(file);
    }
  }
  return files;
}

/// Waktu relatif singkat dalam bahasa Indonesia, mis. `baru saja`, `5 menit
/// lalu`, atau `14/12/2026`.
String formatRelativeTime(
  DateTime time, {
  DateTime? now,
  String languageCode = 'id',
}) {
  final english = languageCode == 'en';
  final reference = now ?? DateTime.now();
  final diff = reference.difference(time);
  if (diff.isNegative || diff.inSeconds < 60) {
    return english ? 'just now' : 'baru saja';
  }
  if (diff.inMinutes < 60) {
    return english
        ? '${diff.inMinutes} min ago'
        : '${diff.inMinutes} menit lalu';
  }
  if (diff.inHours < 24) {
    return english ? '${diff.inHours} h ago' : '${diff.inHours} jam lalu';
  }
  if (diff.inDays < 7) {
    return english ? '${diff.inDays} d ago' : '${diff.inDays} hari lalu';
  }
  final local = time.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  return english ? '$month/$day/${local.year}' : '$day/$month/${local.year}';
}
