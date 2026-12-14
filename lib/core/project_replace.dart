/// Mengganti teks literal di banyak file sekaligus.
///
/// Dipakai oleh fitur "Ganti di proyek". Penggantian per file memakai
/// [replaceInLargeFile], jadi file ditulis lewat file sementara dan file asli
/// tetap aman kalau proses gagal di tengah jalan.
library;

import 'dart:io';

import 'large_file_replace.dart';
import 'large_file_splice.dart';
import 'regex_replacement.dart';

/// Satu file yang gagal diganti.
class ProjectReplaceFailure {
  const ProjectReplaceFailure(this.path, this.message);

  final String path;
  final String message;
}

/// Ringkasan penggantian seluruh proyek.
class ProjectReplaceResult {
  const ProjectReplaceResult({
    required this.replacements,
    required this.changedPaths,
    required this.failures,
  });

  final int replacements;
  final List<String> changedPaths;
  final List<ProjectReplaceFailure> failures;

  int get filesChanged => changedPaths.length;

  bool get hasFailures => failures.isNotEmpty;
}

/// Mengganti [term] dengan [replacement] di setiap path pada [paths].
///
/// Path duplikat hanya diproses sekali. File yang hilang atau gagal ditulis
/// dicatat di [ProjectReplaceResult.failures] dan tidak menghentikan file lain.
/// Melempar [ArgumentError] kalau [term] kosong.
Future<ProjectReplaceResult> replaceInFiles(
  Iterable<String> paths,
  String term,
  String replacement, {
  bool caseSensitive = true,
}) async {
  if (term.isEmpty) {
    throw ArgumentError.value(term, 'term', 'Kata kunci tidak boleh kosong');
  }

  final unique = <String>[];
  final seen = <String>{};
  for (final path in paths) {
    if (path.isEmpty || !seen.add(path)) {
      continue;
    }
    unique.add(path);
  }

  var replacements = 0;
  final changed = <String>[];
  final failures = <ProjectReplaceFailure>[];

  for (final path in unique) {
    try {
      if (!await File(path).exists()) {
        failures.add(ProjectReplaceFailure(path, 'File tidak ditemukan'));
        continue;
      }
      final summary = await replaceInLargeFile(
        path,
        term,
        replacement,
        caseSensitive: caseSensitive,
      );
      if (summary.replacements > 0) {
        replacements += summary.replacements;
        changed.add(path);
      }
    } catch (error) {
      failures.add(ProjectReplaceFailure(path, '$error'));
    }
  }

  return ProjectReplaceResult(
    replacements: replacements,
    changedPaths: changed,
    failures: failures,
  );
}

/// Mengganti pola regex di banyak file.
///
/// Cocok untuk file hasil pencarian proyek (maksimal 512 KB per file) karena
/// isi file dibaca utuh agar penggantian bisa memakai grup seperti `$1`.
/// Penulisan tetap memakai file sementara lewat [spliceLargeFile].
///
/// Melempar [ArgumentError] kalau [pattern] kosong dan [FormatException] kalau
/// polanya tidak valid.
Future<ProjectReplaceResult> replaceRegexInFiles(
  Iterable<String> paths,
  String pattern,
  String replacement, {
  bool caseSensitive = true,
}) async {
  if (pattern.isEmpty) {
    throw ArgumentError.value(pattern, 'pattern', 'Pola tidak boleh kosong');
  }
  final regex = RegExp(pattern, caseSensitive: caseSensitive);

  final unique = <String>[];
  final seen = <String>{};
  for (final path in paths) {
    if (path.isEmpty || !seen.add(path)) {
      continue;
    }
    unique.add(path);
  }

  var replacements = 0;
  final changed = <String>[];
  final failures = <ProjectReplaceFailure>[];

  for (final path in unique) {
    try {
      final file = File(path);
      if (!await file.exists()) {
        failures.add(ProjectReplaceFailure(path, 'File tidak ditemukan'));
        continue;
      }
      final text = await file.readAsString();
      final matches = regex.allMatches(text).length;
      if (matches == 0) {
        continue;
      }
      final updated = text.replaceAllMapped(
        regex,
        (match) => expandRegexReplacement(match, replacement),
      );
      if (updated == text) {
        continue;
      }
      final length = await file.length();
      await spliceLargeFile(path, 0, length, updated);
      replacements += matches;
      changed.add(path);
    } catch (error) {
      failures.add(ProjectReplaceFailure(path, '$error'));
    }
  }

  return ProjectReplaceResult(
    replacements: replacements,
    changedPaths: changed,
    failures: failures,
  );
}
