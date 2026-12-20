import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/builtin_plugins.dart';
import '../core/i18n.dart';
import '../core/plugin.dart';
import '../services/plugin_service.dart';
import '../services/settings_service.dart';

/// Mengelola plugin deklaratif: impor ZIP, aktif/nonaktif, detail, hapus.
class PluginManagerScreen extends StatefulWidget {
  const PluginManagerScreen({super.key});

  @override
  State<PluginManagerScreen> createState() => _PluginManagerScreenState();
}

class _PluginManagerScreenState extends State<PluginManagerScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final service = context.watch<PluginService>();
    final plugins = service.plugins;
    final available = service.availableBuiltins;
    final errors = service.errors;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Plugin')),
        actions: [
          IconButton(
            tooltip: context.tr('Format plugin'),
            icon: const Icon(Icons.help_outline),
            onPressed: _showFormatHelp,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _importPlugin,
        icon: const Icon(Icons.file_upload_outlined),
        label: Text(context.tr('Impor plugin')),
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                if (plugins.isEmpty) _buildIntro(context),
                if (errors.isNotEmpty) ...[
                  _sectionTitle(context, 'Plugin bermasalah'),
                  for (final error in errors)
                    ListTile(
                      leading: Icon(
                        Icons.error_outline,
                        color: scheme.error,
                      ),
                      title: Text(error.folder),
                      subtitle: Text(
                        error.detail == null || error.detail!.isEmpty
                            ? context.tr(error.message)
                            : '${context.tr(error.message)}\n${error.detail}',
                      ),
                      trailing: IconButton(
                        tooltip: context.tr('Hapus'),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _removeErrorFolder(error),
                      ),
                    ),
                ],
                if (available.isNotEmpty) ...[
                  _sectionTitle(context, 'Plugin tersedia'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      context.tr(
                        'Plugin resmi Ncode. Pasang yang kamu butuhkan, '
                        'lalu hapus kapan saja untuk mengembalikannya ke '
                        'daftar tersedia.',
                      ),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  for (final decoded in available)
                    _buildAvailableTile(context, service, decoded),
                ],
                if (plugins.isNotEmpty) ...[
                  _sectionTitle(context, 'Plugin terpasang'),
                  for (final plugin in plugins)
                    _buildPluginTile(context, service, plugin),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntro(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.extension_outlined,
                color: scheme.onSecondaryContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.tr('Belum ada plugin terpasang'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: scheme.onSecondaryContainer,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'Pilih plugin bawaan di bawah, atau impor ZIP plugin buatan '
              'sendiri. Semua plugin bisa dinonaktifkan dan dihapus tanpa '
              'mengubah file proyek.',
            ),
            style: TextStyle(color: scheme.onSecondaryContainer),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _importPlugin,
                icon: const Icon(Icons.file_upload_outlined),
                label: Text(context.tr('Impor plugin sendiri')),
              ),
              TextButton(
                onPressed: _showFormatHelp,
                child: Text(context.tr('Lihat format plugin')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAvailableTile(
    BuildContext context,
    PluginService service,
    DecodedPlugin decoded,
  ) {
    final plugin = decoded.definition;
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        child: const Icon(Icons.download_outlined),
      ),
      title: Text(context.tr(plugin.name)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_versionLine(context, plugin)),
          Text(
            plugin.description.isEmpty
                ? _summary(context, plugin)
                : context.tr(plugin.description),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      trailing: FilledButton.tonal(
        onPressed: _busy ? null : () => _installBuiltin(plugin),
        child: Text(context.tr('Pasang')),
      ),
      onTap: () => _showDetail(plugin),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Text(
        context.tr(title).toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: scheme.primary,
        ),
      ),
    );
  }

  Widget _buildPluginTile(
    BuildContext context,
    PluginService service,
    PluginDefinition plugin,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = service.isPluginEnabled(plugin);
    return ListTile(
      leading: CircleAvatar(
        child: Icon(
          Icons.extension_outlined,
          color: enabled ? null : scheme.onSurfaceVariant,
        ),
      ),
      title: Text(
        context.tr(plugin.name),
        style: enabled ? null : TextStyle(color: scheme.onSurfaceVariant),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _versionLine(context, plugin),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            _summary(context, plugin),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (!enabled)
            Text(
              context.tr('Nonaktif'),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: scheme.error,
              ),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch(
            value: enabled,
            onChanged: _busy ? null : (value) => _setEnabled(plugin, value),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'detail') {
                _showDetail(plugin);
              } else if (value == 'delete') {
                _removePlugin(plugin);
              }
            },
            itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'detail',
                child: Text(menuContext.tr('Detail')),
              ),
              PopupMenuItem<String>(
                value: 'delete',
                child: Text(
                  menuContext.tr(
                    isBuiltinPluginId(plugin.id) ? 'Uninstal' : 'Hapus',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      onTap: () => _showDetail(plugin),
    );
  }

  String _versionLine(BuildContext context, PluginDefinition plugin) {
    final parts = <String>['v${plugin.version}'];
    if (plugin.author.isNotEmpty) {
      parts.add(plugin.author);
    }
    if (isBuiltinPluginId(plugin.id)) {
      parts.add(context.tr('Bawaan'));
    }
    return parts.join(' · ');
  }

  String _summary(BuildContext context, PluginDefinition plugin) {
    final parts = <String>[];
    if (plugin.themes.isNotEmpty) {
      parts.add(
        context.tr('{count} tema', {'count': plugin.themes.length}),
      );
    }
    if (plugin.snippets.isNotEmpty) {
      parts.add(
        context.tr('{count} snippet', {'count': plugin.snippets.length}),
      );
    }
    if (plugin.templates.isNotEmpty) {
      parts.add(
        context.tr('{count} template', {'count': plugin.templates.length}),
      );
    }
    if (plugin.commands.isNotEmpty) {
      parts.add(
        context.tr('{count} perintah plugin', {
          'count': plugin.commands.length,
        }),
      );
    }
    return parts.join(' · ');
  }

  Future<void> _installBuiltin(PluginDefinition plugin) async {
    if (_busy) {
      return;
    }
    final service = context.read<PluginService>();
    setState(() => _busy = true);
    try {
      final installed = await service.installBuiltin(plugin.id);
      if (mounted) {
        _snack(
          context.tr('Plugin "{name}" terpasang.', {
            'name': context.tr(installed.name),
          }),
        );
      }
    } on PluginFormatException catch (error) {
      if (mounted) {
        _showFormatError(error);
      }
    } catch (error) {
      if (mounted) {
        _snack(
          context.tr('Gagal memasang plugin: {error}', {'error': error}),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _importPlugin() async {
    if (_busy) {
      return;
    }
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: context.tr('Pilih file ZIP plugin'),
      type: FileType.custom,
      allowedExtensions: <String>['zip'],
      withData: true,
    );
    if (result == null || result.files.isEmpty || !mounted) {
      return;
    }
    final picked = result.files.single;
    Uint8List bytes;
    try {
      final data = picked.bytes;
      if (data != null) {
        bytes = data;
      } else if (picked.path != null) {
        bytes = await File(picked.path!).readAsBytes();
      } else {
        throw StateError(context.tr('File ZIP tidak bisa dibaca'));
      }
    } catch (error) {
      if (mounted) {
        _snack(
          context.tr('Gagal memasang plugin: {error}', {'error': error}),
        );
      }
      return;
    }
    if (!mounted) {
      return;
    }

    final DecodedPlugin decoded;
    try {
      decoded = decodePluginArchive(bytes);
    } on PluginFormatException catch (error) {
      _showFormatError(error);
      return;
    }

    final service = context.read<PluginService>();
    if (service.hasPlugin(decoded.definition.id)) {
      final replace = await _confirmReplace(decoded.definition);
      if (replace != true || !mounted) {
        return;
      }
    }

    setState(() => _busy = true);
    try {
      final plugin = await service.installArchive(bytes, replace: true);
      if (mounted) {
        _snack(
          context.tr('Plugin "{name}" terpasang.', {
            'name': context.tr(plugin.name),
          }),
        );
      }
    } on PluginFormatException catch (error) {
      if (mounted) {
        _showFormatError(error);
      }
    } catch (error) {
      if (mounted) {
        _snack(
          context.tr('Gagal memasang plugin: {error}', {'error': error}),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<bool?> _confirmReplace(PluginDefinition plugin) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Timpa plugin?')),
        content: Text(
          dialogContext.tr(
            'Plugin "{name}" sudah terpasang. Versi lama akan diganti.',
            {'name': plugin.name},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Timpa')),
          ),
        ],
      ),
    );
  }

  Future<void> _setEnabled(PluginDefinition plugin, bool enabled) async {
    final service = context.read<PluginService>();
    final settings = context.read<SettingsService>();
    await service.setEnabled(plugin.id, enabled);
    if (!mounted) {
      return;
    }
    if (!enabled && _isUsingPluginTheme(settings, plugin.id)) {
      await settings.setEditorTheme('monokai-sublime');
      if (!mounted) {
        return;
      }
      _snack(context.tr('Tema plugin dikembalikan ke bawaan.'));
    }
  }

  bool _isUsingPluginTheme(SettingsService settings, String pluginId) {
    return settings.editorThemeId.startsWith(
      '$kPluginThemeIdPrefix$pluginId:',
    );
  }

  Future<void> _removePlugin(PluginDefinition plugin) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          dialogContext.tr('Hapus plugin "{name}"?', {
            'name': dialogContext.tr(plugin.name),
          }),
        ),
        content: Text(
          dialogContext.tr(
            'Tema, snippet, dan template dari plugin ini akan dilepas. '
            'File proyek tidak terpengaruh.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final service = context.read<PluginService>();
    final settings = context.read<SettingsService>();
    await service.removePlugin(plugin.id);
    if (_isUsingPluginTheme(settings, plugin.id)) {
      await settings.setEditorTheme('monokai-sublime');
    }
    if (mounted) {
      _snack(
        context.tr('Plugin "{name}" dihapus.', {
          'name': context.tr(plugin.name),
        }),
      );
    }
  }

  Future<void> _removeErrorFolder(PluginLoadError error) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          dialogContext.tr(
            'Hapus folder plugin "{folder}"?',
            {'folder': error.folder},
          ),
        ),
        content: Text(
          dialogContext.tr(
            'Folder plugin rusak akan dihapus dari penyimpanan aplikasi.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await context.read<PluginService>().removeErrorFolder(error.folder);
  }

  void _showDetail(PluginDefinition plugin) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        Widget line(String label, String value) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('$label: $value'),
          );
        }

        Widget section(String title, List<String> items) {
          if (items.isEmpty) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dialogContext.tr(title),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                for (final item in items)
                  Text('• $item', style: const TextStyle(fontSize: 13)),
              ],
            ),
          );
        }

        return AlertDialog(
          title: Text(dialogContext.tr(plugin.name)),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                line('ID', plugin.id),
                line(dialogContext.tr('Versi'), plugin.version),
                if (plugin.author.isNotEmpty)
                  line(dialogContext.tr('Penulis'), plugin.author),
                if (plugin.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(plugin.description),
                ],
                section(
                  'Tema',
                  plugin.themes.map((theme) => theme.name).toList(),
                ),
                section(
                  'Snippet',
                  plugin.snippets
                      .map(
                        (snippet) => '${snippet.label} (${snippet.languageId})',
                      )
                      .toList(),
                ),
                section(
                  'Template',
                  plugin.templates.map((template) => template.name).toList(),
                ),
                section(
                  'Perintah',
                  plugin.commands.map((command) => command.name).toList(),
                ),
                section(
                  'Izin',
                  plugin.permissions
                      .map(
                        (permission) =>
                            dialogContext.tr(pluginPermissionLabel(permission)),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.tr('Tutup')),
            ),
          ],
        );
      },
    );
  }

  void _showFormatHelp() {
    const sample = r'''plugin.json
{
  "id": "com.contoh.senja",
  "name": "Paket Senja",
  "version": "1.0.0",
  "author": "Nama Anda",
  "permissions": ["editor:write", "ui:notify"],
  "contributes": {
    "themes": ["themes/senja.json"],
    "snippets": ["snippets/contoh.json"],
    "templates": ["templates/starter.json"],
    "commands": [
      {
        "id": "urutkan-baris",
        "name": "Urutkan baris",
        "description": "Urutkan baris dokumen A-Z",
        "script": "scripts/urutkan.ncs"
      }
    ]
  }
}

themes/senja.json
{
  "id": "senja",
  "name": "Tema Senja",
  "isDark": true,
  "background": "#1B1B2F",
  "foreground": "#E6E6F0",
  "styles": {
    "keyword": {"color": "#FF7A93", "bold": true},
    "string": {"color": "#A6E3A1"}
  }
}

snippets/contoh.json
{"snippets": [
  {"label": "logx", "body": "console.log($0);", "language": "javascript"}
]}

templates/starter.json
{
  "id": "starter",
  "name": "Starter",
  "folderName": "starter",
  "icon": "code",
  "files": {"index.html": "<h1>Halo</h1>"}
}

scripts/urutkan.ncs
let lines = text.lines();
lines.sort();
editor.selectAll();
editor.replaceSelection(lines.join("\n"));
ui.notify("Baris diurutkan.");''';

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Format plugin')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                dialogContext.tr(
                  'Plugin berisi JSON dan script sandbox Ncode Script (.ncs). '
                  'Script menerima teks, pilihan, bahasa, dan nama file. '
                  'API host (editor, ui, workspace, clipboard) hanya aktif '
                  'sesuai izin di "permissions": editor:write, workspace:read, '
                  'clipboard:write, ui:notify. Tidak ada akses jaringan, '
                  'proses, atau file di luar proyek. Impor sebagai ZIP berisi '
                  'plugin.json di akar atau dalam satu folder.',
                ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                sample,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(dialogContext.tr('Tutup')),
          ),
        ],
      ),
    );
  }

  void _showFormatError(PluginFormatException error) {
    final detail = error.detail;
    final text = detail == null || detail.isEmpty
        ? context.tr(error.message)
        : '${context.tr(error.message)} ($detail)';
    _snack(text);
  }

  void _snack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
