/// Model dan validasi plugin Ncode.
///
/// Plugin berisi JSON (tema, snippet, template) dan opsional script sandbox
/// Ncode Script (`.ncs`). Script tidak pernah mendapat akses jaringan atau
/// proses; akses API host (editor, ui, workspace baca-saja, clipboard) dibatasi
/// izin di `permissions`. Bagian ini murni Dart supaya bisa diuji tanpa
/// perangkat Android.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'plugin_script.dart';

const int kPluginMaxArchiveBytes = 4 * 1024 * 1024;
const int kPluginMaxArchiveEntries = 200;
const int kPluginMaxTotalBytes = 2 * 1024 * 1024;
const int kPluginMaxFileBytes = 512 * 1024;
const int kPluginMaxThemes = 20;
const int kPluginMaxSnippets = 100;
const int kPluginMaxTemplates = 20;
const int kPluginMaxTemplateFiles = 50;
const int kPluginMaxTemplateBytes = 512 * 1024;
const int kPluginMaxCommands = 30;

/// Awalan ID global untuk tema milik plugin.
const String kPluginThemeIdPrefix = 'plugin:';

String pluginThemeGlobalId(String pluginId, String localId) {
  return '$kPluginThemeIdPrefix$pluginId:$localId';
}

/// Label Indonesia untuk nama izin plugin (kunci terjemahan i18n).
String pluginPermissionLabel(String permission) {
  switch (permission) {
    case 'editor:write':
      return 'Ubah isi editor';
    case 'workspace:read':
      return 'Baca file proyek';
    case 'clipboard:write':
      return 'Tulis clipboard';
    case 'ui:notify':
      return 'Tampilkan notifikasi';
  }
  return permission;
}

/// Tanda tangan izin plugin untuk menyimpan persetujuan pengguna.
///
/// Urutan dan duplikat izin tidak mengubah tanda tangan, sehingga plugin yang
/// dimuat ulang dengan izin sama tidak perlu meminta persetujuan lagi.
String pluginPermissionSignature(String pluginId, List<String> permissions) {
  final sorted = permissions.toSet().toList()..sort();
  return '$pluginId|${sorted.join(',')}';
}

/// Kesalahan format plugin. [message] adalah kunci teks Indonesia yang juga
/// tersedia terjemahannya di `i18n_en.dart`; [detail] berisi info teknis.
class PluginFormatException implements Exception {
  const PluginFormatException(this.message, [this.detail]);

  final String message;
  final String? detail;

  @override
  String toString() => detail == null ? message : '$message ($detail)';
}

class PluginTextStyle {
  const PluginTextStyle({
    this.color,
    this.background,
    this.bold = false,
    this.italic = false,
    this.underline = false,
  });

  /// Warna ARGB (`0xAARRGGBB`).
  final int? color;
  final int? background;
  final bool bold;
  final bool italic;
  final bool underline;
}

class PluginThemeDefinition {
  const PluginThemeDefinition({
    required this.id,
    required this.name,
    required this.isDark,
    required this.background,
    required this.foreground,
    required this.styles,
  });

  final String id;
  final String name;
  final bool isDark;
  final int background;
  final int foreground;
  final Map<String, PluginTextStyle> styles;
}

class PluginSnippetDefinition {
  const PluginSnippetDefinition({
    required this.label,
    required this.body,
    required this.description,
    required this.languageId,
  });

  final String label;
  final String body;
  final String description;
  final String languageId;
}

class PluginTemplateFileDefinition {
  const PluginTemplateFileDefinition(this.path, this.content);

  final String path;
  final String content;
}

class PluginTemplateDefinition {
  const PluginTemplateDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.folderName,
    required this.icon,
    required this.files,
  });

  final String id;
  final String name;
  final String description;
  final String folderName;
  final String icon;
  final List<PluginTemplateFileDefinition> files;
}

class PluginCommandDefinition {
  const PluginCommandDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.scriptPath,
    required this.source,
  });

  final String id;
  final String name;
  final String description;
  final String scriptPath;

  /// Isi script sandbox yang sudah tervalidasi sintaksnya.
  final String source;
}

