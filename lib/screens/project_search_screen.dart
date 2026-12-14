import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/file_icons.dart';
import '../core/i18n.dart';
import '../core/project_replace.dart';
import '../services/editor_session.dart';
import '../services/project_search_service.dart';
import '../services/workspace_service.dart';

/// Membuka layar pencarian teks di seluruh proyek.
Future<void> openProjectSearch(
  BuildContext context, {
  required ValueChanged<ProjectSearchMatch> onOpen,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ProjectSearchScreen(onOpen: onOpen),
    ),
  );
}

class ProjectSearchScreen extends StatefulWidget {
  const ProjectSearchScreen({super.key, required this.onOpen});

  final ValueChanged<ProjectSearchMatch> onOpen;

  @override
  State<ProjectSearchScreen> createState() => _ProjectSearchScreenState();
}

class _ProjectSearchScreenState extends State<ProjectSearchScreen> {
  final TextEditingController _query = TextEditingController();
  final ProjectSearchService _service = const ProjectSearchService();

  List<ProjectSearchMatch> _matches = const <ProjectSearchMatch>[];
  bool _caseSensitive = false;
  bool _regex = false;
  bool _searching = false;
  bool _replacing = false;
  bool _truncated = false;
  int _scanned = 0;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _query.addListener(_scheduleSearch);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _scheduleSearch() {
    setState(() {});
    final request = ++_request;
    Future<void>.delayed(const Duration(milliseconds: 320), () async {
      if (!mounted || request != _request) {
        return;
      }
      await _runSearch();
    });
  }

