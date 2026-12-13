import '../core/language_registry.dart';
import 'workspace_service.dart';

/// Satu hasil pencarian di dalam file.
class ProjectSearchMatch {
  const ProjectSearchMatch({
    required this.path,
    required this.relativePath,
    required this.line,
    required this.column,
    required this.offset,
    required this.length,
    required this.preview,
  });

  final String path;
  final String relativePath;
  final int line;
  final int column;

  /// Offset di dalam isi file (bukan path).
  final int offset;
  final int length;
  final String preview;
}

class ProjectSearchResult {
  const ProjectSearchResult({
    required this.matches,
    required this.filesScanned,
    required this.truncated,
  });

  final List<ProjectSearchMatch> matches;
  final int filesScanned;
  final bool truncated;
}

/// Pencarian teks di seluruh file workspace.
///
/// File biner dan file besar dilewati supaya tidak membuat aplikasi macet.
class ProjectSearchService {
  const ProjectSearchService();

  static const int maxFileBytes = 512 * 1024;

  Future<ProjectSearchResult> search({
    required WorkspaceService workspace,
    required String query,
    bool caseSensitive = false,
    bool regex = false,
    int maxResults = 500,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const ProjectSearchResult(
        matches: <ProjectSearchMatch>[],
        filesScanned: 0,
        truncated: false,
      );
    }

    RegExp pattern;
    try {
      pattern = RegExp(
        regex ? trimmed : RegExp.escape(trimmed),
        caseSensitive: caseSensitive,
      );
    } on FormatException {
      rethrow;
    }

    final matches = <ProjectSearchMatch>[];
    var scanned = 0;
    var truncated = false;

    for (final entry in workspace.allFiles) {
      if (matches.length >= maxResults) {
        truncated = true;
        break;
      }
      if (entry.size > maxFileBytes || isBinaryFile(entry.path)) {
        continue;
      }

      String text;
      try {
        text = await workspace.readText(entry.path);
      } catch (_) {
        continue;
      }
      scanned++;

      matches.addAll(
        matchText(
          path: entry.path,
          relativePath: entry.relativePath,
          text: text,
          pattern: pattern,
          maxResults: maxResults - matches.length,
        ),
      );
      if (matches.length >= maxResults) {
        truncated = true;
        break;
      }
    }

    return ProjectSearchResult(
      matches: matches,
      filesScanned: scanned,
      truncated: truncated,
    );
  }

  /// Mencocokkan [pattern] di dalam satu isi file.
  ///
  /// Dipisah dari [search] supaya bisa diuji tanpa akses file.
  List<ProjectSearchMatch> matchText({
    required String path,
    required String relativePath,
    required String text,
    required RegExp pattern,
    int maxResults = 500,
  }) {
    final matches = <ProjectSearchMatch>[];
    final lineStarts = _lineStarts(text);
    for (final match in pattern.allMatches(text)) {
      if (match.start == match.end) {
        continue;
      }
      if (matches.length >= maxResults) {
        break;
      }

      final lineIndex = _lineIndexFor(lineStarts, match.start);
      final lineStart = lineStarts[lineIndex];
      final lineEnd = lineIndex + 1 < lineStarts.length
          ? lineStarts[lineIndex + 1] - 1
          : text.length;
      var preview = text
          .substring(
            lineStart.clamp(0, text.length).toInt(),
            lineEnd.clamp(0, text.length).toInt(),
          )
          .trim();
      if (preview.length > 180) {
        preview = '${preview.substring(0, 180)}…';
      }

      matches.add(
        ProjectSearchMatch(
          path: path,
          relativePath: relativePath,
          line: lineIndex + 1,
          column: match.start - lineStart + 1,
          offset: match.start,
          length: match.end - match.start,
          preview: preview,
        ),
      );
    }
    return matches;
  }

  List<int> _lineStarts(String text) {
    final starts = <int>[0];
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 10) {
        starts.add(i + 1);
      }
    }
    return starts;
  }

  int _lineIndexFor(List<int> starts, int offset) {
    var low = 0;
    var high = starts.length - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (starts[mid] <= offset) {
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return high < 0 ? 0 : high;
  }
}
