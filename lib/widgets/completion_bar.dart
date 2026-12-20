import 'package:flutter/material.dart';

import '../autocomplete/models.dart';
import '../core/i18n.dart';

/// Bar saran autocomplete yang muncul di atas keyboard.
class CompletionBar extends StatelessWidget {
  const CompletionBar({
    super.key,
    required this.items,
    required this.onSelected,
    required this.onDismiss,
  });

  final List<CompletionItem> items;
  final ValueChanged<CompletionItem> onSelected;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: scheme.surfaceContainerHighest,
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return _CompletionChip(
                    item: item,
                    onTap: () => onSelected(item),
                  );
                },
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              tooltip: context.tr('Tutup saran'),
              onPressed: onDismiss,
            ),
          ],
        ),
      ),
    );
  }
}

class _CompletionChip extends StatelessWidget {
  const _CompletionChip({required this.item, required this.onTap});

  final CompletionItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = _colorFor(scheme);

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_iconFor(), size: 15, color: color),
              const SizedBox(width: 6),
              Text(
                item.label,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconFor() {
    switch (item.kind) {
      case CompletionKind.snippet:
        return Icons.data_object;
      case CompletionKind.tag:
        return Icons.code;
      case CompletionKind.attribute:
        return Icons.tune;
      case CompletionKind.property:
        return Icons.tune;
      case CompletionKind.word:
        return Icons.text_fields;
      case CompletionKind.symbol:
        return Icons.functions;
      case CompletionKind.file:
        return Icons.insert_drive_file_outlined;
      case CompletionKind.selector:
        return Icons.tag;
      case CompletionKind.keyword:
        return Icons.key;
    }
  }

  Color _colorFor(ColorScheme scheme) {
    switch (item.kind) {
      case CompletionKind.snippet:
        return const Color(0xFF22C55E);
      case CompletionKind.tag:
        return const Color(0xFF38BDF8);
      case CompletionKind.attribute:
      case CompletionKind.property:
        return const Color(0xFFF59E0B);
      case CompletionKind.word:
        return scheme.onSurfaceVariant;
      case CompletionKind.symbol:
        return const Color(0xFF60A5FA);
      case CompletionKind.file:
        return const Color(0xFF34D399);
      case CompletionKind.selector:
        return const Color(0xFFF472B6);
      case CompletionKind.keyword:
        return const Color(0xFFA78BFA);
    }
  }
}
