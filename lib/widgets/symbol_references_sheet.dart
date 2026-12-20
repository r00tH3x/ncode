import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/symbol_references.dart';

/// Menampilkan daftar referensi simbol dan mengembalikan lokasi yang dipilih.
Future<SymbolReference?> showSymbolReferencesSheet(
  BuildContext context, {
  required ReferenceSearchResult result,
  required String currentLabel,
}) {
  return showModalBottomSheet<SymbolReference>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      final grouped = <String, List<SymbolReference>>{};
      for (final reference in result.references) {
        grouped.putIfAbsent(reference.path, () => <SymbolReference>[]).add(
              reference,
            );
      }
      // Header file dan barisnya diratakan supaya ListView.builder tetap
      // ringan walau referensi mencapai ribuan.
      final rows = <Object>[];
      for (final entry in grouped.entries) {
        rows.add(entry.key);
        rows.addAll(entry.value);
      }

      String labelFor(String path) =>
          path == kCurrentFileReferencePath ? currentLabel : path;

      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text(
                  sheetContext.tr('Referensi "{name}" ({count})', {
                    'name': result.target.name,
                    'count': result.references.length,
                  }),
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  sheetContext
                      .tr('Pilih kemunculan untuk melompat ke lokasinya.'),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    if (row is String) {
                      final count = grouped[row]!.length;
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                        child: Row(
                          children: [
                            Icon(
                              Icons.insert_drive_file_outlined,
                              size: 16,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                labelFor(row),
                                style: TextStyle(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              '$count',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    final reference = row as SymbolReference;
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.code, size: 20),
                      title: Text(
                        reference.preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(
                        sheetContext.tr('Baris {line}, kolom {column}', {
                          'line': reference.line,
                          'column': reference.column,
                        }),
                      ),
                      trailing: reference.isDeclaration
                          ? Chip(
                              label: Text(sheetContext.tr('Deklarasi')),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            )
                          : null,
                      onTap: () => Navigator.of(sheetContext).pop(reference),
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
