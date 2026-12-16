import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/sqlite_studio.dart';
import '../services/sqlite_studio_service.dart';
import '../widgets/sqlite_data_grid.dart';

/// Penjelajah data satu tabel/view dengan tambah, ubah, dan hapus baris.
class SqliteTableScreen extends StatefulWidget {
  const SqliteTableScreen({
    super.key,
    required this.databasePath,
    required this.table,
  });

  final String databasePath;
  final String table;

  @override
  State<SqliteTableScreen> createState() => _SqliteTableScreenState();
}

class _SqliteTableScreenState extends State<SqliteTableScreen> {
  static const int _pageSize = kSqliteDefaultTablePageSize;

  SqliteTablePage? _page;
  bool _loading = true;
  bool _busy = false;
  Object? _error;
  int _offset = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _errorText(Object error) {
    if (error is SqliteStudioException) {
      return context.tr(error.message, error.args);
    }
    return context.tr('Gagal memuat data: {error}', <String, Object?>{
      'error': error,
    });
  }

  void _showSnack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await SqliteStudioService.tablePage(
        widget.databasePath,
        widget.table,
        offset: _offset,
        limit: _pageSize,
      );
      if (!mounted) {
        return;
      }
      if (page.totalRows > 0 && _offset >= page.totalRows) {
        final lastOffset = ((page.totalRows - 1) ~/ _pageSize) * _pageSize;
        if (lastOffset != _offset) {
          _offset = lastOffset;
          await _load();
          return;
        }
      }
      setState(() {
        _page = page;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _refreshAfterChange() async {
    await _load();
    if (mounted) {
      setState(() {});
    }
  }

  ({String? rowIdAlias, int? rowId, Map<String, Object?>? primaryKey})
      _identityFor(SqliteTablePage page, SqliteTableRow row) {
    if (page.rowIdAlias != null && row.rowId != null) {
      return (rowIdAlias: page.rowIdAlias, rowId: row.rowId, primaryKey: null);
    }
    final key = <String, Object?>{};
    for (final column in page.primaryKeyColumns) {
      final index = page.columns.indexWhere((item) => item.name == column);
      key[column] =
          index >= 0 && index < row.values.length ? row.values[index] : null;
    }
    return (
      rowIdAlias: null,
      rowId: null,
      primaryKey: key.isEmpty ? null : key,
    );
  }

  Future<void> _showRowSheet(int index) async {
    final page = _page;
    if (page == null || index >= page.rows.length) {
      return;
    }
    final row = page.rows[index];
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        final maxHeight = MediaQuery.of(sheetContext).size.height * 0.72;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  sheetContext.tr('Baris {number}', <String, Object?>{
                    'number': page.offset + index + 1,
                  }),
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: page.columns.length,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    color: scheme.outlineVariant,
                  ),
                  itemBuilder: (_, columnIndex) {
                    final column = page.columns[columnIndex];
                    final value = columnIndex < row.values.length
                        ? row.values[columnIndex]
                        : null;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            column.name,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formatSqliteValue(value, maxLength: 500),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: () {
                        final text = <String>[
                          for (var i = 0; i < page.columns.length; i++)
                            '${page.columns[i].name}: '
                                '${i < row.values.length ? sqliteFullValueText(row.values[i]) : 'NULL'}',
                        ].join('\n');
                        Clipboard.setData(ClipboardData(text: text));
                        Navigator.of(sheetContext).pop();
                        _showSnack(context.tr('Baris disalin'));
                      },
                      icon: const Icon(Icons.copy),
                      label: Text(sheetContext.tr('Salin baris')),
                    ),
                    if (page.editable)
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(sheetContext).pop('edit'),
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(sheetContext.tr('Edit')),
                      ),
                    if (page.editable)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: scheme.errorContainer,
                          foregroundColor: scheme.onErrorContainer,
                        ),
                        onPressed: () =>
                            Navigator.of(sheetContext).pop('delete'),
                        icon: const Icon(Icons.delete_outline),
                        label: Text(sheetContext.tr('Hapus')),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted) {
      return;
    }
    if (action == 'edit') {
      await _editRow(index);
    } else if (action == 'delete') {
      await _confirmDelete(index);
    }
  }

  Future<void> _editRow([int? index]) async {
    final page = _page;
    if (page == null) {
      return;
    }
    final isInsert = index == null;
    final row = isInsert ? null : page.rows[index];
    final editableColumns =
        page.columns.where((column) => column.editable).toList();
    if (editableColumns.isEmpty) {
      _showSnack(context.tr('Tidak ada kolom yang bisa diedit'));
      return;
    }
    final controllers = <String, TextEditingController>{};
    final nullFlags = <String, bool>{};
    final blobColumns = <String>{};
    for (final column in editableColumns) {
      Object? value;
      if (row != null) {
        final columnIndex =
            page.columns.indexWhere((item) => item.name == column.name);
        if (columnIndex >= 0 && columnIndex < row.values.length) {
          value = row.values[columnIndex];
        }
      }
      final isBlob = value is Uint8List;
      if (isBlob) {
        blobColumns.add(column.name);
      }
      controllers[column.name] = TextEditingController(
        text: isBlob
            ? '<BLOB ${value.length} B>'
            : (value == null ? '' : '$value'),
      );
      if (isInsert) {
        // Kolom autoincrement / berdefault dibiarkan kosong (pakai default).
        nullFlags[column.name] = true;
      } else {
        nullFlags[column.name] = value == null;
      }
    }
    final identity = row == null ? null : _identityFor(page, row);
    final result = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final scheme = Theme.of(context).colorScheme;
            return AlertDialog(
              title: Text(
                isInsert
                    ? dialogContext.tr('Tambah baris')
                    : dialogContext.tr('Edit baris'),
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 420),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (final column in editableColumns) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: <Widget>[
                              Expanded(
                                child: TextField(
                                  controller: controllers[column.name],
                                  enabled: !blobColumns.contains(column.name),
                                  readOnly: blobColumns.contains(column.name),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    labelText: column.type.isEmpty
                                        ? column.name
                                        : '${column.name} · ${column.type}',
                                    helperText: column.primaryKey
                                        ? dialogContext.tr('Primary key')
                                        : column.notNull
                                            ? dialogContext.tr('Wajib diisi')
                                            : null,
                                  ),
                                  onChanged: (value) {
                                    if (value.isNotEmpty &&
                                        nullFlags[column.name] == true) {
                                      setDialogState(() {
                                        nullFlags[column.name] = false;
                                      });
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilterChip(
                                label: Text(
                                  'NULL',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontStyle: (nullFlags[column.name] ?? false)
                                        ? FontStyle.normal
                                        : FontStyle.italic,
                                    color: (nullFlags[column.name] ?? false)
                                        ? scheme.onSecondaryContainer
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                                selected: nullFlags[column.name] ?? false,
                                onSelected: blobColumns.contains(column.name)
                                    ? null
                                    : (selected) {
                                        setDialogState(() {
                                          nullFlags[column.name] = selected;
                                          if (selected) {
                                            controllers[column.name]?.clear();
                                          }
                                        });
                                      },
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(dialogContext.tr('Batal')),
                ),
                FilledButton(
                  onPressed: () {
                    final values = <String, Object?>{};
                    for (final column in editableColumns) {
                      if (blobColumns.contains(column.name)) {
                        continue;
                      }
                      final isNull = nullFlags[column.name] ?? false;
                      if (isInsert) {
                        if (!isNull) {
                          values[column.name] =
                              controllers[column.name]?.text ?? '';
                        }
                      } else {
                        values[column.name] = isNull
                            ? null
                            : (controllers[column.name]?.text ?? '');
                      }
                    }
                    Navigator.of(dialogContext).pop(values);
                  },
                  child: Text(
                    isInsert
                        ? dialogContext.tr('Simpan')
                        : dialogContext.tr('Perbarui'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
    if (result == null || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      if (isInsert) {
        await SqliteStudioService.insertRow(
          widget.databasePath,
          page.table,
          result,
        );
        if (identity == null) {
          // Pindah ke halaman terakhir supaya baris baru terlihat.
          _offset = (page.totalRows ~/ _pageSize) * _pageSize;
        }
        if (mounted) {
          _showSnack(context.tr('Baris ditambahkan'));
        }
      } else {
        await SqliteStudioService.updateRow(
          widget.databasePath,
          page.table,
          values: result,
          rowIdAlias: identity?.rowIdAlias,
          rowId: identity?.rowId,
          primaryKey: identity?.primaryKey,
        );
        if (mounted) {
          _showSnack(context.tr('Baris diperbarui'));
        }
      }
      if (mounted) {
        await _refreshAfterChange();
      }
    } catch (error) {
      if (mounted) {
        _showSnack(_errorText(error));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _confirmDelete(int index) async {
    final page = _page;
    if (page == null || index >= page.rows.length) {
      return;
    }
    final row = page.rows[index];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Hapus baris?')),
        content: Text(
          dialogContext.tr(
            'Baris ini akan dihapus permanen dari database.',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final identity = _identityFor(page, row);
    setState(() => _busy = true);
    try {
      await SqliteStudioService.deleteRow(
        widget.databasePath,
        page.table,
        rowIdAlias: identity.rowIdAlias,
        rowId: identity.rowId,
        primaryKey: identity.primaryKey,
      );
      if (mounted) {
        _showSnack(context.tr('Baris dihapus'));
        await _refreshAfterChange();
      }
    } catch (error) {
      if (mounted) {
        _showSnack(_errorText(error));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final scheme = Theme.of(context).colorScheme;
    final start = page == null || page.rows.isEmpty ? 0 : page.offset + 1;
    final end = page == null
        ? 0
        : (page.offset + page.rows.length).clamp(0, page.totalRows);
    final hasPrev = page != null && page.offset > 0;
    final hasNext = page != null && page.offset + _pageSize < page.totalRows;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(widget.table, overflow: TextOverflow.ellipsis),
            if (page != null)
              Text(
                context.tr('{count} baris', <String, Object?>{
                  'count': page.totalRows,
                }),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: <Widget>[
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          IconButton(
            tooltip: context.tr('Muat ulang'),
            onPressed: _loading || _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: page != null && page.editable && !_loading
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : () => _editRow(),
              icon: const Icon(Icons.add),
              label: Text(context.tr('Tambah baris')),
            )
          : null,
      body: _buildBody(context, page, scheme, start, end, hasPrev, hasNext),
    );
  }

  Widget _buildBody(
    BuildContext context,
    SqliteTablePage? page,
    ColorScheme scheme,
    int start,
    int end,
    bool hasPrev,
    bool hasNext,
  ) {
    if (_loading && page == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.error_outline, size: 42, color: scheme.error),
              const SizedBox(height: 12),
              Text(_errorText(_error!), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: Text(context.tr('Coba lagi')),
              ),
            ],
          ),
        ),
      );
    }
    if (page == null) {
      return const SizedBox.shrink();
    }
    return Column(
      children: <Widget>[
        if (!page.editable)
          Material(
            color: scheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.lock_outline,
                    size: 16,
                    color: scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      page.isView
                          ? context.tr(
                              'Tampilan (view) hanya bisa dibaca. Ubah lewat Query SQL.',
                            )
                          : context.tr(
                              'Tabel ini tidak punya rowid atau primary key, jadi hanya bisa dibaca.',
                            ),
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                context.tr(
                  'Ketuk baris untuk mengubah atau menghapus. Geser tabel ke samping untuk melihat kolom lain.',
                ),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: <Widget>[
              IconButton(
                tooltip: context.tr('Halaman sebelumnya'),
                onPressed: hasPrev && !_busy && !_loading
                    ? () {
                        setState(() {
                          _offset -= _pageSize;
                          if (_offset < 0) {
                            _offset = 0;
                          }
                        });
                        _load();
                      }
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  page.totalRows == 0
                      ? context.tr('Tidak ada baris')
                      : context.tr('{start}–{end} dari {total}', {
                          'start': start,
                          'end': end,
                          'total': page.totalRows,
                        }),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              IconButton(
                tooltip: context.tr('Halaman berikutnya'),
                onPressed: hasNext && !_busy && !_loading
                    ? () {
                        setState(() {
                          _offset = _offset + _pageSize;
                        });
                        _load();
                      }
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : SqliteDataGrid(
                  columns: <String>[
                    for (final column in page.columns) column.name,
                  ],
                  rows: <List<Object?>>[
                    for (final row in page.rows) row.values,
                  ],
                  onRowTap: _showRowSheet,
                  emptyLabel: context.tr('Tabel ini belum punya baris'),
                ),
        ),
        if (page.editable) const SizedBox(height: 72),
      ],
    );
  }
}
