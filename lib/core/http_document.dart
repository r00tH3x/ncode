/// Model dokumen `.http` yang bisa diedit dan disimpan ulang.
///
/// Berbeda dengan [HttpFile] yang langsung mengganti variabel untuk sekali
/// eksekusi, [HttpRequestTemplate] menyimpan URL/header/body mentah (termasuk
/// `{{nama}}`) supaya variabel dan rahasia tidak ikut tertulis ke file saat
/// pengguna menyimpan perubahan dari composer ala Postman.
library;

import 'http_file.dart';

/// Satu request yang masih memakai template variabel `{{nama}}`.
class HttpRequestTemplate {
  HttpRequestTemplate({
    required this.name,
    required this.method,
    required this.url,
    Map<String, String> headers = const <String, String>{},
    this.body = '',
  }) : headers = Map<String, String>.of(headers);

  /// Nama dari baris `### Nama`; kosong kalau request tidak diberi nama.
  final String name;
  final String method;

  /// URL mentah yang masih boleh berisi `{{variabel}}`.
  final String url;
  final Map<String, String> headers;

  /// Body mentah yang masih boleh berisi `{{variabel}}`.
  final String body;

  bool get hasBody => body.trim().isNotEmpty;

  HttpRequestTemplate copyWith({
    String? name,
    String? method,
    String? url,
    Map<String, String>? headers,
    String? body,
  }) {
    return HttpRequestTemplate(
      name: name ?? this.name,
      method: method ?? this.method,
      url: url ?? this.url,
      headers: headers ?? this.headers,
      body: body ?? this.body,
    );
  }

  /// Mengganti variabel memakai [variables] untuk dikirim ke server.
  HttpRequestSpec resolve(Map<String, String> variables) {
    final resolvedUrl = substituteHttpVariables(url, variables).trim();
    final cleanName = substituteHttpVariables(name, variables).trim();
    final resolvedHeaders = <String, String>{
      for (final entry in headers.entries)
        entry.key: substituteHttpVariables(entry.value, variables),
    };
    return HttpRequestSpec(
      name: cleanName.isEmpty ? '$method $resolvedUrl' : cleanName,
      method: method,
      url: resolvedUrl,
      headers: resolvedHeaders,
      body: substituteHttpVariables(body, variables),
    );
  }
}

/// Dokumen `.http`: daftar blok mentah (komentar/variabel) dan request.
///
/// Blok yang tidak diubah disimpan apa adanya saat [serialize] dipanggil,
/// sehingga komentar dan pengaturan variabel tidak hilang hanya karena
/// pengguna mengganti satu URL.
class HttpFileDocument {
  HttpFileDocument._(
    this._blocks,
    this._declared,
  );

  final List<_HttpBlock> _blocks;
  final List<HttpVariable> _declared;

  /// Membaca isi file `.http`. Baris `###` memisahkan blok request.
  static HttpFileDocument parse(String content) {
    final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final blocks = <_HttpBlock>[];

    var start = 0;
    var index = 0;
    while (index < lines.length) {
      if (!lines[index].trimLeft().startsWith('###')) {
        index++;
        continue;
      }
      if (start < index) {
        blocks.add(
          _HttpBlock.fromLines(
            lines.sublist(start, index),
            headingLine: null,
          ),
        );
      }
      var next = index + 1;
      while (next < lines.length && !lines[next].trimLeft().startsWith('###')) {
        next++;
      }
      blocks.add(
        _HttpBlock.fromLines(
          lines.sublist(index, next),
          headingLine: lines[index],
        ),
      );
      start = next;
      index = next;
    }
    if (start < lines.length) {
      blocks.add(
        _HttpBlock.fromLines(lines.sublist(start), headingLine: null),
      );
    }
    if (lines.isEmpty) {
      // split('') menghasilkan satu baris kosong; cukup pertahankan sebagai
      // blok mentah supaya serialize tetap stabil.
      blocks.add(_HttpBlock.raw(const <String>['']));
    }

    final declared = _parseDeclaredVariables(lines);
    return HttpFileDocument._(blocks, declared);
  }