class PluginDefinition {
  const PluginDefinition({
    required this.id,
    required this.name,
    required this.version,
    required this.author,
    required this.description,
    required this.themes,
    required this.snippets,
    required this.templates,
    required this.commands,
    this.permissions = const <String>[],
  });

  final String id;
  final String name;
  final String version;
  final String author;
  final String description;
  final List<PluginThemeDefinition> themes;
  final List<PluginSnippetDefinition> snippets;
  final List<PluginTemplateDefinition> templates;
  final List<PluginCommandDefinition> commands;

  /// Izin API host yang diminta plugin (lihat [kPluginPermissions]).
  final List<String> permissions;

  bool get isEmpty =>
      themes.isEmpty &&
      snippets.isEmpty &&
      templates.isEmpty &&
      commands.isEmpty;

  String themeGlobalId(String localId) => pluginThemeGlobalId(id, localId);

  String templateGlobalId(String localId) => 'plugin:$id:$localId';

  String commandGlobalId(String localId) => 'plugin:$id:$localId';
}

/// Hasil dekode plugin: definisi tervalidasi beserta file teksnya.
class DecodedPlugin {
  const DecodedPlugin({required this.definition, required this.files});

  final PluginDefinition definition;
  final Map<String, String> files;
}

/// Membaca ZIP plugin menjadi [DecodedPlugin].
///
/// Mendukung `plugin.json` di akar ZIP atau di dalam satu folder pembungkus.
DecodedPlugin decodePluginArchive(Uint8List bytes) {
  if (bytes.isEmpty) {
    throw const PluginFormatException('ZIP plugin rusak.');
  }
  if (bytes.length > kPluginMaxArchiveBytes) {
    throw const PluginFormatException('File plugin terlalu besar.', 'ZIP');
  }

  Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes, verify: true);
  } catch (error) {
    throw PluginFormatException('ZIP plugin rusak.', '$error');
  }
  if (archive.files.length > kPluginMaxArchiveEntries) {
    throw const PluginFormatException('Terlalu banyak file di plugin.');
  }

  final rawFiles = <String, List<int>>{};
  var total = 0;
  for (final entry in archive.files) {
    if (!entry.isFile) {
      continue;
    }
    final name = _normalizeArchiveEntryName(entry.name);
    if (name == null || name.isEmpty) {
      continue;
    }
    if (rawFiles.containsKey(name)) {
      throw PluginFormatException('Path file plugin tidak valid.', name);
    }
    final content = entry.content;
    if (content is! List<int>) {
      throw PluginFormatException('File plugin rusak.', name);
    }
    if (content.length > kPluginMaxFileBytes) {
      throw PluginFormatException('File plugin terlalu besar.', name);
    }
    total += content.length;
    if (total > kPluginMaxTotalBytes) {
      throw const PluginFormatException('File plugin terlalu besar.', 'total');
    }
    rawFiles[name] = content;
  }

  String? manifestPath;
  if (rawFiles.containsKey('plugin.json')) {
    manifestPath = 'plugin.json';
  } else {
    final candidates = rawFiles.keys
        .where((path) => path.endsWith('/plugin.json'))
        .toList(growable: false);
    if (candidates.isEmpty) {
      throw const PluginFormatException('File plugin.json tidak ditemukan.');
    }
    if (candidates.length > 1) {
      throw const PluginFormatException(
        'File plugin.json tidak ditemukan.',
        'lebih dari satu',
      );
    }
    manifestPath = candidates.single;
  }

  final prefix = manifestPath == 'plugin.json'
      ? ''
      : manifestPath.substring(0, manifestPath.length - 'plugin.json'.length);

  final files = <String, String>{};
  for (final entry in rawFiles.entries) {
    if (prefix.isNotEmpty && !entry.key.startsWith(prefix)) {
      continue;
    }
    final relative =
        prefix.isEmpty ? entry.key : entry.key.substring(prefix.length);
    if (relative.isEmpty) {
      continue;
    }
    files[relative] = _decodeUtf8(entry.value, relative);
  }
  return parsePluginFiles(files);
}

