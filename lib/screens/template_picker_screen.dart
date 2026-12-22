import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../services/plugin_service.dart';
import '../services/template_service.dart';

/// Menampilkan daftar template proyek dan mengembalikan pilihan pengguna.
Future<ProjectTemplate?> showTemplatePicker(BuildContext context) {
  final pluginService = context.read<PluginService>();
  final templates = <ProjectTemplate>[
    ...kProjectTemplates,
    for (final plugin in pluginService.enabledPlugins)
      for (final template in plugin.templates)
        ProjectTemplate(
          id: plugin.templateGlobalId(template.id),
          name: template.name,
          description: template.description,
          folderName: template.folderName,
          icon: template.icon,
          files: template.files
              .map((file) => TemplateFile(file.path, file.content))
              .toList(growable: false),
        ),
  ];
  return showModalBottomSheet<ProjectTemplate>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                sheetContext.tr('Proyek baru dari template'),
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                sheetContext.tr(
                  'Template membuat folder baru di dalam workspace. '
                  'File yang ada tidak akan tertimpa.',
                ),
                style: TextStyle(
                  color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                itemCount: templates.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final template = templates[index];
                  return ListTile(
                    leading: CircleAvatar(
                      child: Icon(templateIcon(template.icon)),
                    ),
                    title: Text(context.tr(template.name)),
                    subtitle: Text(context.tr(template.description)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).pop(template),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Memetakan nama ikon di service ke ikon Material.
IconData templateIcon(String name) {
  switch (name) {
    case 'language':
      return Icons.language;
    case 'rocket_launch':
      return Icons.rocket_launch_outlined;
    case 'article':
      return Icons.article_outlined;
    case 'terminal':
      return Icons.terminal;
    case 'dns':
      return Icons.dns_outlined;
    case 'storage':
      return Icons.storage_outlined;
    case 'phone_android':
      return Icons.phone_android;
    case 'code':
      return Icons.code;
    case 'extension':
      return Icons.extension_outlined;
    case 'store':
      return Icons.storefront_outlined;
    case 'restaurant':
      return Icons.restaurant_outlined;
    case 'school':
      return Icons.school_outlined;
    default:
      return Icons.folder_outlined;
  }
}