  /// Dokumen kosong dengan variabel awal opsional.
  factory HttpFileDocument.empty({List<HttpVariable> variables = const []}) {
    return HttpFileDocument._(
      const <_HttpBlock>[],
      List<HttpVariable>.of(variables),
    );
  }

  static List<HttpVariable> _parseDeclaredVariables(List<String> lines) {
    final pattern = RegExp(r'^\s*@([A-Za-z0-9_.-]+)\s*=\s*(.*?)\s*$');
    final found = <String, String>{};
    for (final line in lines) {
      final match = pattern.firstMatch(line);
      if (match != null) {
        found[match.group(1)!] = match.group(2)!;
      }
    }
    return <HttpVariable>[
      for (final entry in found.entries) HttpVariable(entry.key, entry.value),
    ];
  }

  /// Variabel yang dideklarasikan di file (nilai mentah, belum diganti env).
  List<HttpVariable> get declaredVariables =>
      List<HttpVariable>.unmodifiable(_declared);

  /// Semua request dalam urutan file.
  List<HttpRequestTemplate> get requests {
    return <HttpRequestTemplate>[
      for (final block in _blocks)
        if (block.request != null) block.request!,
    ];
  }

  bool get isEmpty => !_blocks.any((block) => block.request != null);

  /// Variabel final untuk substitusi: deklarasi file ditimpa environment,
  /// lalu variabel bersarang (`@a = {{b}}`) diselesaikan beberapa putaran.
  Map<String, String> variablesMap({
    Map<String, String> environment = const <String, String>{},
  }) {
    final variables = <String, String>{
      for (final variable in _declared) variable.name: variable.value,
      ...environment,
    };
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
    return variables;
  }

  /// Variabel file setelah ditimpa environment, untuk ditampilkan di chip UI.
  List<HttpVariable> fileVariables({
    Map<String, String> environment = const <String, String>{},
  }) {
    final resolved = variablesMap(environment: environment);
    return <HttpVariable>[
      for (final variable in _declared)
        HttpVariable(variable.name, resolved[variable.name] ?? variable.value),
    ];
  }

  int _requestBlockIndex(int requestIndex) {
    var seen = 0;
    for (var i = 0; i < _blocks.length; i++) {
      if (_blocks[i].request == null) {
        continue;
      }
      if (seen == requestIndex) {
        return i;
      }
      seen++;
    }
    throw RangeError.range(
        requestIndex, 0, requests.length - 1, 'requestIndex');
  }

  /// Mengganti template request ke-[index] dan menandai bloknya perlu ditulis
  /// ulang saat [serialize].
  HttpFileDocument updateRequest(int index, HttpRequestTemplate template) {
    final blockIndex = _requestBlockIndex(index);
    final blocks = List<_HttpBlock>.of(_blocks);
    blocks[blockIndex] = blocks[blockIndex].withRequest(template);
    return HttpFileDocument._(blocks, _declared);
  }

  /// Menambahkan request baru di akhir dokumen.
  HttpFileDocument addRequest(HttpRequestTemplate template) {
    final blocks = List<_HttpBlock>.of(_blocks);
    final heading =
        template.name.trim().isEmpty ? null : '### ${template.name.trim()}';
    blocks.add(
      _HttpBlock(
        rawLines: const <String>[],
        headingLine: heading,
        prefixLines: const <String>[],
        originalHeadingName: heading == null ? '' : template.name.trim(),
        request: template,
        dirty: true,
      ),
    );
    return HttpFileDocument._(blocks, _declared);
  }

  /// Menghapus request ke-[index] beserta bloknya.
  HttpFileDocument removeRequest(int index) {
    final blockIndex = _requestBlockIndex(index);
    final blocks = List<_HttpBlock>.of(_blocks)..removeAt(blockIndex);
    return HttpFileDocument._(blocks, _declared);
  }

