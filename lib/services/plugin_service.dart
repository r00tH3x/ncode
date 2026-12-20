import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/builtin_plugins.dart';
import '../core/editor_theme.dart';
import '../core/plugin.dart';

/// Snippet dari plugin aktif beserta nama plugin asalnya.
class PluginSnippetEntry {
  const PluginSnippetEntry({
    required this.pluginId,
    required this.pluginName,
    required this.snippet,
  });

  final String pluginId;
  final String pluginName;
  final PluginSnippetDefinition snippet;
}

/// Perintah sandbox dari plugin aktif beserta nama plugin asalnya.
class PluginCommandEntry {
  const PluginCommandEntry({
    required this.pluginId,
    required this.pluginName,
    required this.command,
    this.permissions = const <String>[],
  });

  final String pluginId;
  final String pluginName;
  final PluginCommandDefinition command;

  /// Izin plugin asal yang berlaku untuk perintah ini.
  final List<String> permissions;
}

/// Plugin yang gagal dibaca dari folder plugin.
class PluginLoadError {
  const PluginLoadError({
    required this.folder,
    required this.message,
    this.detail,
  });

  final String folder;
  final String message;
  final String? detail;
}

/// Mengelola plugin di folder privat aplikasi.
///
/// Plugin berisi tema, snippet, template JSON, dan opsional perintah script
/// sandbox (`plugin_script.dart`). Script hanya mendapat API host sesuai izin
/// plugin (editor, ui, workspace baca-saja, clipboard); tanpa jaringan atau
/// proses. Service ini sendiri tidak menyentuh file proyek.
class PluginService extends ChangeNotifier {
  static const String _disabledKey = 'plugins_disabled_v1';
  static const String _consentKey = 'plugins_consent_v1';

  SharedPreferences? _prefs;
  Directory? _pluginsDir;
  List<PluginDefinition> _plugins = const <PluginDefinition>[];
  final Map<String, String> _folderById = <String, String>{};
  List<PluginLoadError> _errors = const <PluginLoadError>[];
  Set<String> _disabled = <String>{};
  Set<String> _consents = <String>{};
  bool _initialized = false;

  bool get isInitialized => _initialized;

  List<PluginDefinition> get plugins =>
      List<PluginDefinition>.unmodifiable(_plugins);

  List<PluginLoadError> get errors =>
      List<PluginLoadError>.unmodifiable(_errors);

  List<PluginDefinition> get enabledPlugins => _plugins
      .where((plugin) => isPluginEnabled(plugin))
      .toList(growable: false);

  /// Plugin bawaan yang belum terpasang, siap ditawarkan di katalog.
  List<DecodedPlugin> get availableBuiltins => kBuiltinPlugins
      .where((plugin) => !hasPlugin(plugin.definition.id))
      .toList(growable: false);

  bool hasPlugin(String id) => _plugins.any((plugin) => plugin.id == id);

  PluginDefinition? pluginById(String id) {
    for (final plugin in _plugins) {
      if (plugin.id == id) {
        return plugin;
      }
    }
    return null;
  }

  bool isPluginEnabled(PluginDefinition plugin) =>
      !_disabled.contains(plugin.id);

  bool isEnabled(String id) => hasPlugin(id) && !_disabled.contains(id);

  Future<void> initialize() async {
    final documents = await getApplicationDocumentsDirectory();
    _pluginsDir = Directory('${documents.path}/plugins');
    await _pluginsDir!.create(recursive: true);
    _prefs = await SharedPreferences.getInstance();
    _disabled =
        (_prefs?.getStringList(_disabledKey) ?? const <String>[]).toSet();
    _consents =
        (_prefs?.getStringList(_consentKey) ?? const <String>[]).toSet();
    _initialized = true;
    await _scan();
  }

  /// True bila plugin sudah pernah disetujui untuk rangkaian izin ini.
  ///
  /// Plugin tanpa izin selalu dianggap disetujui.
  bool hasApprovedPermissions(String pluginId, List<String> permissions) {
    if (permissions.isEmpty) {
      return true;
    }
    return _consents.contains(
      pluginPermissionSignature(pluginId, permissions),
    );
  }

  /// Menyimpan persetujuan pengguna untuk izin plugin.
  Future<void> approvePermissions(
    String pluginId,
    List<String> permissions,
  ) async {
    if (permissions.isEmpty) {
      return;
    }
    final signature = pluginPermissionSignature(pluginId, permissions);
    if (_consents.add(signature)) {
      await _persistConsents();
    }
  }

  /// Mencabut semua persetujuan izin milik [pluginId].
  Future<void> revokePermissions(String pluginId) async {
    final prefix = '$pluginId|';
    final removed =
        _consents.where((signature) => signature.startsWith(prefix)).toList();
    if (removed.isEmpty) {
      return;
    }
    _consents.removeAll(removed);
    await _persistConsents();
  }