/// Memvalidasi kumpulan file plugin yang sudah dinormalisasi (path relatif).
DecodedPlugin parsePluginFiles(Map<String, String> files) {
  final manifestRaw = files['plugin.json'];
  if (manifestRaw == null) {
    throw const PluginFormatException('File plugin.json tidak ditemukan.');
  }
  final manifest =
      _decodeObject(manifestRaw, 'Plugin.json rusak.', 'plugin.json');

  final id = _requiredString(manifest['id'], 'Plugin.json tidak valid.', 'id');
  if (!_validPluginId(id)) {
    throw PluginFormatException('ID plugin tidak valid.', id);
  }
  final name =
      _requiredString(manifest['name'], 'Plugin.json tidak valid.', 'name');
  if (name.length > 80) {
    throw const PluginFormatException('Plugin.json tidak valid.', 'name');
  }
  final version = _requiredString(
      manifest['version'], 'Plugin.json tidak valid.', 'version');
  if (version.length > 32) {
    throw const PluginFormatException('Plugin.json tidak valid.', 'version');
  }
  final author = _optionalString(manifest['author'], '');
  if (author.length > 80) {
    throw const PluginFormatException('Plugin.json tidak valid.', 'author');
  }
  final description = _optionalString(manifest['description'], '');
  if (description.length > 500) {
    throw const PluginFormatException(
        'Plugin.json tidak valid.', 'description');
  }

  final permissions = _parsePermissions(manifest['permissions']);

  final rawContributes = manifest['contributes'];
  final Map<String, Object?> contributes;
  if (rawContributes == null) {
    contributes = const <String, Object?>{};
  } else if (rawContributes is Map) {
    contributes = rawContributes.cast<String, Object?>();
  } else {
    throw const PluginFormatException(
        'Plugin.json tidak valid.', 'contributes');
  }

  final themePaths = _referenceList(contributes['themes'], 'themes');
  final snippetPaths = _referenceList(contributes['snippets'], 'snippets');
  final templatePaths = _referenceList(contributes['templates'], 'templates');

  final themes = <PluginThemeDefinition>[];
  final themeIds = <String>{};
  for (final path in themePaths) {
    if (themes.length >= kPluginMaxThemes) {
      throw const PluginFormatException(
          'Tema plugin tidak valid.', 'terlalu banyak');
    }
    final raw = _referencedFile(files, path);
    final base = _baseNameWithoutJson(path);
    final theme = parsePluginTheme(
      raw,
      fallbackId: base,
      fallbackName: base,
    );
    if (!themeIds.add(theme.id)) {
      throw PluginFormatException('ID tema plugin tidak valid.', theme.id);
    }
    themes.add(theme);
  }

  final snippets = <PluginSnippetDefinition>[];
  for (final path in snippetPaths) {
    final raw = _referencedFile(files, path);
    final parsed = parsePluginSnippets(raw, source: path);
    if (snippets.length + parsed.length > kPluginMaxSnippets) {
      throw const PluginFormatException(
        'Snippet plugin tidak valid.',
        'terlalu banyak',
      );
    }
    snippets.addAll(parsed);
  }

  final templates = <PluginTemplateDefinition>[];
  final templateIds = <String>{};
  for (final path in templatePaths) {
    if (templates.length >= kPluginMaxTemplates) {
      throw const PluginFormatException(
        'Template plugin tidak valid.',
        'terlalu banyak',
      );
    }
    final raw = _referencedFile(files, path);
    final base = _baseNameWithoutJson(path);
    final template = parsePluginTemplate(
      raw,
      fallbackId: base,
      fallbackName: base,
    );
    if (!templateIds.add(template.id)) {
      throw PluginFormatException('Template plugin tidak valid.', template.id);
    }
    templates.add(template);
  }

  final commands = _parsePluginCommands(files, contributes['commands']);

  if (themes.isEmpty &&
      snippets.isEmpty &&
      templates.isEmpty &&
      commands.isEmpty) {
    throw const PluginFormatException(
      'Plugin tidak memiliki tema, snippet, template, atau perintah.',
    );
  }

  final definition = PluginDefinition(
    id: id,
    name: name,
    version: version,
    author: author,
    description: description,
    themes: List<PluginThemeDefinition>.unmodifiable(themes),
    snippets: List<PluginSnippetDefinition>.unmodifiable(snippets),
    templates: List<PluginTemplateDefinition>.unmodifiable(templates),
    commands: List<PluginCommandDefinition>.unmodifiable(commands),
    permissions: List<String>.unmodifiable(permissions),
  );
  return DecodedPlugin(
    definition: definition,
    files: Map<String, String>.unmodifiable(files),
  );
}

