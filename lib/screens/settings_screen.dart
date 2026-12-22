import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_info.dart';
import '../core/editor_theme.dart';
import '../core/i18n.dart';
import '../core/plugin.dart';
import '../core/settings_search.dart';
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
import 'remote_storage_screen.dart';
import 'snippet_manager_screen.dart';
import 'sqlite_studio_screen.dart';
import 'ssh_connections_screen.dart';
import 'workspaces_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsEntry {
  const _SettingsEntry(this.terms, this.tile);

  final List<String> terms;
  final Widget tile;
}

class _SettingsSectionData {
  const _SettingsSectionData(this.title, this.entries);

  final String title;
  final List<Widget> entries;
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final workspace = context.watch<WorkspaceService>();
    final plugins = context.watch<PluginService>();
    final scheme = Theme.of(context).colorScheme;
    final themes = allEditorThemes(extra: plugins.themes);
    final query = _search.text.trim();

    final sections = <_SettingsSectionData>[];

    void addSection(
      String titleKey,
      String titleText,
      List<_SettingsEntry> entries,
    ) {
      final termsForSection = <String>[titleText, titleKey];
      final visible = query.isEmpty
          ? entries
          : entries
              .where(
                (entry) => settingsMatchesQuery(query, <String>[
                  ...termsForSection,
                  ...entry.terms,
                ]),
              )
              .toList();
      if (visible.isNotEmpty) {
        sections.add(
          _SettingsSectionData(
            titleText,
            visible.map((entry) => entry.tile).toList(growable: false),
          ),
        );
      }
    }

    // Tampilan aplikasi
    addSection(
      'Tampilan aplikasi',
      context.tr('Tampilan aplikasi'),
      <_SettingsEntry>[
        for (final mode in ThemeMode.values)
          _SettingsEntry(
            <String>[
              _modeLabel(context, mode),
              'tema',
              'theme',
              'mode',
            ],
            ListTile(
              leading: Icon(_modeIcon(mode)),
              title: Text(_modeLabel(context, mode)),
              trailing: settings.themeMode == mode
                  ? Icon(Icons.check, color: scheme.primary)
                  : null,
              onTap: () => settings.setThemeMode(mode),
            ),
          ),
      ],
    );

    // Bahasa
    addSection(
      'Bahasa aplikasi',
      context.tr('Bahasa aplikasi'),
      <_SettingsEntry>[
        for (final code in <String>[kSystemLanguage, ...kSupportedLanguages])
          _SettingsEntry(
            <String>[
              _languageLabel(context, code),
              languageName(code),
              'bahasa',
              'language',
            ],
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
          ),
      ],
    );

    // HTTP client
    addSection(
      'HTTP client',
      context.tr('HTTP client'),
      <_SettingsEntry>[
        _SettingsEntry(
          <String>[
            context.tr('Environment HTTP'),
            context.tr('Base URL dan token untuk dev/staging/prod'),
            'http',
            'environment',
          ],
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
        ),
        _SettingsEntry(
          <String>[
            context.tr('Daftar file HTTP'),
            context.tr('Buka dan jalankan file .http di proyek'),
            'http',
            'request',
          ],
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
        ),
      ],
    );

    // Alat proyek
    addSection(
      'Alat proyek',
      context.tr('Alat proyek'),
      <_SettingsEntry>[
        _SettingsEntry(
          <String>[
            context.tr('Git lokal'),
            context.tr(
              'Git lokal berjalan sepenuhnya offline di dalam proyek. Buat commit untuk menyimpan titik pulih, lihat diff, dan kembalikan file ke versi sebelumnya. Tidak perlu akun.',
            ),
            'git',
            'clone',
            'commit',
          ],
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
        ),
        _SettingsEntry(
          <String>[
            context.tr('SQLite Studio'),
            context.tr('Lihat dan ubah database SQLite di proyek'),
            'database',
            'sqlite',
          ],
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
        ),
        _SettingsEntry(
          <String>[
            context.tr('SSH / SFTP'),
            context.tr('Kelola koneksi dan profil SSH / SFTP'),
            'ssh',
            'sftp',
          ],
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
        ),
        _SettingsEntry(
          <String>[
            context.tr('FTP / WebDAV'),
            context.tr(
              'Kelola profil FTP, FTPS, dan WebDAV untuk transfer file',
            ),
            'ftp',
            'webdav',
            'sftp',
            'remote',
          ],
          ListTile(
            leading: const Icon(Icons.cloud_queue_outlined),
            title: Text(context.tr('FTP / WebDAV')),
            subtitle: Text(
              context.tr(
                'Kelola profil FTP, FTPS, dan WebDAV untuk transfer file',
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const RemoteStorageScreen(),
              ),
            ),
          ),
        ),
        _SettingsEntry(
          <String>[
            context.tr('Snippet saya'),
            context.tr('Kelola snippet pribadi untuk autocomplete'),
            'snippet',
          ],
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
        ),
      ],
    );

    // Server
    addSection(
      'Server',
      context.tr('Server'),
      <_SettingsEntry>[
        _SettingsEntry(
          <String>[
            context.tr('Dynamic dev server'),
            context.tr(
              'Serve proyek, fallback SPA, reverse proxy, auth, log request',
            ),
            'dev',
            'proxy',
          ],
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
        ),
      ],
    );

