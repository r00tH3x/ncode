import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/sqlite_studio.dart';
import '../services/sqlite_studio_service.dart';
import '../widgets/sqlite_data_grid.dart';
import 'sqlite_table_screen.dart';

/// Layar utama satu database: daftar tabel, Query SQL, dan skema.
class SqliteDatabaseScreen extends StatefulWidget {
  const SqliteDatabaseScreen({
    super.key,
    required this.databasePath,
  });

  final String databasePath;

  @override
  State<SqliteDatabaseScreen> createState() => _SqliteDatabaseScreenState();
}

class _SqliteDatabaseScreenState extends State<SqliteDatabaseScreen> {
  SqliteDatabaseOverview? _overview;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _errorText(Object error) {
    if (error is SqliteStudioException) {
      return context.tr(error.message, error.args);
    }
    return context.tr('Gagal membuka database: {error}', <String, Object?>{
      'error': error,
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final overview =
          await SqliteStudioService.inspectDatabase(widget.databasePath);
      if (!mounted) {
        return;
      }
      setState(() {
        _overview = overview;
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

  Future<void> _openTable(String table) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SqliteTableScreen(
          databasePath: widget.databasePath,
          table: table,
        ),
      ),
    );
    if (mounted) {
      await _load();
    }
  }

  Future<void> _deleteDatabase() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Hapus database?')),
        content: Text(
          dialogContext.tr(
            'File database akan dihapus permanen dari proyek. Tindakan ini '
            'tidak bisa dibatalkan.',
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
    try {
      await SqliteStudioService.deleteDatabase(widget.databasePath);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Database dihapus'))),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_errorText(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final overview = _overview;
    final scheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                overview?.name ?? baseNameOf(widget.databasePath),
                overflow: TextOverflow.ellipsis,
              ),
              if (overview != null)
                Text(
                  'SQLite ${overview.sqliteVersion} · '
                  '${context.tr('{count} tabel/view', <String, Object?>{
                        'count': overview.tables.length,
                      })} · ${formatFileSize(overview.sizeBytes)}',
                  style: Theme.of(context).textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
          actions: <Widget>[
            if (_loading)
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
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'delete') {
                  _deleteDatabase();
                }
              },
              itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'delete',
                  child: Text(menuContext.tr('Hapus database')),
                ),
              ],
            ),
          ],
          bottom: TabBar(
            tabs: <Widget>[
              Tab(
                text: context.tr('Tabel'),
                icon: const Icon(Icons.table_chart_outlined),
              ),
              Tab(text: context.tr('Query'), icon: const Icon(Icons.terminal)),
              Tab(
                text: context.tr('Struktur'),
                icon: const Icon(Icons.account_tree_outlined),
              ),
            ],
          ),
        ),
        body: _buildBody(context, scheme, overview),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ColorScheme scheme,
    SqliteDatabaseOverview? overview,
  ) {
    if (_loading && overview == null) {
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
    if (overview == null) {
      return const SizedBox.shrink();
    }
    return TabBarView(
      children: <Widget>[
        _TablesTab(overview: overview, onOpenTable: _openTable),
        _QueryTab(databasePath: widget.databasePath),
        _SchemaTab(overview: overview),
      ],
    );
  }
}

class _TablesTab extends StatelessWidget {
  const _TablesTab({required this.overview, required this.onOpenTable});

  final SqliteDatabaseOverview overview;
  final Future<void> Function(String table) onOpenTable;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (overview.tables.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.table_chart_outlined,
                size: 56,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                context.tr('Belum ada tabel di database ini'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  'Buka tab Query untuk membuat tabel dengan perintah SQL.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  DefaultTabController.of(context).animateTo(1);
                },
                icon: const Icon(Icons.terminal),
                label: Text(context.tr('Buka Query SQL')),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            context.tr(
              'Ketuk tabel atau view untuk melihat datanya.',
            ),
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        for (final table in overview.tables)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: scheme.surfaceContainerHighest,
              child: Icon(
                table.isView
                    ? Icons.visibility_outlined
                    : Icons.table_rows_outlined,
                color: scheme.primary,
              ),
            ),
            title: Text(table.name),
            subtitle: Text(
              <String>[
                table.rowCount == null
                    ? context.tr('Jumlah baris tidak diketahui')
                    : context.tr('{count} baris', <String, Object?>{
                        'count': table.rowCount,
                      }),
                context.tr('{count} kolom', <String, Object?>{
                  'count': table.columnCount,
                }),
                if (table.isView) context.tr('View'),
              ].join(' · '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => onOpenTable(table.name),
          ),
      ],
    );
  }
}

class _QueryTab extends StatefulWidget {
  const _QueryTab({required this.databasePath});

  final String databasePath;

  @override
  State<_QueryTab> createState() => _QueryTabState();
}