/// Memvalidasi daftar izin API host yang diminta plugin.
///
/// Izin yang tidak dikenal ditolak supaya plugin tidak diam-diam meminta
/// akses yang belum didukung aplikasi.
List<String> _parsePermissions(Object? raw) {
  if (raw == null) {
    return const <String>[];
  }
  if (raw is! List || raw.length > kPluginPermissions.length) {
    throw const PluginFormatException(
        'Izin plugin tidak valid.', 'permissions');
  }
  final result = <String>[];
  for (final item in raw) {
    if (item is! String) {
      throw const PluginFormatException(
        'Izin plugin tidak valid.',
        'permissions',
      );
    }
    final name = item.trim();
    if (!kPluginPermissions.contains(name)) {
      throw PluginFormatException('Izin plugin tidak dikenal.', name);
    }
    if (!result.contains(name)) {
      result.add(name);
    }
  }
  return result;
}

/// Memvalidasi daftar perintah plugin beserta script sandbox-nya.
///
/// Item `contributes.commands` boleh berupa objek langsung atau path file
/// JSON deskriptor. Script dirujuk lewat field `script` dengan ekstensi
/// `.ncs` dan wajib lolos validasi sintaks.
List<PluginCommandDefinition> _parsePluginCommands(
  Map<String, String> files,
  Object? rawCommands,
) {
  if (rawCommands == null) {
    return const <PluginCommandDefinition>[];
  }
  if (rawCommands is! List || rawCommands.length > kPluginMaxCommands) {
    throw const PluginFormatException(
      'Perintah plugin tidak valid.',
      'contributes.commands',
    );
  }
  final result = <PluginCommandDefinition>[];
  final ids = <String>{};
  for (var i = 0; i < rawCommands.length; i++) {
    final item = rawCommands[i];
    Map<String, Object?> descriptor;
    var fallbackId = 'perintah-${i + 1}';
    var fallbackName = fallbackId;
    if (item is Map) {
      descriptor = item.cast<String, Object?>();
    } else if (item is String) {
      final path = _normalizeContributionPath(item);
      if (path == null) {
        throw PluginFormatException('Path file plugin tidak valid.', item);
      }
      descriptor = _decodeObject(
        _referencedFile(files, path),
        'Perintah plugin tidak valid.',
        path,
      );
      final base = _baseNameWithoutJson(path);
      fallbackId = base;
      fallbackName = base;
    } else {
      throw const PluginFormatException(
        'Perintah plugin tidak valid.',
        'contributes.commands',
      );
    }

    final id = _optionalString(descriptor['id'], fallbackId).trim();
    if (!_validLocalId(id)) {
      throw PluginFormatException('ID perintah plugin tidak valid.', id);
    }
    if (!ids.add(id)) {
      throw PluginFormatException('ID perintah plugin tidak valid.', id);
    }
    final name = _optionalString(descriptor['name'], fallbackName).trim();
    if (name.isEmpty || name.length > 80) {
      throw const PluginFormatException('Perintah plugin tidak valid.', 'name');
    }
    final description = _optionalString(descriptor['description'], '');
    if (description.length > 200) {
      throw const PluginFormatException(
        'Perintah plugin tidak valid.',
        'description',
      );
    }
    final rawScript = descriptor['script'];
    if (rawScript is! String) {
      throw const PluginFormatException(
        'Perintah plugin tidak valid.',
        'script',
      );
    }
    final scriptPath = _normalizeScriptPath(rawScript);
    if (scriptPath == null) {
      throw PluginFormatException('Path file plugin tidak valid.', rawScript);
    }
    final source = _referencedFile(files, scriptPath);
    if (utf8.encode(source).length > kPluginScriptMaxCodeBytes) {
      throw PluginFormatException('File plugin terlalu besar.', scriptPath);
    }
    try {
      validatePluginScript(source);
    } on PluginScriptException catch (error) {
      throw PluginFormatException(
        'Script plugin tidak valid.',
        '$id: ${error.detail ?? error.message}',
      );
    }
    result.add(
      PluginCommandDefinition(
        id: id,
        name: name,
        description: description,
        scriptPath: scriptPath,
        source: source,
      ),
    );
  }
  return result;
}