  /// Menduplikasi request ke-[index] tepat setelahnya.
  HttpFileDocument duplicateRequest(int index, {String? newName}) {
    final source = requests[index];
    final copy = source.copyWith(name: newName ?? '${source.name} (salinan)');
    final blockIndex = _requestBlockIndex(index);
    final blocks = List<_HttpBlock>.of(_blocks);
    final heading = '### ${copy.name.trim()}';
    blocks.insert(
      blockIndex + 1,
      _HttpBlock(
        rawLines: const <String>[],
        headingLine: heading,
        prefixLines: const <String>[],
        originalHeadingName: copy.name.trim(),
        request: copy,
        dirty: true,
      ),
    );
    return HttpFileDocument._(blocks, _declared);
  }

  /// Menulis dokumen kembali ke format `.http`.
  String serialize() {
    final parts = <String>[];
    for (final block in _blocks) {
      parts.add(block.serialize());
    }
    return parts.join('\n');
  }
}

/// Bagian URL: base tanpa query dan daftar parameter query yang sudah didekode.
({String base, List<MapEntry<String, String>> params}) splitHttpQuery(
  String url,
) {
  final question = url.indexOf('?');
  if (question < 0) {
    return (base: url, params: const <MapEntry<String, String>>[]);
  }
  final base = url.substring(0, question);
  var query = url.substring(question + 1);
  final hash = query.indexOf('#');
  if (hash >= 0) {
    query = query.substring(0, hash);
  }
  final params = <MapEntry<String, String>>[];
  if (query.isEmpty) {
    return (base: base, params: params);
  }
  for (final part in query.split('&')) {
    if (part.isEmpty) {
      continue;
    }
    final equals = part.indexOf('=');
    final rawKey = equals < 0 ? part : part.substring(0, equals);
    final rawValue = equals < 0 ? '' : part.substring(equals + 1);
    params.add(
      MapEntry<String, String>(
        _decodeQuerySafe(rawKey),
        _decodeQuerySafe(rawValue),
      ),
    );
  }
  return (base: base, params: params);
}

/// Menyusun URL dari base dan parameter query. Token `{{variabel}}` tidak
/// di-encode supaya tetap dikenali saat substitusi variabel.
String buildHttpUrl(String base, Iterable<MapEntry<String, String>> params) {
  final enabled = params
      .where((entry) => entry.key.trim().isNotEmpty || entry.value.isNotEmpty)
      .toList();
  if (enabled.isEmpty) {
    return base;
  }
  final query = enabled
      .map(
        (entry) => '${_encodeQueryPreservingVariables(entry.key.trim())}='
            '${_encodeQueryPreservingVariables(entry.value)}',
      )
      .join('&');
  return '$base?$query';
}

String _decodeQuerySafe(String value) {
  try {
    return Uri.decodeQueryComponent(value);
  } catch (_) {
    return value;
  }
}

final RegExp _httpVariableToken = RegExp(r'\{\{[^{}]*\}\}');

String _encodeQueryPreservingVariables(String value) {
  final buffer = StringBuffer();
  var cursor = 0;
  for (final match in _httpVariableToken.allMatches(value)) {
    if (match.start > cursor) {
      buffer.write(
        Uri.encodeQueryComponent(value.substring(cursor, match.start)),
      );
    }
    buffer.write(match.group(0));
    cursor = match.end;
  }
  if (cursor < value.length) {
    buffer.write(Uri.encodeQueryComponent(value.substring(cursor)));
  }
  return buffer.toString();
}

class _HttpBlock {
  _HttpBlock({
    required this.rawLines,
    required this.headingLine,
    required this.prefixLines,
    required this.originalHeadingName,
    required this.request,
    required this.dirty,
  });

  factory _HttpBlock.raw(List<String> lines) {
    return _HttpBlock(
      rawLines: lines,
      headingLine: null,
      prefixLines: const <String>[],
      originalHeadingName: '',
      request: null,
      dirty: false,
    );
  }

  factory _HttpBlock.fromLines(
    List<String> lines, {
    required String? headingLine,
  }) {
    final bodyLines = headingLine == null ? lines : lines.sublist(1);
    final parsed = _parseTemplateLines(bodyLines);
    if (parsed == null) {
      return _HttpBlock(
        rawLines: lines,
        headingLine: headingLine,
        prefixLines: const <String>[],
        originalHeadingName: '',
        request: null,
        dirty: false,
      );
    }
    final headingName =
        headingLine == null ? '' : headingLine.trimLeft().substring(3).trim();
    return _HttpBlock(
      rawLines: lines,
      headingLine: headingLine,
      prefixLines: parsed.prefixLines,
      originalHeadingName: headingName,
      request: parsed.template.copyWith(name: headingName),
      dirty: false,
    );
  }