  Future<void> _persistConsents() async {
    final list = _consents.toList()..sort();
    await _prefs?.setStringList(_consentKey, list);
  }

  /// Tema dari plugin yang aktif, siap dipakai [CodeTheme].
  List<EditorThemeOption> get themes {
    final result = <EditorThemeOption>[];
    for (final plugin in enabledPlugins) {
      for (final theme in plugin.themes) {
        result.add(_toEditorTheme(plugin, theme));
      }
    }
    return result;
  }

  /// Semua perintah sandbox dari plugin aktif.
  List<PluginCommandEntry> get commands {
    final result = <PluginCommandEntry>[];
    for (final plugin in enabledPlugins) {
      for (final command in plugin.commands) {
        result.add(
          PluginCommandEntry(
            pluginId: plugin.id,
            pluginName: plugin.name,
            command: command,
            permissions: plugin.permissions,
          ),
        );
      }
    }
    return result;
  }

  /// Semua snippet dari plugin aktif untuk [languageId].
  List<PluginSnippetEntry> snippetsForLanguage(String languageId) {
    final result = <PluginSnippetEntry>[];
    for (final plugin in enabledPlugins) {
      for (final snippet in plugin.snippets) {
        if (snippet.languageId == 'any' || snippet.languageId == languageId) {
          result.add(
            PluginSnippetEntry(
              pluginId: plugin.id,
              pluginName: plugin.name,
              snippet: snippet,
            ),
          );
        }
      }
    }
    return result;
  }

  /// Memasang plugin dari isi file ZIP.
  ///
  /// Kalau [replace] false dan ID sudah terpasang, lempar
  /// [PluginFormatException] agar UI bisa meminta konfirmasi timpa.
  Future<PluginDefinition> installArchive(
    Uint8List bytes, {
    bool replace = false,
  }) async {
    return _install(decodePluginArchive(bytes), replace: replace);
  }

  /// Memasang plugin bawaan Ncode tanpa jaringan atau file ZIP.
  Future<PluginDefinition> installBuiltin(
    String id, {
    bool replace = false,
  }) async {
    final decoded = builtinPluginById(id);
    if (decoded == null) {
      throw PluginFormatException('Plugin tidak bisa dibaca.', id);
    }
    return _install(decoded, replace: replace);
  }

  Future<PluginDefinition> _install(
    DecodedPlugin decoded, {
    required bool replace,
  }) async {
    final id = decoded.definition.id;
    if (!replace && hasPlugin(id)) {
      throw PluginFormatException('ID plugin sudah dipakai.', id);
    }
    final dir = _pluginsDir;
    if (dir == null) {
      throw StateError('Folder plugin belum siap.');
    }
    await dir.create(recursive: true);
    final oldFolder = _folderById[id];
    final target = Directory('${dir.path}/$id');
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final temp = Directory('${dir.path}/.install-$id-$stamp');
    Directory? backup;
    try {
      await temp.create(recursive: true);
      for (final entry in decoded.files.entries) {
        final file = File('${temp.path}/${entry.key}');
        await file.parent.create(recursive: true);
        await file.writeAsString(entry.value, flush: true);
      }
      if (await target.exists()) {
        backup = Directory('${dir.path}/.backup-$id-$stamp');
        await target.rename(backup.path);
      }
      await temp.rename(target.path);
      if (backup != null && await backup.exists()) {
        await backup.delete(recursive: true);
      }
    } catch (error) {
      if (backup != null && await backup.exists()) {
        try {
          if (await target.exists()) {
            await target.delete(recursive: true);
          }
          await backup.rename(target.path);
        } catch (_) {
          // Abaikan: kegagalan pemulihan cadangan tidak menutupi error asli.
        }
      }
      rethrow;
    } finally {
      if (await temp.exists()) {
        try {
          await temp.delete(recursive: true);
        } catch (_) {
          // Sisa folder sementara dibersihkan saat scan berikutnya.
        }
      }
    }

    if (oldFolder != null && oldFolder != id) {
      final legacy = Directory('${dir.path}/$oldFolder');
      if (_validFolderName(oldFolder) && await legacy.exists()) {
        await legacy.delete(recursive: true);
      }
    }
    _disabled.remove(id);
    await revokePermissions(id);
    await _persistDisabled();
    await _scan();
    return decoded.definition;
  }

