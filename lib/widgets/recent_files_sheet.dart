import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/file_icons.dart';
import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/recent_files.dart';
import '../services/recent_files_service.dart';

/// Menampilkan daftar "Terakhir dibuka" dalam bottom sheet.
///
/// [onOpen] dipanggil setelah sheet ditutup, jadi pemanggil bebas membuka
/// editor tanpa konflik navigasi.
Future<void> showRecentFilesSheet(
  BuildContext context, {
  required Future<void> Function(RecentFile file) onOpen,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      final recent = sheetContext.watch<RecentFilesService>();
      final scheme = Theme.of(sheetContext).colorScheme;
      final height =
          (MediaQuery.sizeOf(sheetContext).height * 0.7).clamp(280.0, 640.0);
      final files = recent.files;

      return SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Row(
                children: [
                  Icon(Icons.history, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      sheetContext.tr('Terakhir dibuka'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (files.isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        await recent.clear();
                      },
                      child: Text(sheetContext.tr('Bersihkan')),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: files.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          sheetContext.tr(
                            'Belum ada file yang dibuka.\n'
                            'File yang Anda buka akan muncul di sini.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: files.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (itemContext, index) {
                        final file = files[index];
                        final icon = fileTypeIconForPath(
                          file.path,
                          fallbackColor: scheme.primary,
                        );
                        return ListTile(
                          leading: Icon(icon.icon, color: icon.color),
                          title: Text(
                            baseNameOf(file.path),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            file.path,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Text(
                            formatRelativeTime(
                              file.openedAt,
                              languageCode: sheetContext.strings.languageCode,
                            ),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          onTap: () async {
                            Navigator.of(sheetContext).pop();
                            await onOpen(file);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      );
    },
  );
}
