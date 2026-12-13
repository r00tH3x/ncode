import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_info.dart';
import '../core/editor_theme.dart';
import '../services/settings_service.dart';
import '../services/workspace_service.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final workspace = context.read<WorkspaceService>();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const _SectionTitle('Tampilan aplikasi'),
          for (final mode in ThemeMode.values)
            ListTile(
              leading: Icon(_modeIcon(mode)),
              title: Text(_modeLabel(mode)),
              trailing: settings.themeMode == mode
                  ? Icon(Icons.check, color: scheme.primary)
                  : null,
              onTap: () => settings.setThemeMode(mode),
            ),
          const Divider(),
          const _SectionTitle('Editor'),
          SwitchListTile(
            secondary: const Icon(Icons.auto_awesome),
            title: const Text('Autocomplete'),
            subtitle: const Text(
              'Saran kata kunci, tag HTML, dan snippet saat mengetik',
            ),
            value: settings.showAutocomplete,
            onChanged: (value) => settings.setAutocomplete(value),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.format_list_numbered),
            title: const Text('Nomor baris'),
            subtitle: const Text('Tampilkan nomor baris di tepi kiri editor'),
            value: settings.showLineNumbers,
            onChanged: (value) => settings.setLineNumbers(value),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.wrap_text),
            title: const Text('Word wrap'),
            subtitle: const Text('Baris panjang turun ke baris berikutnya'),
            value: settings.wordWrap,
            onChanged: (value) => settings.setWordWrap(value),
          ),
          ListTile(
            leading: const Icon(Icons.format_size),
            title: Text('Ukuran font: ${settings.fontSize.round()} pt'),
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
          const _SectionTitle('Tema editor'),
          for (final option in kEditorThemes)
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
              title: Text(option.label),
              subtitle: Text(option.isDark ? 'Tema gelap' : 'Tema terang'),
              trailing: settings.editorThemeId == option.id
                  ? Icon(Icons.check, color: scheme.primary)
                  : null,
              onTap: () => settings.setEditorTheme(option.id),
            ),
          const Divider(),
          const _SectionTitle('Workspace'),
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: const Text('Buat proyek contoh'),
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
                const SnackBar(content: Text('Proyek contoh berhasil dibuat')),
              );
            },
          ),
          const Divider(),
          const _SectionTitle('Tentang'),
          const _AboutCard(),
        ],
      ),
    );
  }

  String _modeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return 'Ikuti sistem';
      case ThemeMode.light:
        return 'Terang';
      case ThemeMode.dark:
        return 'Gelap';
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
                    'Versi $kAppVersion',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    kAppTagline,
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