class _QueryTabState extends State<_QueryTab>
    with AutomaticKeepAliveClientMixin {
  static const String _sampleQuery = "SELECT name, type FROM sqlite_master\n"
      "WHERE type IN ('table', 'view')\n"
      "ORDER BY name;";

  final TextEditingController _sql = TextEditingController();
  final FocusNode _focus = FocusNode();
  SqliteQueryResult? _result;
  Object? _error;
  bool _running = false;
  int _maxRows = kSqliteDefaultQueryLimit;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _sql.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _errorText(Object error) {
    if (error is SqliteStudioException) {
      return context.tr(error.message, error.args);
    }
    return context.tr('Query gagal: {error}', <String, Object?>{
      'error': error,
    });
  }

  Future<void> _run() async {
    if (_running) {
      return;
    }
    final sql = _sql.text.trim();
    if (sql.isEmpty) {
      setState(() {
        _error = const SqliteStudioException(
          'Tidak ada perintah SQL untuk dijalankan.',
        );
      });
      return;
    }
    _focus.unfocus();
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final result = await SqliteStudioService.runQuery(
        widget.databasePath,
        _sql.text,
        maxRows: _maxRows,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _result = result;
        _running = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _running = false;
      });
    }
  }

  void _copyCsv() {
    final result = _result;
    if (result == null || !result.hasRows) {
      return;
    }
    Clipboard.setData(ClipboardData(text: sqliteResultToCsv(result)));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('Hasil disalin sebagai CSV'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scheme = Theme.of(context).colorScheme;
    final result = _result;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        children: <Widget>[
          SizedBox(
            height: 148,
            child: TextField(
              controller: _sql,
              focusNode: _focus,
              expands: true,
              minLines: null,
              maxLines: null,
              textAlignVertical: TextAlignVertical.top,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: InputDecoration(
                hintText: context.tr(
                  'Tulis SQL di sini, misalnya SELECT * FROM users LIMIT 20;',
                ),
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              FilledButton.icon(
                onPressed: _running ? null : _run,
                icon: _running
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow),
                label: Text(context.tr('Jalankan')),
              ),
              OutlinedButton.icon(
                onPressed: _running
                    ? null
                    : () {
                        _sql.text = _sampleQuery;
                        _sql.selection = TextSelection.collapsed(
                          offset: _sql.text.length,
                        );
                        setState(() {});
                      },
                icon: const Icon(Icons.lightbulb_outline),
                label: Text(context.tr('Contoh')),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    context.tr('Maks'),
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  DropdownButton<int>(
                    value: _maxRows,
                    underline: const SizedBox.shrink(),
                    items: const <DropdownMenuItem<int>>[
                      DropdownMenuItem<int>(value: 100, child: Text('100')),
                      DropdownMenuItem<int>(value: 300, child: Text('300')),
                      DropdownMenuItem<int>(value: 1000, child: Text('1000')),
                    ],
                    onChanged: _running
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _maxRows = value);
                            }
                          },
                  ),
                  Text(
                    context.tr('baris'),
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (_error != null)
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 8, bottom: 24),
                child: Card(
                  color: scheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(
                          Icons.error_outline,
                          color: scheme.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SelectableText(
                            _errorText(_error!),
                            style: TextStyle(
                              color: scheme.onErrorContainer,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else if (result == null)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.play_circle_outline,
                        size: 48,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        context.tr(
                          'Hasil query akan muncul di sini. Tekan Jalankan '
                          'untuk mengeksekusi SQL.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(child: SqliteResultSummary(result: result)),
                      IconButton(
                        tooltip: context.tr('Salin CSV'),
                        onPressed: result.hasRows ? _copyCsv : null,
                        icon: const Icon(Icons.copy_all_outlined),
                      ),
                    ],
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: SqliteDataGrid(
                      columns: result.columns,
                      rows: result.rows,
                      emptyLabel: context.tr(
                        'Query berhasil, tidak ada baris yang dikembalikan',
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SchemaTab extends StatelessWidget {
  const _SchemaTab({required this.overview});

  final SqliteDatabaseOverview overview;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (overview.objects.isEmpty) {
      return Center(
        child: Text(
          context.tr('Belum ada objek skema di database ini'),
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            context.tr(
              'SQL pembuat tabel, index, dan trigger. Ketuk untuk membuka.',
            ),
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
        for (final object in overview.objects)
          ExpansionTile(
            leading: Icon(_iconFor(object.type), color: scheme.primary),
            title: Text(object.name, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              object.type == 'index' && object.tableName.isNotEmpty
                  ? '${object.type} · ${object.tableName}'
                  : object.type,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: <Widget>[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  object.sql ?? context.tr('Tidak ada SQL untuk objek ini'),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                  ),
                ),
              ),
              if (object.sql != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: object.sql!));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(context.tr('SQL skema disalin')),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 18),
                    label: Text(context.tr('Salin SQL')),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'table':
        return Icons.table_chart_outlined;
      case 'view':
        return Icons.visibility_outlined;
      case 'index':
        return Icons.format_list_numbered;
      case 'trigger':
        return Icons.bolt_outlined;
      default:
        return Icons.widgets_outlined;
    }
  }
}
