import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/sqlite_studio.dart';

/// Teks lengkap satu nilai sel untuk dialog detail / salin.
String sqliteFullValueText(Object? value) {
  if (value == null) {
    return 'NULL';
  }
  if (value is Uint8List) {
    const maxBytes = 4096;
    final buffer = StringBuffer('BLOB ${value.length} B');
    if (value.isNotEmpty) {
      buffer.write('\n');
      final limit = value.length < maxBytes ? value.length : maxBytes;
      for (var i = 0; i < limit; i++) {
        if (i > 0) {
          buffer.write(i % 16 == 0 ? '\n' : ' ');
        }
        buffer.write(value[i].toRadixString(16).padLeft(2, '0'));
      }
      if (value.length > maxBytes) {
        buffer.write('\n…');
      }
    }
    return buffer.toString();
  }
  return '$value';
}

void showSqliteCellDialog(
  BuildContext context, {
  required String column,
  required Object? value,
}) {
  final text = sqliteFullValueText(value);
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(column),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 360),
        child: SingleChildScrollView(
          child: SelectableText(
            text,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
            Navigator.of(dialogContext).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.tr('Nilai disalin'))),
            );
          },
          child: Text(dialogContext.tr('Salin')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(dialogContext.tr('Tutup')),
        ),
      ],
    ),
  );
}

/// Grid data SQLite yang bisa digeser mendatar dan vertikal.
class SqliteDataGrid extends StatefulWidget {
  const SqliteDataGrid({
    super.key,
    required this.columns,
    required this.rows,
    this.onRowTap,
    this.emptyLabel,
  });

  final List<String> columns;
  final List<List<Object?>> rows;

  /// Kalau diisi, ketuk baris memanggil callback ini (dipakai penjelajah
  /// tabel). Kalau kosong, ketuk sel membuka dialog nilai lengkap.
  final void Function(int index)? onRowTap;
  final String? emptyLabel;

  @override
  State<SqliteDataGrid> createState() => _SqliteDataGridState();
}

class _SqliteDataGridState extends State<SqliteDataGrid> {
  final ScrollController _vertical = ScrollController();
  final ScrollController _horizontal = ScrollController();

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final columns = widget.columns;
    if (columns.isEmpty) {
      return Center(
        child: Text(
          widget.emptyLabel ?? context.tr('Tidak ada kolom'),
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        const minColumnWidth = 150.0;
        final columnWidth =
            columns.length * minColumnWidth < constraints.maxWidth
                ? constraints.maxWidth / columns.length
                : minColumnWidth;
        final totalWidth = columnWidth * columns.length;
        return SingleChildScrollView(
          controller: _horizontal,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: totalWidth,
            height: constraints.maxHeight,
            child: Column(
              children: <Widget>[
                Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    border: Border(
                      bottom: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      for (final column in columns)
                        SizedBox(
                          width: columnWidth,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                column,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: widget.rows.isEmpty
                      ? Center(
                          child: Text(
                            widget.emptyLabel ?? context.tr('Tidak ada baris'),
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        )
                      : Scrollbar(
                          controller: _vertical,
                          child: ListView.builder(
                            controller: _vertical,
                            itemCount: widget.rows.length,
                            itemBuilder: (context, index) {
                              final row = widget.rows[index];
                              return InkWell(
                                onTap: () {
                                  final onRowTap = widget.onRowTap;
                                  if (onRowTap != null) {
                                    onRowTap(index);
                                  }
                                },
                                child: Container(
                                  height: 42,
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: scheme.outlineVariant
                                            .withOpacity(0.5),
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: <Widget>[
                                      for (var column = 0;
                                          column < columns.length;
                                          column++)
                                        _buildCell(
                                          context,
                                          index,
                                          column,
                                          column < row.length
                                              ? row[column]
                                              : null,
                                          columnWidth,
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCell(
    BuildContext context,
    int rowIndex,
    int columnIndex,
    Object? value,
    double width,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isNull = value == null;
    final isBlob = value is Uint8List;
    final text = formatSqliteValue(value, maxLength: 120);
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12.5,
            fontStyle: isNull || isBlob ? FontStyle.italic : FontStyle.normal,
            color:
                isNull || isBlob ? scheme.onSurfaceVariant : scheme.onSurface,
          ),
        ),
      ),
    );
    return SizedBox(
      width: width,
      child: widget.onRowTap != null
          ? child
          : InkWell(
              onTap: () => showSqliteCellDialog(
                context,
                column: widget.columns[columnIndex],
                value: value,
              ),
              child: child,
            ),
    );
  }
}

/// Kotak status hasil query (jumlah baris, waktu, terpotong atau tidak).
class SqliteResultSummary extends StatelessWidget {
  const SqliteResultSummary({
    super.key,
    required this.result,
  });

  final SqliteQueryResult result;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final parts = <String>[];
    if (result.hasRows) {
      final rowText = result.truncated
          ? context.tr('{count} baris (dibatasi {max})', <String, Object?>{
              'count': result.rows.length,
              'max': result.maxRows,
            })
          : context.tr('{count} baris', <String, Object?>{
              'count': result.rows.length,
            });
      parts.add(rowText);
    } else if (result.affectedRows > 0 || result.statementCount > 0) {
      parts.add(
        context.tr('{count} baris terpengaruh', <String, Object?>{
          'count': result.affectedRows,
        }),
      );
    }
    parts.add(context.tr('{count} ms', <String, Object?>{
      'count': result.elapsedMs,
    }));
    if (result.statementCount > 1) {
      parts.add(context.tr('{count} perintah', <String, Object?>{
        'count': result.statementCount,
      }));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: <Widget>[
          Icon(Icons.info_outline, size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              parts.join(' · '),
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
