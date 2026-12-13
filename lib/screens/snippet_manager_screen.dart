import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/snippet_service.dart';

class SnippetManagerScreen extends StatelessWidget {
  const SnippetManagerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<SnippetService>();
    final snippets = service.snippets;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Snippet saya'),
        actions: [
          IconButton(
            tooltip: 'Snippet baru',
            icon: const Icon(Icons.add),
            onPressed: () => _editSnippet(context, null),
          ),
        ],
      ),
      body: snippets.isEmpty
          ? _EmptySnippets(onAdd: () => _editSnippet(context, null))
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: snippets.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final snippet = snippets[index];
                return ListTile(
                  leading: const Icon(Icons.code),
                  title: Text(snippet.label),
                  subtitle: Text(
                    snippet.description.isEmpty
                        ? snippet.languageId
                        : '${snippet.languageId} · ${snippet.description}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        _editSnippet(context, snippet);
                      } else if (value == 'delete') {
                        service.remove(snippet.id);
                      }
                    },
                    itemBuilder: (_) => const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'edit',
                        child: Text('Edit'),
                      ),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text('Hapus'),
                      ),
                    ],
                  ),
                  onTap: () => _editSnippet(context, snippet),
                );
              },
            ),
    );
  }

  Future<void> _editSnippet(BuildContext context, UserSnippet? snippet) async {
    final service = context.read<SnippetService>();
    final result = await showDialog<UserSnippet>(
      context: context,
      builder: (_) => _SnippetDialog(snippet: snippet),
    );
    if (result == null) {
      return;
    }
    if (snippet == null) {
      await service.add(result);
    } else {
      await service.update(result);
    }
  }
}

class _EmptySnippets extends StatelessWidget {
  const _EmptySnippets({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.code, size: 56),
            const SizedBox(height: 12),
            Text(
              'Belum ada snippet',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Snippet muncul di autocomplete saat kamu mengetik kata kuncinya. '
              'Gunakan \$0 untuk menandai posisi kursor.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Buat snippet'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SnippetDialog extends StatefulWidget {
  const _SnippetDialog({this.snippet});

  final UserSnippet? snippet;

  @override
  State<_SnippetDialog> createState() => _SnippetDialogState();
}

class _SnippetDialogState extends State<_SnippetDialog> {
  late final TextEditingController _label = TextEditingController(
    text: widget.snippet?.label ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.snippet?.description ?? '',
  );
  late final TextEditingController _body = TextEditingController(
    text: widget.snippet?.body ?? '',
  );
  late String _languageId = _languages.contains(
    widget.snippet?.languageId,
  )
      ? widget.snippet!.languageId
      : 'any';
  String? _error;

  static const List<String> _languages = <String>[
    'any',
    'html',
    'css',
    'scss',
    'javascript',
    'typescript',
    'dart',
    'python',
    'php',
    'json',
    'markdown',
    'sql',
    'bash',
    'yaml',
    'java',
    'kotlin',
    'swift',
    'go',
    'rust',
    'ruby',
    'cpp',
    'csharp',
  ];

  @override
  void dispose() {
    _label.dispose();
    _description.dispose();
    _body.dispose();
    super.dispose();
  }

  void _submit() {
    final label = _label.text.trim();
    final body = _body.text;
    if (label.isEmpty) {
      setState(() => _error = 'Kata kunci tidak boleh kosong');
      return;
    }
    if (label.contains(RegExp(r'\s'))) {
      setState(() => _error = 'Kata kunci tanpa spasi');
      return;
    }
    if (body.trim().isEmpty) {
      setState(() => _error = 'Isi snippet tidak boleh kosong');
      return;
    }
    Navigator.of(context).pop(
      UserSnippet(
        id: widget.snippet?.id ?? newSnippetId(),
        label: label,
        body: body,
        description: _description.text.trim(),
        languageId: _languageId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.snippet != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit snippet' : 'Snippet baru'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _label,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Kata kunci',
                hintText: 'mis. logx',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _languageId,
              decoration: const InputDecoration(
                labelText: 'Bahasa',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final language in _languages)
                  DropdownMenuItem<String>(
                    value: language,
                    child: Text(language),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _languageId = value);
                }
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              decoration: const InputDecoration(
                labelText: 'Keterangan (opsional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _body,
              minLines: 5,
              maxLines: 10,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: const InputDecoration(
                labelText: 'Isi snippet',
                hintText: 'console.log(\$0);',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(isEdit ? 'Simpan' : 'Tambah'),
        ),
      ],
    );
  }
}