  Future<void> _runSearch() async {
    final workspace = context.read<WorkspaceService>();
    final query = _query.text.trim();
    if (query.isEmpty) {
      setState(() {
        _matches = const <ProjectSearchMatch>[];
        _error = null;
        _truncated = false;
        _scanned = 0;
      });
      return;
    }

    setState(() {
      _searching = true;
      _error = null;
    });

    final queryAtStart = query;
    try {
      final result = await _service.search(
        workspace: workspace,
        query: query,
        caseSensitive: _caseSensitive,
        regex: _regex,
      );
      if (!mounted || _query.text.trim() != queryAtStart) {
        return;
      }
      setState(() {
        _matches = result.matches;
        _scanned = result.filesScanned;
        _truncated = result.truncated;
        _searching = false;
      });
    } catch (error) {
      if (!mounted || _query.text.trim() != queryAtStart) {
        return;
      }
      setState(() {
        _error = error is FormatException
            ? context.tr('Pola regex tidak valid: {message}', {
                'message': error.message,
              })
            : context.tr('Pencarian gagal: {error}', {'error': error});
        _matches = const <ProjectSearchMatch>[];
        _searching = false;
      });
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _replaceInProject() async {
    final query = _query.text.trim();
    if (query.isEmpty || _matches.isEmpty) {
      _showMessage(context.tr('Tidak ada hasil untuk diganti.'));
      return;
    }

    final paths = <String>{for (final match in _matches) match.path}.toList();
    final input = TextEditingController();
    final confirmed =
        await showDialog<({String replacement, bool caseSensitive})>(
      context: context,
      builder: (dialogContext) {
        var caseSensitive = _caseSensitive;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(context.tr('Ganti di proyek')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.tr(
                      '{files} file, {count} hasil. Semua kemunculan di file '
                      'yang cocok akan diganti dan langsung disimpan.',
                      {'files': paths.length, 'count': _matches.length},
                    ),
                  ),
                  if (_regex) ...[
                    const SizedBox(height: 8),
                    Text(
                      context.tr(
                        'Mode regex aktif. Gunakan \$1, \$2, dst. untuk grup.',
                      ),
                    ),
                  ],
                  if (_truncated) ...[
                    const SizedBox(height: 8),
                    Text(
                      context.tr(
                        'Hasil pencarian dipotong; hanya file yang terlihat '
                        'yang akan diganti.',
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: input,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: _regex
                          ? context.tr('Pola pengganti')
                          : context.tr('Teks pengganti'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  CheckboxListTile(
                    value: caseSensitive,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(context.tr('Bedakan huruf besar/kecil')),
                    onChanged: (value) {
                      setDialogState(() => caseSensitive = value ?? false);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(context.tr('Batal')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop((
                  replacement: input.text,
                  caseSensitive: caseSensitive,
                )),
                child: Text(context.tr('Ganti')),
              ),
            ],
          ),
        );
      },
    );
    input.dispose();
    if (confirmed == null || !mounted) {
      return;
    }

    final session = context.read<EditorSession>();
    // Simpan dulu perubahan yang masih tertunda supaya tidak menimpa hasil
    // penggantian saat editor memuat ulang file.
    await session.saveAll();
    if (!mounted) {
      return;
    }
    setState(() => _replacing = true);

    ProjectReplaceResult result;
    try {
      result = _regex
          ? await replaceRegexInFiles(
              paths,
              query,
              confirmed.replacement,
              caseSensitive: confirmed.caseSensitive,
            )
          : await replaceInFiles(
              paths,
              query,
              confirmed.replacement,
              caseSensitive: confirmed.caseSensitive,
            );
    } on FormatException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _replacing = false);
      _showMessage(
        context.tr('Pola regex tidak valid: {message}', {
          'message': error.message,
        }),
      );
      return;
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _replacing = false);
      _showMessage(
        context.tr('Ganti massal gagal: {error}', {'error': error}),
      );
      return;
    }

    for (final path in result.changedPaths) {
      await session.reloadFromDisk(path);
    }
    if (!mounted) {
      return;
    }
    setState(() => _replacing = false);
    if (result.hasFailures) {
      _showMessage(
        context.tr('{count} teks diganti, {failed} file gagal.', {
          'count': result.replacements,
          'failed': result.failures.length,
        }),
      );
    } else {
      _showMessage(
        context.tr('{count} teks diganti di {files} file', {
          'count': result.replacements,
          'files': result.filesChanged,
        }),
      );
    }
    await _runSearch();
  }

  @override
  Widget build(BuildContext context) {
    final byFile = <String, List<ProjectSearchMatch>>{};
    for (final match in _matches) {
      byFile.putIfAbsent(match.path, () => <ProjectSearchMatch>[]).add(match);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Cari di proyek')),
        actions: [
          IconButton(
            tooltip: context.tr('Bedakan huruf besar/kecil'),
            isSelected: _caseSensitive,
            icon: const Icon(Icons.text_fields),
            onPressed: () {
              setState(() => _caseSensitive = !_caseSensitive);
              _scheduleSearch();
            },
          ),
          IconButton(
            tooltip: context.tr('Mode regex'),
            isSelected: _regex,
            icon: const Icon(Icons.data_object),
            onPressed: () {
              setState(() => _regex = !_regex);
              _scheduleSearch();
            },
          ),
          IconButton(
            tooltip: context.tr('Ganti di proyek'),
            icon: const Icon(Icons.find_replace),
            onPressed: _replacing || _searching ? null : _replaceInProject,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: TextField(
              controller: _query,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _runSearch(),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: context.tr('Kata kunci di semua file'),
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: context.tr('Bersihkan'),
                        icon: const Icon(Icons.close),
                        onPressed: _query.clear,
                      ),
              ),
            ),
          ),
          if (_searching || _replacing)
            const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(
            child: _matches.isEmpty
                ? Center(
                    child: Text(
                      _searching
                          ? context.tr('Mencari…')
                          : _query.text.trim().isEmpty
                              ? context.tr(
                                  'Ketik untuk mencari di seluruh proyek',
                                )
                              : context.tr('Tidak ada hasil'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView(
                    children: [
                      for (final entry in byFile.entries)
                        _FileGroup(
                          matches: entry.value,
                          onOpen: (match) {
                            Navigator.of(context).pop();
                            widget.onOpen(match);
                          },
                        ),
                      if (_truncated)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            context.tr(
                              'Hasil dipotong. Persempit kata kunci untuk '
                              'melihat sisanya.',
                            ),
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        child: Text(
                          context.tr('{count} hasil di {files} file', {
                            'count': _matches.length,
                            'files': _scanned,
                          }),
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            fontSize: 12,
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

class _FileGroup extends StatelessWidget {
  const _FileGroup({required this.matches, required this.onOpen});

  final List<ProjectSearchMatch> matches;
  final ValueChanged<ProjectSearchMatch> onOpen;

  @override
  Widget build(BuildContext context) {
    final first = matches.first;
    final segments = first.relativePath.split('/');
    final name = segments.isEmpty ? first.relativePath : segments.last;
    final folder = segments.length > 1
        ? segments.sublist(0, segments.length - 1).join('/')
        : '';
    final icon = fileTypeIconForPath(
      first.path,
      fallbackColor: Theme.of(context).colorScheme.primary,
    );

    return ExpansionTile(
      initiallyExpanded: true,
      leading: Icon(icon.icon, color: icon.color),
      title: Text(name, overflow: TextOverflow.ellipsis),
      subtitle: folder.isEmpty ? null : Text(folder),
      trailing: Text(
        '${matches.length}',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      children: [
        for (final match in matches)
          ListTile(
            dense: true,
            title: Text(
              match.preview,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
            subtitle: Text(
              context.tr('Baris {line}, kolom {column}', {
                'line': match.line,
                'column': match.column,
              }),
            ),
            onTap: () => onOpen(match),
          ),
      ],
    );
  }
}
