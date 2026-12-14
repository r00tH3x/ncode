import 'dart:convert';
import 'dart:io';

import 'package:markdown/markdown.dart' as md;

import '../core/i18n.dart';

/// Server HTTP kecil di 127.0.0.1 untuk live preview.
///
/// Kenapa pakai server? Supaya CSS/JS/gambar relatif tetap bisa dimuat
/// (WebView sering memblokir akses file:// antar-file) dan preview bisa
/// auto-reload setiap kali file disimpan.
class PreviewServer {
  PreviewServer._();

  static final PreviewServer instance = PreviewServer._();

  HttpServer? _server;
  String? _root;
  int _version = 1;

  bool get isRunning => _server != null;

  Future<void> ensureStarted(String rootPath) async {
    if (_server != null && _root == rootPath) {
      return;
    }

    await stop();
    _root = rootPath;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    server.listen(
      _handleRequest,
      onError: (Object error) {
        // Koneksi yang diputus browser bukan masalah.
      },
    );
  }

  String get origin {
    final server = _server;
    if (server == null) {
      throw StateError('Preview server belum berjalan');
    }
    return 'http://127.0.0.1:${server.port}';
  }

  void notifyFileChanged() {
    _version++;
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _root = null;
    if (server != null) {
      await server.close(force: true);
    }
  }

  String previewUrl(String filePath) {
    final relative = _relativePath(filePath);
    final ext = _extensionOf(filePath);
    if (ext == 'html' || ext == 'htm' || ext == 'xhtml') {
      return '$origin${Uri(path: relative)}';
    }
    return '$origin/__ncode/run?file=${Uri.encodeQueryComponent(relative)}';
  }

