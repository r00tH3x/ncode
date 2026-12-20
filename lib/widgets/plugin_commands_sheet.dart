import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/plugin.dart';
import '../services/plugin_service.dart';

/// Menampilkan daftar perintah plugin aktif dan mengembalikan pilihan pengguna.
Future<PluginCommandEntry?> showPluginCommandsSheet(
  BuildContext context,
  List<PluginCommandEntry> commands,
) {
  return showModalBottomSheet<PluginCommandEntry>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.65,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text(
                  sheetContext.tr('Perintah plugin'),
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  sheetContext.tr(
                    'Dijalankan di sandbox tanpa jaringan; file proyek hanya '
                    'bisa dibaca bila plugin diizinkan.',
                  ),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
              Expanded(
                child: commands.isEmpty
                    ? Center(
                        child: Text(
                          sheetContext.tr('Tidak ada perintah plugin aktif.'),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                        itemCount: commands.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final entry = commands[index];
                          final command = entry.command;
                          final pluginName = context.tr(entry.pluginName);
                          final description = context.tr(command.description);
                          final permissionText = entry.permissions
                              .map(
                                (permission) => context.tr(
                                  pluginPermissionLabel(permission),
                                ),
                              )
                              .join(', ');
                          final baseDetails = description.isEmpty
                              ? pluginName
                              : '$pluginName · $description';
                          final details = permissionText.isEmpty
                              ? baseDetails
                              : '$baseDetails · $permissionText';
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: scheme.primaryContainer,
                              foregroundColor: scheme.onPrimaryContainer,
                              child: const Icon(Icons.code),
                            ),
                            title: Text(context.tr(command.name)),
                            subtitle: Text(
                              details,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.play_arrow_rounded),
                            onTap: () => Navigator.of(sheetContext).pop(entry),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
