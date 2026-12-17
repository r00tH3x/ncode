/// Merapikan banyak file proyek sekaligus dengan formatter lokal.
///
/// Dipakai oleh fitur "Rapikan seluruh proyek". Penulisan per file memakai
/// [spliceLargeFile] agar file asli tetap aman kalau proses gagal.
library;

import 'dart:convert';
import 'dart:io';

import 'formatter.dart';
import 'language_registry.dart';
import 'large_file_splice.dart';

/// Batas ukuran file yang ikut dirapikan (512 KB, sama dengan pencarian).
const int kProjectFormatMaxBytes = 512 * 1024;

/// Satu file yang gagal dirapikan.
class ProjectFormatFailure {
  const ProjectFormatFailure(this.path, this.message);

  final String path;
  final String message;
}

/// Ringkasan hasil merapikan seluruh proyek.
class ProjectFormatResult {
  const ProjectFormatResult({
    required this.changedPaths,
    required this.unchangedPaths,
    required this.skippedPaths,
    required this.failures,
  });

  final List<String> changedPaths;
  final List<String> unchangedPaths;
  final List<String> skippedPaths;
  final List<ProjectFormatFailure> failures;

  int get filesChanged => changedPaths.length;

  int get filesUnchanged => unchangedPaths.length;

  int get filesSkipped => skippedPaths.length;

  bool get hasFailures => failures.isNotEmpty;
}

/// Apakah file ini layak dirapikan berdasarkan ekstensi dan ukurannya.
bool isProjectFormatCandidate(
  String path, {
  int? size,
  int maxBytes = kProjectFormatMaxBytes,
}) {
  if (size != null && size > maxBytes) {
    return false;
  }
  if (isBinaryFile(path)) {
    return false;
  }
  return supportsFormatting(languageForPath(path).id);
}

/// Merapikan setiap file yang didukung pada [paths].
///
/// Path duplikat hanya diproses sekali. File biner, terlalu besar, atau tidak
/// bisa dibaca sebagai UTF-8 dilewati. Kegagalan format/tulis dicatat di
/// [ProjectFormatResult.failures] tanpa menghentikan file lain.
Future<ProjectFormatResult> formatProjectFiles({
  required Iterable<String> paths,
  int maxBytes = kProjectFormatMaxBytes,
}) async {
  final unique = <String>[];
  final seen = <String>{};
  for (final path in paths) {
    if (path.isEmpty || !seen.add(path)) {
      continue;
    }
    unique.add(path);
  }

  final changed = <String>[];
  final unchanged = <String>[];
  final skipped = <String>[];
  final failures = <ProjectFormatFailure>[];

  for (final path in unique) {
    try {
      final file = File(path);
      if (!await file.exists()) {
        failures.add(ProjectFormatFailure(path, 'File tidak ditemukan'));
        continue;
      }
      final languageId = languageForPath(path).id;
      if (!supportsFormatting(languageId) || isBinaryFile(path)) {
        skipped.add(path);
        continue;
      }
      if (await file.length() > maxBytes) {
        skipped.add(path);
        continue;
      }
      final bytes = await file.readAsBytes();
      if (bytes.contains(0)) {
        skipped.add(path);
        continue;
      }
      String original;
      try {
        original = utf8.decode(bytes);
      } on FormatException {
        skipped.add(path);
        continue;
      }

      final result = formatDocument(languageId: languageId, text: original);
      if (!result.ok) {
        failures.add(
          ProjectFormatFailure(
            path,
            result.error ?? 'Dokumen gagal dirapikan.',
          ),
        );
        continue;
      }
      final formatted = result.text!;
      if (formatted == original) {
        unchanged.add(path);
        continue;
      }
      await spliceLargeFile(path, 0, bytes.length, formatted);
      changed.add(path);
    } catch (error) {
      failures.add(ProjectFormatFailure(path, '$error'));
    }
  }

  return ProjectFormatResult(
    changedPaths: changed,
    unchangedPaths: unchanged,
    skippedPaths: skipped,
    failures: failures,
  );
}