  String _relativePath(String filePath) {
    final root = _root;
    var relative = filePath;
    if (root != null && relative.startsWith(root)) {
      relative = relative.substring(root.length);
    }
    relative = relative.replaceAll('\\', '/');
    if (!relative.startsWith('/')) {
      relative = '/$relative';
    }
    return relative;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      // Preview harus selalu segar, jangan sampai WebView memakai cache lama.
      request.response.headers.set(
        HttpHeaders.cacheControlHeader,
        'no-store, no-cache, must-revalidate',
      );
      request.response.headers.set(HttpHeaders.pragmaHeader, 'no-cache');

      final path = _decodePath(request.uri.path);

      if (path == '/__ncode/version') {
        await _writeJson(request.response, <String, dynamic>{
          'version': _version,
        });
        return;
      }

      if (path == '/__ncode/run') {
        final file = request.uri.queryParameters['file'] ?? '';
        await _serveRunner(request.response, file);
        return;
      }

      await _serveStatic(request.response, path);
    } catch (error) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        request.response.headers.contentType = ContentType.text;
        request.response.write(
          AppStrings.current.translate('Preview error: {error}', {
            'error': error,
          }),
        );
        await request.response.close();
      } catch (_) {
        // Abaikan.
      }
    }
  }

  Future<void> _serveStatic(HttpResponse response, String requestPath) async {
    final root = _root;
    if (root == null) {
      await _notFound(response);
      return;
    }

    var relative = requestPath.isEmpty ? '/' : requestPath;
    if (relative.endsWith('/')) {
      relative = '${relative}index.html';
    }

    var filePath = _join(root, relative);
    if (filePath == null) {
      await _notFound(response);
      return;
    }

    if (await FileSystemEntity.isDirectory(filePath)) {
      filePath = '$filePath/index.html';
    }

    final file = File(filePath);
    if (!await file.exists()) {
      await _notFound(response);
      return;
    }

    final ext = _extensionOf(filePath);
    if (ext == 'html' || ext == 'htm' || ext == 'xhtml') {
      final html = await file.readAsString();
      response.headers.contentType = ContentType.html;
      response.write(_withReload(html));
    } else {
      response.headers.contentType = _contentTypeFor(ext);
      response.add(await file.readAsBytes());
    }

    await response.close();
  }

  Future<void> _serveRunner(HttpResponse response, String relative) async {
    final root = _root;
    if (root == null) {
      await _notFound(response);
      return;
    }

    final filePath = _join(root, relative);
    if (filePath == null) {
      await _notFound(response);
      return;
    }

    final file = File(filePath);
    if (!await file.exists()) {
      await _notFound(response);
      return;
    }

    final ext = _extensionOf(filePath);
    final url = Uri(path: relative).toString();

    String html;
    if (ext == 'js' || ext == 'mjs' || ext == 'cjs') {
      html = _jsRunnerHtml(url);
    } else if (ext == 'css' || ext == 'scss') {
      html = _cssRunnerHtml(url);
    } else if (ext == 'json') {
      html = _jsonRunnerHtml(await file.readAsString());
    } else if (ext == 'md' || ext == 'markdown') {
      html = _markdownRunnerHtml(await file.readAsString());
    } else {
      html = _textRunnerHtml(
        await file.readAsString(),
        AppStrings.current.translate('Teks'),
      );
    }

    response.headers.contentType = ContentType.html;
    response.write(_withReload(html));
    await response.close();
  }

  String? _join(String root, String relative) {
    if (relative.contains('\u0000')) {
      return null;
    }
    final normalizedRoot = _normalize(root);
    final combined =
        relative.startsWith('/') ? '$root$relative' : '$root/$relative';
    final normalized = _normalize(combined);
    if (normalized != normalizedRoot &&
        !normalized.startsWith('$normalizedRoot/')) {
      return null;
    }
    return normalized;
  }

  /// Normalisasi path tanpa paket tambahan, sekaligus mencegah `..`.
  String _normalize(String path) {
    final parts = path.replaceAll('\\', '/').split('/');
    final output = <String>[];
    for (final part in parts) {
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
    return '/${output.join('/')}';
  }

  /// `HttpRequest.uri.path` masih berupa teks ter-encode (`Halaman%20Saya`),
  /// sedangkan nama file di disk sudah berbentuk asli.
  String _decodePath(String path) {
    try {
      return Uri.decodeComponent(path);
    } on FormatException {
      return path;
    }
  }

  String _extensionOf(String path) {
    final name = path.split(RegExp(r'[/\\]')).last;
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) {
      return '';
    }
    return name.substring(dot + 1).toLowerCase();
  }

  String _escapeHtml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }

  static const String _reloadScript =
      '<script>(function(){var v=null;function poll(){fetch("/__ncode/version").then(function(r){return r.json();}).then(function(data){if(v===null){v=data.version;}else if(v!==data.version){location.reload();}setTimeout(poll,700);}).catch(function(){setTimeout(poll,1500);});}poll();})();</script>';

  String _withReload(String html) {
    final index = html.toLowerCase().lastIndexOf('</body>');
    if (index >= 0) {
      return '${html.substring(0, index)}$_reloadScript${html.substring(index)}';
    }
    return '$html$_reloadScript';
  }

  String _shell(String title, String head, String body) {
    return '''<!DOCTYPE html>
<html lang="${AppStrings.current.languageCode}">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>$title</title>
$head
</head>
<body>
$body
</body>
</html>''';
  }

  String _jsRunnerHtml(String scriptUrl) {
    const head = '''<style>
  body { margin: 0; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; background: #0f1117; color: #e5e7eb; }
  #panel { padding: 12px 14px; border-bottom: 1px solid #1f2937; font-size: 12px; color: #9ca3af; letter-spacing: .04em; }
  #log { padding: 10px 14px; font-size: 13px; white-space: pre-wrap; word-break: break-word; }
  #log div { padding: 2px 0; }
  .err { color: #f87171; }
  .warn { color: #fbbf24; }
</style>''';

    final body = '''<div id="panel">OUTPUT CONSOLE</div>
<div id="log"></div>
<script>
(function () {
  var logEl = document.getElementById('log');
  function print(text, cls) {
    var line = document.createElement('div');
    if (cls) { line.className = cls; }
    line.textContent = text;
    logEl.appendChild(line);
    window.scrollTo(0, document.body.scrollHeight);
  }
  function format(value) {
    if (typeof value === 'string') { return value; }
    try { return JSON.stringify(value); } catch (e) { return String(value); }
  }
  var nativeLog = console.log.bind(console);
  ['log', 'info', 'warn', 'error'].forEach(function (level) {
    console[level] = function () {
      var parts = Array.prototype.map.call(arguments, format);
      print(parts.join(' '), level === 'error' ? 'err' : (level === 'warn' ? 'warn' : ''));
      nativeLog.apply(console, arguments);
    };
  });
  window.addEventListener('error', function (event) {
    print('Error: ' + event.message, 'err');
  });
  window.addEventListener('unhandledrejection', function (event) {
    print('${AppStrings.current.translate('Promise ditolak: ')}' + format(event.reason), 'err');
  });
})();
</script>
<script src="$scriptUrl"></script>''';

    return _shell('Output JavaScript', head, body);
  }

  String _cssRunnerHtml(String cssUrl) {
    const head = '''<link rel="stylesheet" href="" />
<style>
  body { margin: 0; font-family: system-ui, sans-serif; }
</style>''';

    final body = '''<main class="kartu">
  <h1>Contoh CSS</h1>
  <p>Ini halaman uji untuk melihat hasil stylesheet kamu.</p>
  <button>Tombol</button>
</main>
<script>document.head.querySelector('link').href = "$cssUrl";</script>''';

    return _shell('Preview CSS', head, body);
  }

  String _jsonRunnerHtml(String source) {
    var pretty = source;
    try {
      final decoded = jsonDecode(source);
      pretty = const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (_) {
      // Biarkan apa adanya kalau JSON belum valid.
    }

    const head = '''<style>
  body { margin: 0; font-family: ui-monospace, monospace; background: #0f1117; color: #e5e7eb; }
  pre { margin: 0; padding: 14px; font-size: 13px; white-space: pre-wrap; word-break: break-word; }
</style>''';

    return _shell('Preview JSON', head, '<pre>${_escapeHtml(pretty)}</pre>');
  }

  String _markdownRunnerHtml(String source) {
    final body = md.markdownToHtml(
      source,
      extensionSet: md.ExtensionSet.gitHubWeb,
    );

    const head = '''<style>
  body { margin: 0; font-family: system-ui, sans-serif; background: #0f1117; color: #e5e7eb; }
  main { max-width: 860px; margin: 0 auto; padding: 24px; line-height: 1.65; }
  h1, h2, h3 { line-height: 1.25; }
  a { color: #93c5fd; }
  code { background: #1f2937; padding: 2px 5px; border-radius: 4px; font-size: 0.9em; }
  pre { background: #111827; padding: 14px; border-radius: 10px; overflow: auto; }
  pre code { background: none; padding: 0; }
  blockquote { border-left: 3px solid #374151; margin-left: 0; padding-left: 14px; color: #9ca3af; }
  table { border-collapse: collapse; }
  th, td { border: 1px solid #374151; padding: 6px 10px; }
  img { max-width: 100%; }
</style>''';

    return _shell('Preview Markdown', head, '<main>$body</main>');
  }

  String _textRunnerHtml(String source, String title) {
    const head = '''<style>
  body { margin: 0; font-family: ui-monospace, monospace; background: #0f1117; color: #e5e7eb; }
  pre { margin: 0; padding: 14px; font-size: 13px; white-space: pre-wrap; word-break: break-word; }
</style>''';

    return _shell('Preview $title', head, '<pre>${_escapeHtml(source)}</pre>');
  }

  ContentType _contentTypeFor(String ext) {
    switch (ext) {
      case 'js':
      case 'mjs':
      case 'cjs':
        return ContentType('application', 'javascript', charset: 'utf-8');
      case 'css':
        return ContentType('text', 'css', charset: 'utf-8');
      case 'json':
        return ContentType('application', 'json', charset: 'utf-8');
      case 'svg':
        return ContentType('image', 'svg+xml', charset: 'utf-8');
      case 'png':
        return ContentType('image', 'png');
      case 'jpg':
      case 'jpeg':
        return ContentType('image', 'jpeg');
      case 'gif':
        return ContentType('image', 'gif');
      case 'webp':
        return ContentType('image', 'webp');
      case 'ico':
        return ContentType('image', 'x-icon');
      case 'woff':
        return ContentType('font', 'woff');
      case 'woff2':
        return ContentType('font', 'woff2');
      case 'ttf':
        return ContentType('font', 'ttf');
      case 'mp4':
        return ContentType('video', 'mp4');
      case 'mp3':
        return ContentType('audio', 'mpeg');
      case 'html':
      case 'htm':
        return ContentType.html;
      default:
        return ContentType('text', 'plain', charset: 'utf-8');
    }
  }

  Future<void> _writeJson(HttpResponse response, Object data) async {
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(data));
    await response.close();
  }

  Future<void> _notFound(HttpResponse response) async {
    response.statusCode = HttpStatus.notFound;
    response.headers.contentType = ContentType.text;
    response.write(
      AppStrings.current.translate('404 - File tidak ditemukan'),
    );
    await response.close();
  }
}