/// Memvalidasi file JSON tema plugin.
///
/// Format warna: `#RRGGBB` atau `#AARRGGBB`.
PluginThemeDefinition parsePluginTheme(
  String raw, {
  required String fallbackId,
  required String fallbackName,
}) {
  final map = _decodeObject(raw, 'File tema plugin rusak.', fallbackId);
  final id = _optionalString(map['id'], fallbackId).trim();
  if (!_validLocalId(id)) {
    throw PluginFormatException('ID tema plugin tidak valid.', id);
  }
  final name = _optionalString(map['name'], fallbackName).trim();
  if (name.isEmpty || name.length > 80) {
    throw const PluginFormatException(
      'Tema plugin tidak valid.',
      'name',
    );
  }
  final rawIsDark = map['isDark'];
  final isDark = rawIsDark is bool ? rawIsDark : true;

  final styles = <String, PluginTextStyle>{};
  final rawStyles = map['styles'];
  if (rawStyles != null) {
    if (rawStyles is! Map) {
      throw const PluginFormatException('Tema plugin tidak valid.', 'styles');
    }
    if (rawStyles.length > 100) {
      throw const PluginFormatException('Tema plugin tidak valid.', 'styles');
    }
    for (final entry in rawStyles.entries) {
      final key = entry.key.toString().trim();
      if (key.isEmpty || key.length > 40) {
        throw const PluginFormatException('Tema plugin tidak valid.', 'style');
      }
      styles[key] = _parseThemeStyle(entry.value, key);
    }
  }

  final rootStyle = styles['root'];
  final background = map['background'] != null
      ? _parseColor(map['background'], 'background')
      : (rootStyle?.background ?? (isDark ? 0xFF1E1E1E : 0xFFFFFFFF));
  final foreground = map['foreground'] != null
      ? _parseColor(map['foreground'], 'foreground')
      : (rootStyle?.color ?? (isDark ? 0xFFF8F8F2 : 0xFF24292E));

  styles['root'] = PluginTextStyle(
    color: foreground,
    background: background,
    bold: rootStyle?.bold ?? false,
    italic: rootStyle?.italic ?? false,
    underline: rootStyle?.underline ?? false,
  );

  return PluginThemeDefinition(
    id: id,
    name: name,
    isDark: isDark,
    background: background,
    foreground: foreground,
    styles: Map<String, PluginTextStyle>.unmodifiable(styles),
  );
}