  final List<String> rawLines;

  /// Baris `### Nama` asli, atau `null` kalau blok tidak punya judul.
  final String? headingLine;
  final List<String> prefixLines;

  /// Nama dari heading asli; dipakai untuk tahu apakah pengguna mengganti nama.
  final String originalHeadingName;
  final HttpRequestTemplate? request;
  final bool dirty;

  _HttpBlock withRequest(HttpRequestTemplate next) {
    return _HttpBlock(
      rawLines: rawLines,
      headingLine: headingLine,
      prefixLines: prefixLines,
      originalHeadingName: originalHeadingName,
      request: next,
      dirty: true,
    );
  }

  String serialize() {
    if (!dirty) {
      return rawLines.join('\n');
    }
    final template = request;
    if (template == null) {
      return rawLines.join('\n');
    }
    final output = <String>[];
    final cleanNewName = template.name.trim();
    if (headingLine != null) {
      if (cleanNewName == originalHeadingName) {
        output.add(headingLine!);
      } else if (cleanNewName.isEmpty) {
        output.add('###');
      } else {
        output.add('### $cleanNewName');
      }
      output.addAll(prefixLines);
    } else {
      output.addAll(prefixLines);
      if (cleanNewName.isNotEmpty && cleanNewName != originalHeadingName) {
        output.add('### $cleanNewName');
      }
    }
    output.add('${template.method.toUpperCase()} ${template.url.trim()}');
    final headerLines = <String>[
      for (final entry in template.headers.entries)
        if (entry.key.trim().isNotEmpty) '${entry.key.trim()}: ${entry.value}',
    ];
    output.addAll(headerLines);
    if (template.body.trim().isNotEmpty) {
      output.add('');
      output.add(template.body);
    }
    return output.join('\n');
  }
}

class _ParsedTemplate {
  const _ParsedTemplate(this.template, this.prefixLines);

  final HttpRequestTemplate template;
  final List<String> prefixLines;
}

const Set<String> _documentHttpMethods = <String>{
  'GET',
  'POST',
  'PUT',
  'PATCH',
  'DELETE',
  'HEAD',
  'OPTIONS',
  'TRACE',
  'CONNECT',
};

final RegExp _documentRequestPattern = RegExp(r'^([A-Za-z]+)\s+(.+)$');
final RegExp _documentHeaderPattern = RegExp(
  r'^([A-Za-z0-9!#$%&*+.^_`|~-]+)\s*:\s*(.*)$',
);
final RegExp _documentVersionSuffix = RegExp(r'\s+HTTP/[\d.]+\s*$');

_ParsedTemplate? _parseTemplateLines(List<String> lines) {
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
  final prefixLines = lines.sublist(0, cursor);
  final requestLine = lines[cursor].trim();
  cursor++;

  String method;
  String url;
  final match = _documentRequestPattern.firstMatch(requestLine);
  if (match != null &&
      _documentHttpMethods.contains(match.group(1)!.toUpperCase())) {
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
  url = url.replaceFirst(_documentVersionSuffix, '');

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
    final header = _documentHeaderPattern.firstMatch(line);
    if (header == null) {
      bodyStart = cursor;
      break;
    }
    headers[header.group(1)!] = header.group(2)!.trim();
    cursor++;
  }

  var body = '';
  if (bodyStart < lines.length) {
    var start = bodyStart;
    var end = lines.length;
    while (start < end && lines[start].trim().isEmpty) {
      start++;
    }
    while (end > start && lines[end - 1].trim().isEmpty) {
      end--;
    }
    body = lines.sublist(start, end).join('\n');
  }

  return _ParsedTemplate(
    HttpRequestTemplate(
      name: '',
      method: method,
      url: url,
      headers: headers,
      body: body,
    ),
    prefixLines,
  );
}
