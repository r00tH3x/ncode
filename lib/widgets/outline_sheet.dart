import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../services/outline_service.dart';

/// Menampilkan daftar simbol dokumen. Ketuk satu simbol untuk melompat
/// ke barisnya.
Future<void> showOutlineSheet(
  BuildContext context, {
  required String fileName,
  required List<OutlineSymbol> symbols,
  required ValueChanged<OutlineSymbol> onSelected,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;

      return SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.72,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Row(
                children: [
                  Icon(Icons.list_alt, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sheetContext.tr('Outline dokumen'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          sheetContext.tr('{name} · {count} simbol', {
                            'name': fileName,
                            'count': symbols.length,
                          }),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: symbols.isEmpty
                  ? const _EmptyOutline()
                  : ListView.builder(
                      itemCount: symbols.length,
                      itemBuilder: (context, index) {
                        final symbol = symbols[index];
                        final color = _colorFor(symbol.kind, scheme);
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.only(
                            left: 16 + symbol.depth * 16,
                            right: 16,
                          ),
                          leading: Icon(
                            _iconFor(symbol.kind),
                            size: 20,
                            color: color,
                          ),
                          title: Text(
                            symbol.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: Text(
                            '${sheetContext.tr('Baris {line}', {
                                  'line': symbol.line,
                                })}'
                            '${symbol.detail.isEmpty ? '' : ' · ${sheetContext.tr(symbol.detail)}'}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            onSelected(symbol);
                          },
                        );
                      },
                    ),
            ),
            if (symbols.isNotEmpty)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Text(
                    sheetContext.tr('Ketuk simbol untuk melompat ke barisnya.'),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

IconData _iconFor(OutlineKind kind) {
  switch (kind) {
    case OutlineKind.classType:
      return Icons.class_outlined;
    case OutlineKind.function:
      return Icons.functions;
    case OutlineKind.heading:
      return Icons.title;
    case OutlineKind.selector:
      return Icons.tag;
    case OutlineKind.element:
      return Icons.code;
    case OutlineKind.key:
      return Icons.data_object;
    case OutlineKind.module:
      return Icons.account_tree_outlined;
  }
}

Color _colorFor(OutlineKind kind, ColorScheme scheme) {
  switch (kind) {
    case OutlineKind.classType:
      return scheme.tertiary;
    case OutlineKind.function:
      return scheme.primary;
    case OutlineKind.heading:
      return const Color(0xFF60A5FA);
    case OutlineKind.selector:
      return const Color(0xFF38BDF8);
    case OutlineKind.element:
      return const Color(0xFF34D399);
    case OutlineKind.key:
      return const Color(0xFFFBC02D);
    case OutlineKind.module:
      return const Color(0xFFF472B6);
  }
}

class _EmptyOutline extends StatelessWidget {
  const _EmptyOutline();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.list_alt, size: 44, color: scheme.outline),
            const SizedBox(height: 10),
            Text(
              context.tr('Belum ada simbol yang terdeteksi'),
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(
                'Outline membaca heading, class, fungsi, selector CSS, '
                'dan key JSON dari dokumen ini.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