/// Memvalidasi file JSON snippet plugin.
List<PluginSnippetDefinition> parsePluginSnippets(
  String raw, {
  required String source,
}) {
  final decoded = _decodeJson(raw, 'File snippet plugin rusak.', source);
  final Object? listValue;
  if (decoded is List) {
    listValue = decoded;
  } else if (decoded is Map && decoded['snippets'] is List) {
    listValue = decoded['snippets'];
  } else {
    throw PluginFormatException('Snippet plugin tidak valid.', source);
  }
  final list = listValue as List;
  if (list.isEmpty) {
    throw PluginFormatException(
        'Snippet plugin tidak valid.', '$source: kosong');
  }
  if (list.length > kPluginMaxSnippets) {
    throw PluginFormatException(
      'Snippet plugin tidak valid.',
      '$source: terlalu banyak',
    );
  }

  final result = <PluginSnippetDefinition>[];
  for (final item in list) {
    if (item is! Map) {
      throw PluginFormatException('Snippet plugin tidak valid.', source);
    }
    final map = item.cast<String, Object?>();
    final label = _optionalString(map['label'], '').trim();
    if (label.isEmpty || label.length > 64 || label.contains(RegExp(r'\s'))) {
      throw PluginFormatException(
        'Snippet plugin tidak valid.',
        '$source: label',
      );
    }
    final body = map['body'];
    if (body is! String || body.trim().isEmpty || body.length > 8192) {
      throw PluginFormatException(
        'Snippet plugin tidak valid.',
        '$source: body',
      );
    }
    final description = _optionalString(map['description'], '');
    if (description.length > 200) {
      throw PluginFormatException(
        'Snippet plugin tidak valid.',
        '$source: description',
      );
    }
    final rawLanguage = map['language'] ?? map['languageId'];
    final language =
        (rawLanguage is String ? rawLanguage : 'any').trim().toLowerCase();
    if (language.isEmpty ||
        language.length > 32 ||
        !RegExp(r'^[a-z0-9_+#.-]+$').hasMatch(language)) {
      throw PluginFormatException(
        'Snippet plugin tidak valid.',
        '$source: language',
      );
    }
    result.add(
      PluginSnippetDefinition(
        label: label,
        body: body,
        description: description,
        languageId: language,
      ),
    );
  }
  return result;
}

/// Memvalidasi file JSON template proyek plugin.
PluginTemplateDefinition parsePluginTemplate(
  String raw, {
  required String fallbackId,
  required String fallbackName,
}) {
  final map = _decodeObject(raw, 'File template plugin rusak.', fallbackId);
  final id = _optionalString(map['id'], fallbackId).trim();
  if (!_validLocalId(id)) {
    throw PluginFormatException('Template plugin tidak valid.', 'id');
  }
  final name = _optionalString(map['name'], fallbackName).trim();
  if (name.isEmpty || name.length > 80) {
    throw const PluginFormatException('Template plugin tidak valid.', 'name');
  }
  final description = _optionalString(map['description'], '');
  if (description.length > 500) {
    throw PluginFormatException(
      'Template plugin tidak valid.',
      'description',
    );
  }
  final rawFolder = _optionalString(map['folderName'], id).trim();
  final folderName = _sanitizeFolderName(rawFolder);
  final icon = _optionalString(map['icon'], 'folder').trim();
  if (icon.isEmpty ||
      icon.length > 32 ||
      !RegExp(r'^[a-z0-9_]+$').hasMatch(icon)) {
    throw PluginFormatException('Template plugin tidak valid.', 'icon');
  }

  final files = <PluginTemplateFileDefinition>[];
  final seenPaths = <String>{};
  var totalBytes = 0;

  void addFile(String rawPath, String content) {
    if (files.length >= kPluginMaxTemplateFiles) {
      throw const PluginFormatException(
        'Template plugin tidak valid.',
        'terlalu banyak file',
      );
    }
    final path = _normalizeTemplatePath(rawPath);
    if (path == null || !seenPaths.add(path)) {
      throw PluginFormatException(
        'Template berisi path file yang tidak aman.',
        rawPath,
      );
    }
    final size = utf8.encode(content).length;
    if (size > kPluginMaxTemplateBytes) {
      throw const PluginFormatException(
          'File plugin terlalu besar.', 'template');
    }
    totalBytes += size;
    if (totalBytes > kPluginMaxTemplateBytes) {
      throw const PluginFormatException(
          'File plugin terlalu besar.', 'template');
    }
    files.add(PluginTemplateFileDefinition(path, content));
  }

  final rawFiles = map['files'];
  if (rawFiles is List) {
    if (rawFiles.length > kPluginMaxTemplateFiles) {
      throw const PluginFormatException(
        'Template plugin tidak valid.',
        'terlalu banyak file',
      );
    }
    for (final item in rawFiles) {
      if (item is! Map) {
        throw const PluginFormatException(
            'Template plugin tidak valid.', 'files');
      }
      final fileMap = item.cast<String, Object?>();
      final path = fileMap['path'];
      final content = fileMap['content'];
      if (path is! String || content is! String) {
        throw const PluginFormatException(
            'Template plugin tidak valid.', 'files');
      }
      addFile(path, content);
    }
  } else if (rawFiles is Map) {
    if (rawFiles.length > kPluginMaxTemplateFiles) {
      throw const PluginFormatException(
        'Template plugin tidak valid.',
        'terlalu banyak file',
      );
    }
    for (final entry in rawFiles.entries) {
      if (entry.value is! String) {
        throw const PluginFormatException(
            'Template plugin tidak valid.', 'files');
      }
      addFile(entry.key.toString(), entry.value as String);
    }
  } else {
    throw const PluginFormatException('Template plugin tidak valid.', 'files');
  }

  if (files.isEmpty) {
    throw const PluginFormatException('Template plugin tidak valid.', 'files');
  }

  return PluginTemplateDefinition(
    id: id,
    name: name,
    description: description,
    folderName: folderName,
    icon: icon,
    files: List<PluginTemplateFileDefinition>.unmodifiable(files),
  );
}

