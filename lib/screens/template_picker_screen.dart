import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../services/template_service.dart';

/// Menampilkan daftar template proyek dan mengembalikan pilihan pengguna.
Future<ProjectTemplate?> showTemplatePicker(BuildContext context) {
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
                itemCount: kProjectTemplates.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final template = kProjectTemplates[index];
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
    case 'phone_android':
      return Icons.phone_android;
    default:
      return Icons.folder_outlined;
  }
}
