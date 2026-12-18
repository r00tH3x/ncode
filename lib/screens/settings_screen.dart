import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_info.dart';
import '../core/editor_theme.dart';
import '../core/i18n.dart';
import '../core/plugin.dart';
import '../services/plugin_service.dart';
import '../services/settings_service.dart';
import '../services/workspace_service.dart';
import 'dev_server_screen.dart';
import 'git_screen.dart';
import 'http_environments_screen.dart';
import 'http_files_screen.dart';
import 'plugin_manager_screen.dart';
import 'project_actions.dart';
import 'project_format_action.dart';
import 'snippet_manager_screen.dart';
import 'sqlite_studio_screen.dart';
import 'ssh_connections_screen.dart';
import 'workspaces_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final workspace = context.watch<WorkspaceService>();
    final plugins = context.watch<PluginService>();
    final scheme = Theme.of(context).colorScheme;
    final themes = allEditorThemes(extra: plugins.themes);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Pengaturan'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          _SectionTitle(context.tr('Tampilan aplikasi')),
          for (final mode in ThemeMode.values)
            ListTile(
              leading: Icon(_modeIcon(mode)),
              title: Text(_modeLabel(context, mode)),
              trailing: settings.themeMode == mode
                  ? Icon(Icons.check, color: scheme.primary)
                  : null,
              onTap: () => settings.setThemeMode(mode),
            ),
          const Divider(),
          _SectionTitle(context.tr('Bahasa aplikasi')),
          for (final code in <String>[kSystemLanguage, ...kSupportedLanguages])
            ListTile(
              leading: Icon(
                code == kSystemLanguage ? Icons.translate : Icons.language,
              ),
              title: Text(_languageLabel(context, code)),
              subtitle: code == kSystemLanguage
                  ? Text(
                      context.strings.isIndonesian
                          ? 'Saat ini: Bahasa Indonesia'
                          : 'Currently: English',
                    )
                  : null,
              trailing: settings.language == code
                  ? Icon(Icons.check, color: scheme.primary)
                  : null,
              onTap: () => settings.setLanguage(code),
            ),
          const Divider(),
          _SectionTitle(context.tr('HTTP client')),
          ListTile(
            leading: const Icon(Icons.lan_outlined),
            title: Text(context.tr('Environment HTTP')),
            subtitle: Text(
              context.tr('Base URL dan token untuk dev/staging/prod'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const HttpEnvironmentsScreen(),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.http_outlined),
            title: Text(context.tr('Daftar file HTTP')),
            subtitle: Text(
              context.tr('Buka dan jalankan file .http di proyek'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const HttpFilesScreen(),
              ),
            ),
          ),
          const Divider(),
          _SectionTitle(context.tr('Alat proyek')),
          ListTile(
            leading: const Icon(Icons.account_tree_outlined),
            title: Text(context.tr('Git lokal')),
            subtitle: Text(
              context.tr(
                'Git lokal berjalan sepenuhnya offline di dalam proyek. Buat commit untuk menyimpan titik pulih, lihat diff, dan kembalikan file ke versi sebelumnya. Tidak perlu akun.',
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const GitScreen(),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.storage_outlined),
            title: Text(context.tr('SQLite Studio')),
            subtitle: Text(
              context.tr('Lihat dan ubah database SQLite di proyek'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SqliteStudioScreen(
                  projectRoot: workspace.rootPath,
                  projectName: workspace.activeWorkspaceName,
                ),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.terminal_outlined),
            title: Text(context.tr('SSH / SFTP')),
            subtitle: Text(
              context.tr('Kelola koneksi dan profil SSH / SFTP'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SshConnectionsScreen(),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.code_outlined),
            title: Text(context.tr('Snippet saya')),
            subtitle: Text(
              context.tr('Kelola snippet pribadi untuk autocomplete'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SnippetManagerScreen(),
              ),
            ),
          ),
          const Divider(),
          _SectionTitle(context.tr('Server')),
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: Text(context.tr('Dynamic dev server')),
            subtitle: Text(
              context.tr(
                'Serve proyek, fallback SPA, reverse proxy, auth, log request',
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              final id = workspace.activeId;
              if (id == null) {
                return;
              }
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DevServerScreen(
                    workspaceId: id,
                    projectName: workspace.activeWorkspaceName,
                    projectRoot: workspace.rootPath,
                  ),
                ),
              );
            },
          ),
          const Divider(),
          _SectionTitle(context.tr('Editor')),
          SwitchListTile(
            secondary: const Icon(Icons.auto_awesome),
            title: Text(context.tr('Autocomplete')),
            subtitle: Text(
              context.tr(
                'Saran kata kunci, tag HTML, dan snippet saat mengetik',
              ),
            ),
            value: settings.showAutocomplete,
            onChanged: (value) => settings.setAutocomplete(value),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.format_list_numbered),
            title: Text(context.tr('Nomor baris')),
            subtitle: Text(
              context.tr('Tampilkan nomor baris di tepi kiri editor'),
            ),
            value: settings.showLineNumbers,
            onChanged: (value) => settings.setLineNumbers(value),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.wrap_text),
            title: Text(context.tr('Word wrap')),
            subtitle: Text(
              context.tr('Baris panjang turun ke baris berikutnya'),
            ),
            value: settings.wordWrap,
            onChanged: (value) => settings.setWordWrap(value),
          ),
          ListTile(
            leading: const Icon(Icons.format_size),
            title: Text(
              context.tr('Ukuran font: {size} pt', {
                'size': settings.fontSize.round(),
              }),
            ),
            subtitle: Slider(
              value: settings.fontSize,
              min: 10,
              max: 26,
              divisions: 16,
              label: settings.fontSize.round().toString(),
              onChanged: (value) => settings.setFontSize(value),
            ),
          ),
          const Divider(),
          _SectionTitle(context.tr('Tema editor')),
          for (final option in themes)
            ListTile(
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: option.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Center(
                  child: Text(
                    'Aa',
                    style: TextStyle(
                      color: option.foreground,
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              title: Text(context.tr(option.label)),
              subtitle: Text(
                option.id.startsWith(kPluginThemeIdPrefix)
                    ? '${context.tr(option.isDark ? 'Tema gelap' : 'Tema terang')} · ${context.tr('Plugin')}'
                    : context.tr(option.isDark ? 'Tema gelap' : 'Tema terang'),
              ),
              trailing: settings.editorThemeId == option.id
                  ? Icon(Icons.check, color: scheme.primary)
                  : null,
              onTap: () => settings.setEditorTheme(option.id),
            ),
          const Divider(),
          _SectionTitle(context.tr('Plugin')),
          ListTile(
            leading: const Icon(Icons.extension_outlined),
            title: Text(context.tr('Kelola plugin')),
            subtitle: Text(
              context.tr('{count} plugin aktif', {
                'count': plugins.enabledPlugins.length,
              }),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const PluginManagerScreen(),
              ),
            ),
          ),
          const Divider(),
          _SectionTitle(context.tr('Workspace')),
          ListTile(
            leading: const Icon(Icons.folder_copy_outlined),
            title: Text(context.tr('Proyek')),
            subtitle: Text(
              context.tr('Aktif: {name}', {
                'name': workspace.activeWorkspaceName,
              }),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const WorkspacesScreen(),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.auto_awesome_mosaic_outlined),
            title: Text(context.tr('Proyek dari template')),
            subtitle: Text(
              context.tr('Buat proyek baru dari template bawaan atau plugin'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => newProjectFromTemplate(context),
          ),
          ListTile(
            leading: const Icon(Icons.drive_folder_upload_outlined),
            title: Text(context.tr('Impor folder')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => importProjectFolder(context),
          ),
          ListTile(
            leading: const Icon(Icons.note_add_outlined),
            title: Text(context.tr('Impor file')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => importProjectFiles(context),
          ),
          ListTile(
            leading: const Icon(Icons.folder_zip_outlined),
            title: Text(context.tr('Impor ZIP')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => importProjectZip(context),
          ),
          ListTile(
            leading: const Icon(Icons.archive_outlined),
            title: Text(context.tr('Ekspor ZIP')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => exportProjectZip(context),
          ),
          ListTile(
            leading: const Icon(Icons.auto_fix_high_outlined),
            title: Text(context.tr('Rapikan seluruh proyek')),
            subtitle: Text(
              context.tr('Format file proyek yang didukung sekaligus'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => formatProjectWithConfirmation(context),
          ),
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: Text(context.tr('Buat proyek contoh')),
            subtitle: Text(
              workspace.rootPath,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () async {
              await workspace.createSampleProject();
              if (!context.mounted) {
                return;
              }
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    context.tr('Proyek contoh berhasil dibuat'),
                  ),
                ),
              );
            },
          ),
          const Divider(),
          _SectionTitle(context.tr('Tentang')),
          const _AboutCard(),
        ],
      ),
    );
  }

  String _languageLabel(BuildContext context, String code) {
    if (code == kSystemLanguage) {
      return context.tr('Ikuti bahasa perangkat');
    }
    return languageName(code);
  }

  String _modeLabel(BuildContext context, ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return context.tr('Ikuti sistem');
      case ThemeMode.light:
        return context.tr('Terang');
      case ThemeMode.dark:
        return context.tr('Gelap');
    }
  }

  IconData _modeIcon(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return Icons.brightness_auto_outlined;
      case ThemeMode.light:
        return Icons.light_mode_outlined;
      case ThemeMode.dark:
        return Icons.dark_mode_outlined;
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: scheme.primary,
        ),
      ),
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withOpacity(0.5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant.withOpacity(0.6)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.asset(
                'assets/branding/logo.png',
                width: 60,
                height: 60,
                filterQuality: FilterQuality.medium,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    kAppName,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.tr('Versi {version}', {'version': kAppVersion}),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr(kAppTagline),
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
