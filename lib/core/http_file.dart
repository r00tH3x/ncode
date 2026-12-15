/// Parser file `.http` sederhana (gaya REST Client / IntelliJ HTTP client).
///
/// Satu file bisa berisi beberapa request yang dipisahkan `###`. Variabel
/// ditulis `@nama = nilai` dan dipakai sebagai `{{nama}}`. Parser ini tidak
/// melakukan I/O supaya mudah dites dan dipakai ulang.
library;

import 'dart:convert';

/// Variabel dari file `.http` atau environment.
class HttpVariable {
  const HttpVariable(this.name, this.value);

  final String name;
  final String value;

  @override
  String toString() => '@$name = $value';
}

/// Satu request HTTP hasil parsing.
class HttpRequestSpec {
  const HttpRequestSpec({
    required this.name,
    required this.method,
    required this.url,
    required this.headers,
    required this.body,
  });

  /// Nama dari baris `### Nama`; kalau kosong memakai `METHOD URL`.
  final String name;
  final String method;
  final String url;
  final Map<String, String> headers;
  final String body;

  bool get hasBody => body.trim().isNotEmpty;

  /// Baris ringkas untuk ditampilkan di daftar.
  String get summary => '$method $url';
}

/// Hasil parsing satu file `.http`.
class HttpFile {
  const HttpFile({required this.variables, required this.requests});

  final List<HttpVariable> variables;
  final List<HttpRequestSpec> requests;

  bool get isEmpty => requests.isEmpty;

  /// [environment] menimpa variabel yang dideklarasikan di file, sehingga
  /// pemilihan dev/staging/prod cukup mengganti nilainya tanpa mengedit file.
  static HttpFile parse(
    String content, {
    Map<String, String> environment = const <String, String>{},
  }) {
    final rawLines = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = rawLines.split('\n');

    final variablePattern = RegExp(
      r'^\s*@([A-Za-z0-9_.-]+)\s*=\s*(.*?)\s*$',
    );
    final declared = <String, String>{};
    for (final line in lines) {
      final match = variablePattern.firstMatch(line);
      if (match != null) {
        declared[match.group(1)!] = match.group(2)!;
      }
    }

    final variables = <String, String>{...declared, ...environment};
    // Selesaikan variabel yang nilainya memakai variabel lain.
    for (var round = 0; round < 5; round++) {
      var changed = false;
      for (final entry in variables.entries.toList()) {
        final next = substituteHttpVariables(entry.value, variables);
        if (next != entry.value) {
          variables[entry.key] = next;
          changed = true;
        }
      }
      if (!changed) {
        break;
      }
    }

    final blocks = <_RawBlock>[];
    var blockName = '';
    var buffer = <String>[];

    void flush() {
      if (buffer.any((line) => line.trim().isNotEmpty)) {
        blocks.add(_RawBlock(blockName, List<String>.of(buffer)));
      }
      buffer = <String>[];
    }

    for (final line in lines) {
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('###')) {
        flush();
        blockName = trimmed.substring(3).trim();
      } else {
        buffer.add(line);
      }
    }
    flush();

    final requests = <HttpRequestSpec>[];
    for (final block in blocks) {
      final request = _parseBlock(block, variables);
      if (request != null) {
        requests.add(request);
      }
    }

    return HttpFile(
      variables: declared.entries
          .map(
            (entry) => HttpVariable(
              entry.key,
              variables[entry.key] ?? entry.value,
            ),
          )
          .toList(),
      requests: requests,
    );
  }
}

/// Mengganti `{{nama}}` dengan nilai variabel. Variabel yang tidak dikenal
/// dibiarkan apa adanya supaya pengguna bisa melihat kesalahannya.
String substituteHttpVariables(String input, Map<String, String> variables) {
  if (variables.isEmpty || !input.contains('{{')) {
    return input;
  }
  var result = input;
  for (var round = 0; round < 5; round++) {
    final next = result.replaceAllMapped(
      RegExp(r'\{\{\s*([A-Za-z0-9_.-]+)\s*\}\}'),
      (match) => variables[match.group(1)!] ?? match.group(0)!,
    );
    if (next == result) {
      break;
    }
    result = next;
  }
  return result;
}

