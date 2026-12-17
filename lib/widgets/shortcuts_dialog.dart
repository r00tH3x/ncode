import 'package:flutter/material.dart';

import '../core/i18n.dart';

/// Satu baris pintasan keyboard pada dialog bantuan.
class ShortcutHelpItem {
  const ShortcutHelpItem(this.keys, this.label);

  final String keys;
  final String label;
}

/// Menampilkan dialog daftar pintasan keyboard (hardware keyboard).
Future<void> showShortcutsDialog(
  BuildContext context, {
  required List<ShortcutHelpItem> items,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        title: Text(dialogContext.tr('Pintasan keyboard')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                dialogContext.tr(
                  'Berlaku saat keyboard fisik (Bluetooth/USB) terhubung.',
                ),
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 12),
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Text(
                          item.keys,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(item.label,
                              style: const TextStyle(fontSize: 13)),
                        ),
                      ),
                    ],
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
      );
    },
  );
}