  Future<void> removePlugin(String id) async {
    final definition = pluginById(id);
    final targetName = _folderById[id] ?? definition?.id ?? id;
    if (!_validFolderName(targetName)) {
      return;
    }
    final dir = _pluginsDir;
    if (dir != null) {
      final folder = Directory('${dir.path}/$targetName');
      if (await folder.exists()) {
        await folder.delete(recursive: true);
      }
    }
    _disabled.remove(targetName);
    await revokePermissions(id);
    if (targetName != id) {
      await revokePermissions(targetName);
    }
    await _persistDisabled();
    await _scan();
  }

  /// Menghapus folder plugin yang gagal dibaca.
  Future<void> removeErrorFolder(String folder) async {
    if (!_validFolderName(folder)) {
      return;
    }
    final dir = _pluginsDir;
    if (dir != null) {
      final directory = Directory('${dir.path}/$folder');
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    }
    await _scan();
  }

  Future<void> setEnabled(String id, bool enabled) async {
    if (!hasPlugin(id)) {
      return;
    }
    final changed = enabled ? _disabled.remove(id) : _disabled.add(id);
    if (!changed) {
      return;
    }
    notifyListeners();
    await _persistDisabled();
  }

  Future<void> _persistDisabled() async {
    final list = _disabled.toList()..sort();
    await _prefs?.setStringList(_disabledKey, list);
  }

  Future<void> _scan() async {
    final dir = _pluginsDir;
    if (dir == null) {
      return;
    }
    final plugins = <PluginDefinition>[];
    final folders = <String, String>{};
    final errors = <PluginLoadError>[];

    if (await dir.exists()) {
      final entities = await dir.list(followLinks: false).toList();
      entities.sort((a, b) => a.path.compareTo(b.path));
      for (final entity in entities) {
        if (entity is! Directory) {
          continue;
        }
        final folderName = _baseName(entity.path);
        if (folderName.startsWith('.')) {
          continue;
        }
        try {
          final files = <String, String>{};
          var total = 0;
          final children =
              await entity.list(recursive: true, followLinks: false).toList();
          for (final child in children) {
            if (child is! File) {
              continue;
            }
            final relative = child.path
                .substring(entity.path.length + 1)
                .replaceAll('\\', '/');
            final length = await child.length();
            if (length > kPluginMaxFileBytes) {
              throw PluginFormatException(
                  'File plugin terlalu besar.', relative);
            }
            total += length;
            if (total > kPluginMaxTotalBytes) {
              throw const PluginFormatException(
                'File plugin terlalu besar.',
                'total',
              );
            }
            files[relative] = await child.readAsString();
          }
          final decoded = parsePluginFiles(files);
          if (folders.containsKey(decoded.definition.id)) {
            throw PluginFormatException(
              'ID plugin sudah dipakai.',
              decoded.definition.id,
            );
          }
          folders[decoded.definition.id] = folderName;
          plugins.add(decoded.definition);
        } on PluginFormatException catch (error) {
          errors.add(
            PluginLoadError(
              folder: folderName,
              message: error.message,
              detail: error.detail,
            ),
          );
        } catch (error) {
          errors.add(
            PluginLoadError(
              folder: folderName,
              message: 'Plugin tidak bisa dibaca.',
              detail: '$error',
            ),
          );
        }
      }
    }

    plugins.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    errors.sort((a, b) => a.folder.compareTo(b.folder));
    _plugins = List<PluginDefinition>.unmodifiable(plugins);
    _folderById
      ..clear()
      ..addAll(folders);
    _errors = List<PluginLoadError>.unmodifiable(errors);
    notifyListeners();
  }

  EditorThemeOption _toEditorTheme(
    PluginDefinition plugin,
    PluginThemeDefinition theme,
  ) {
    final styles = <String, TextStyle>{};
    for (final entry in theme.styles.entries) {
      final style = entry.value;
      final foreground = Color(style.color ?? theme.foreground);
      final background =
          style.background == null ? null : Color(style.background!);
      styles[entry.key] = TextStyle(
        color: foreground,
        backgroundColor: background,
        fontWeight: style.bold ? FontWeight.w600 : null,
        fontStyle: style.italic ? FontStyle.italic : null,
        decoration: style.underline ? TextDecoration.underline : null,
        decorationColor: foreground,
      );
    }
    styles['root'] = TextStyle(
      color: Color(theme.foreground),
      backgroundColor: Color(theme.background),
    );
    return EditorThemeOption(
      id: plugin.themeGlobalId(theme.id),
      label: theme.name,
      styles: Map<String, TextStyle>.unmodifiable(styles),
      isDark: theme.isDark,
    );
  }
}

String _baseName(String path) {
  final normalized = path.replaceAll('\\', '/');
  final index = normalized.lastIndexOf('/');
  return index < 0 ? normalized : normalized.substring(index + 1);
}

bool _validFolderName(String value) {
  return value.isNotEmpty &&
      !value.contains('/') &&
      !value.contains('\\') &&
      value != '.' &&
      value != '..';
}