PluginTextStyle _parseThemeStyle(Object? value, String field) {
  if (value is String) {
    return PluginTextStyle(color: _parseColor(value, field));
  }
  if (value is Map) {
    bool readBool(String key) {
      final raw = value[key];
      if (raw == null) {
        return false;
      }
      if (raw is! bool) {
        throw PluginFormatException('Tema plugin tidak valid.', '$field.$key');
      }
      return raw;
    }

    return PluginTextStyle(
      color: value['color'] == null
          ? null
          : _parseColor(value['color'], '$field.color'),
      background: value['background'] == null
          ? null
          : _parseColor(value['background'], '$field.background'),
      bold: readBool('bold'),
      italic: readBool('italic'),
      underline: readBool('underline'),
    );
  }
  throw PluginFormatException('Tema plugin tidak valid.', field);
}

int _parseColor(Object? value, String field) {
  if (value is! String) {
    throw PluginFormatException('Warna tema tidak valid.', field);
  }
  var raw = value.trim();
  if (raw.startsWith('#')) {
    raw = raw.substring(1);
  }
  if (raw.length == 3) {
    raw = raw.split('').map((char) => '$char$char').join();
  }
  if (raw.length == 6) {
    raw = 'FF$raw';
  }
  if (raw.length != 8 || !RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(raw)) {
    throw PluginFormatException('Warna tema tidak valid.', '$field: $value');
  }
  return int.parse(raw, radix: 16);
}

List<String> _referenceList(Object? value, String field) {
  if (value == null) {
    return const <String>[];
  }
  if (value is! List || value.length > 50) {
    throw PluginFormatException(
        'Plugin.json tidak valid.', 'contributes.$field');
  }
  final result = <String>[];
  final seen = <String>{};
  for (final item in value) {
    if (item is! String) {
      throw PluginFormatException(
        'Plugin.json tidak valid.',
        'contributes.$field',
      );
    }
    final path = _normalizeContributionPath(item);
    if (path == null) {
      throw PluginFormatException('Path file plugin tidak valid.', item);
    }
    if (!seen.add(path)) {
      throw PluginFormatException('Path file plugin tidak valid.', item);
    }
    result.add(path);
  }
  return result;
}

String? _normalizeContributionPath(String raw) {
  var path = raw.trim().replaceAll('\\', '/');
  if (path.isEmpty || path.startsWith('/') || path.length > 200) {
    return null;
  }
  final parts = <String>[];
  for (final part in path.split('/')) {
    if (part.isEmpty || part == '.' || part == '..') {
      return null;
    }
    parts.add(part);
  }
  path = parts.join('/');
  if (!path.toLowerCase().endsWith('.json')) {
    return null;
  }
  return path;
}