/// Membuat isi body JSON lebih mudah dibaca. Kalau bukan JSON valid, teks
/// aslinya dikembalikan tanpa diubah.
String prettyJsonBody(String body) {
  final trimmed = body.trim();
  if (trimmed.isEmpty) {
    return body;
  }
  if (!(trimmed.startsWith('{') || trimmed.startsWith('['))) {
    return body;
  }
  try {
    final decoded = jsonDecode(trimmed);
    return const JsonEncoder.withIndent('  ').convert(decoded);
  } catch (_) {
    return body;
  }
}

class _RawBlock {
  const _RawBlock(this.name, this.lines);

  final String name;
  final List<String> lines;
}

const Set<String> _httpMethods = <String>{
  'GET',
  'POST',
  'PUT',
  'PATCH',
  'DELETE',
  'HEAD',
  'OPTIONS',
};

final RegExp _requestPattern = RegExp(r'^([A-Za-z]+)\s+(.+)$');
final RegExp _headerPattern = RegExp(
  r'^([A-Za-z0-9!#$%&*+.^_`|~-]+)\s*:\s*(.*)$',
);
final RegExp _versionSuffix = RegExp(r'\s+HTTP/[\d.]+\s*$');

HttpRequestSpec? _parseBlock(_RawBlock block, Map<String, String> variables) {
  final lines = block.lines;
  var cursor = 0;

  bool isSkippable(String line) {
    final trimmed = line.trim();
    return trimmed.isEmpty ||
        trimmed.startsWith('@') ||
        (trimmed.startsWith('#') && !trimmed.startsWith('###')) ||
        trimmed.startsWith('//');
  }

  while (cursor < lines.length && isSkippable(lines[cursor])) {
    cursor++;
  }
  if (cursor >= lines.length) {
    return null;
  }

  final requestLine = lines[cursor].trim();
  cursor++;

  String method;
  String url;
  final match = _requestPattern.firstMatch(requestLine);
  if (match != null && _httpMethods.contains(match.group(1)!.toUpperCase())) {
    method = match.group(1)!.toUpperCase();
    url = match.group(2)!.trim();
  } else if (requestLine.startsWith('http://') ||
      requestLine.startsWith('https://') ||
      requestLine.contains('{{')) {
    method = 'GET';
    url = requestLine;
  } else {
    return null;
  }
  url = url.replaceFirst(_versionSuffix, '');

  final headers = <String, String>{};
  var bodyStart = lines.length;

  while (cursor < lines.length && lines[cursor].trim().isEmpty) {
    cursor++;
  }
  while (cursor < lines.length) {
    final line = lines[cursor];
    if (line.trim().isEmpty) {
      bodyStart = cursor + 1;
      break;
    }
    final trimmed = line.trim();
    if ((trimmed.startsWith('#') && !trimmed.startsWith('###')) ||
        trimmed.startsWith('//')) {
      cursor++;
      continue;
    }
    final header = _headerPattern.firstMatch(line);
    if (header == null) {
      bodyStart = cursor;
      break;
    }
    headers[header.group(1)!] = substituteHttpVariables(
      header.group(2)!.trim(),
      variables,
    );
    cursor++;
  }

  var body = '';
  if (bodyStart < lines.length) {
    body = _trimBlankEdges(lines.sublist(bodyStart)).join('\n');
  }

  final resolvedUrl = substituteHttpVariables(url, variables).trim();
  final name = block.name.isEmpty ? '$method $resolvedUrl' : block.name;

  return HttpRequestSpec(
    name: name,
    method: method,
    url: resolvedUrl,
    headers: headers,
    body: substituteHttpVariables(body, variables),
  );
}

List<String> _trimBlankEdges(List<String> lines) {
  var start = 0;
  var end = lines.length;
  while (start < end && lines[start].trim().isEmpty) {
    start++;
  }
  while (end > start && lines[end - 1].trim().isEmpty) {
    end--;
  }
  return lines.sublist(start, end);
}