    // Editor
    addSection(
      'Editor',
      context.tr('Editor'),
      <_SettingsEntry>[
        _SettingsEntry(
          <String>[
            context.tr('Autocomplete'),
            context.tr(
              'Saran kata kunci, tag HTML, dan snippet saat mengetik',
            ),
            'autocomplete',
            'saran',
          ],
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
        ),
        _SettingsEntry(
          <String>[
            context.tr('Nomor baris'),
            context.tr('Tampilkan nomor baris di tepi kiri editor'),
            'line',
            'gutter',
          ],
          SwitchListTile(
            secondary: const Icon(Icons.format_list_numbered),
            title: Text(context.tr('Nomor baris')),
            subtitle: Text(
              context.tr('Tampilkan nomor baris di tepi kiri editor'),
            ),
            value: settings.showLineNumbers,
            onChanged: (value) => settings.setLineNumbers(value),
          ),
        ),
        _SettingsEntry(
          <String>[
            context.tr('Word wrap'),
            context.tr('Baris panjang turun ke baris berikutnya'),
            'wrap',
          ],
          SwitchListTile(
            secondary: const Icon(Icons.wrap_text),
            title: Text(context.tr('Word wrap')),
            subtitle: Text(
              context.tr('Baris panjang turun ke baris berikutnya'),
            ),
            value: settings.wordWrap,
            onChanged: (value) => settings.setWordWrap(value),
          ),
        ),
        _SettingsEntry(
          <String>[
            context.tr('Ukuran font: {size} pt', {
              'size': settings.fontSize.round(),
            }),
            'font',
            'ukuran',
          ],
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
        ),
      ],
    );

    // Tema editor
    addSection(
      'Tema editor',
      context.tr('Tema editor'),
      <_SettingsEntry>[
        for (final option in themes)
          _SettingsEntry(
            <String>[
              context.tr(option.label),
              option.label,
              option.isDark
                  ? context.tr('Tema gelap')
                  : context.tr('Tema terang'),
              'tema',
              'color',
              'theme',
            ],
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
          ),
      ],
    );

    // Plugin
    addSection(
      'Plugin',
      context.tr('Plugin'),
      <_SettingsEntry>[
        _SettingsEntry(
          <String>[
            context.tr('Kelola plugin'),
            context.tr('{count} plugin aktif', {
              'count': plugins.enabledPlugins.length,
            }),
            'plugin',
            'ekstensi',
          ],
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
        ),
      ],
    );

    // Workspace
    addSection(
      'Workspace',
      context.tr('Workspace'),
      <_SettingsEntry>[
        _SettingsEntry(
          <String>[
            context.tr('Proyek'),
            context.tr('Aktif: {name}', {
              'name': workspace.activeWorkspaceName,
            }),
            'project',
            'workspace',
          ],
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
        ),
        _SettingsEntry(
          <String>[
            context.tr('Proyek dari template'),
            context.tr('Buat proyek baru dari template bawaan atau plugin'),
            'template',
          ],
          ListTile(
            leading: const Icon(Icons.auto_awesome_mosaic_outlined),
            title: Text(context.tr('Proyek dari template')),
            subtitle: Text(
              context.tr('Buat proyek baru dari template bawaan atau plugin'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => newProjectFromTemplate(context),
          ),
        ),
        _SettingsEntry(
          <String>[context.tr('Impor folder'), 'impor', 'import', 'folder'],
          ListTile(
            leading: const Icon(Icons.drive_folder_upload_outlined),
            title: Text(context.tr('Impor folder')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => importProjectFolder(context),
          ),
        ),
        _SettingsEntry(
          <String>[context.tr('Impor file'), 'impor', 'import', 'file'],
          ListTile(
            leading: const Icon(Icons.note_add_outlined),
            title: Text(context.tr('Impor file')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => importProjectFiles(context),
          ),
        ),
        _SettingsEntry(
          <String>[context.tr('Impor ZIP'), 'impor', 'import', 'zip'],
          ListTile(
            leading: const Icon(Icons.folder_zip_outlined),
            title: Text(context.tr('Impor ZIP')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => importProjectZip(context),
          ),
        ),
        _SettingsEntry(
          <String>[context.tr('Ekspor ZIP'), 'ekspor', 'export', 'zip'],
          ListTile(
            leading: const Icon(Icons.archive_outlined),
            title: Text(context.tr('Ekspor ZIP')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => exportProjectZip(context),
          ),
        ),
        _SettingsEntry(
          <String>[
            context.tr('Rapikan seluruh proyek'),
            context.tr('Format file proyek yang didukung sekaligus'),
            'format',
            'rapikan',
          ],
          ListTile(
            leading: const Icon(Icons.auto_fix_high_outlined),
            title: Text(context.tr('Rapikan seluruh proyek')),
            subtitle: Text(
              context.tr('Format file proyek yang didukung sekaligus'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => formatProjectWithConfirmation(context),
          ),
        ),
        _SettingsEntry(
          <String>[
            context.tr('Buat proyek contoh'),
            workspace.rootPath,
            'contoh',
            'sample',
          ],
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
        ),
      ],
    );

    // Tentang
    addSection(
      'Tentang',
      context.tr('Tentang'),
      <_SettingsEntry>[
        _SettingsEntry(
          <String>[
            context.tr('Versi {version}', {'version': kAppVersion}),
            context.tr(kAppTagline),
            kAppName,
            'versi',
            'version',
            'about',
          ],
          const _AboutCard(),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Pengaturan'))),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: TextField(
              controller: _search,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: context.tr('Cari pengaturan…'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: context.tr('Hapus pencarian'),
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                      ),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: sections.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        context.tr('Tidak ada pengaturan yang cocok'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 40),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: <Widget>[
                      for (var index = 0; index < sections.length; index++) ...[
                        _SectionTitle(sections[index].title),
                        ...sections[index].entries,
                        if (index < sections.length - 1) const Divider(),
                      ],
                    ],
                  ),
          ),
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