String? _normalizeScriptPath(String raw) {
  var path = raw.trim().replaceAll('\\', '/');
  if (path.isEmpty || path.startsWith('/') || path.length > 200) {
    return null;
  }
  final parts = <String>[];
  for (final part in path.split('/')) {
    if (part.isEmpty || part == '.' || part == '..') {
      return null;
    }
    parts.add(part);
  }
  path = parts.join('/');
  if (!path.toLowerCase().endsWith('.ncs')) {
    return null;
  }
  return path;
}

String? _normalizeArchiveEntryName(String raw) {
  var path = raw.replaceAll('\\', '/');
  if (path.endsWith('/')) {
    return null;
  }
  if (path.startsWith('/')) {
    throw PluginFormatException('Path file plugin tidak valid.', raw);
  }
  final parts = <String>[];
  for (final part in path.split('/')) {
    if (part.isEmpty || part == '.') {
      continue;
    }
    if (part == '..') {
      throw PluginFormatException('Path file plugin tidak valid.', raw);
    }
    parts.add(part);
  }
  if (parts.isEmpty || parts.contains('__MACOSX')) {
    return null;
  }
  final last = parts.last;
  if (last == '.DS_Store' || last == 'Thumbs.db') {
    return null;
  }
  return parts.join('/');
}

String? _normalizeTemplatePath(String raw) {
  var path = raw.trim().replaceAll('\\', '/');
  if (path.isEmpty ||
      path.startsWith('/') ||
      path.endsWith('/') ||
      path.length > 200) {
    return null;
  }
  final parts = <String>[];
  for (final part in path.split('/')) {
    if (part.isEmpty || part == '.' || part == '..') {
      return null;
    }
    parts.add(part);
  }
  return parts.join('/');
}

String _sanitizeFolderName(String raw) {
  var value = raw.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ');
  value = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  value = value.replaceFirst(RegExp(r'^[.\s]+'), '');
  if (value.isEmpty) {
    return 'proyek-plugin';
  }
  if (value.length > 60) {
    value = value.substring(0, 60).trim();
  }
  return value.isEmpty ? 'proyek-plugin' : value;
}

String _baseNameWithoutJson(String path) {
  var name = path.split('/').last;
  if (name.toLowerCase().endsWith('.json')) {
    name = name.substring(0, name.length - 5);
  }
  return name.isEmpty ? 'plugin' : name;
}

String _referencedFile(Map<String, String> files, String path) {
  final content = files[path];
  if (content == null) {
    throw PluginFormatException(
      'File yang dirujuk plugin tidak ditemukan.',
      path,
    );
  }
  return content;
}

String _decodeUtf8(List<int> bytes, String path) {
  try {
    return utf8.decode(bytes);
  } on FormatException catch (error) {
    throw PluginFormatException(
        'File plugin rusak.', '$path: ${error.message}');
  }
}

Object? _decodeJson(String raw, String message, String detail) {
  try {
    return jsonDecode(raw);
  } on FormatException catch (error) {
    throw PluginFormatException(message, '$detail: ${error.message}');
  }
}

Map<String, Object?> _decodeObject(String raw, String message, String detail) {
  final decoded = _decodeJson(raw, message, detail);
  if (decoded is! Map) {
    throw PluginFormatException(message, detail);
  }
  return decoded.cast<String, Object?>();
}

String _requiredString(Object? value, String message, String detail) {
  if (value is! String || value.trim().isEmpty) {
    throw PluginFormatException(message, detail);
  }
  return value.trim();
}

String _optionalString(Object? value, String fallback) {
  return value is String ? value.trim() : fallback;
}

bool _validPluginId(String id) {
  if (id.isEmpty || id.length > 64) {
    return false;
  }
  return RegExp(r'^[a-z0-9][a-z0-9._-]*$').hasMatch(id);
}

bool _validLocalId(String id) {
  if (id.isEmpty || id.length > 64) {
    return false;
  }
  return RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(id);
}
