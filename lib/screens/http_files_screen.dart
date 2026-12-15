import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../services/workspace_service.dart';
import 'http_client_screen.dart';
import 'http_environments_screen.dart';

/// Contoh isi `api.http` yang dibuat dari layar HTTP client.
const String kSampleHttpFile = '''
# baseUrl default; environment aktif akan menimpanya.
@baseUrl = https://jsonplaceholder.typicode.com

### Ambil daftar posting
GET {{baseUrl}}/posts?_limit=3
Accept: application/json

### Buat posting baru
POST {{baseUrl}}/posts
Content-Type: application/json

{
  "title": "Halo dari Ncode",
  "body": "Dikirim lewat HTTP client bawaan.",
  "userId": 1
}
''';

const List<String> _kTemplateNames = <String>[
  'GET sederhana',
  'POST JSON',
  'Kosong'
];

const List<String> _kTemplateBodies = <String>[
  '''
# Ganti URL di bawah dengan endpoint kamu.
# Variabel @baseUrl bisa ditimpa lewat environment (dev/staging/prod).
@baseUrl = https://jsonplaceholder.typicode.com

### Ambil data
GET {{baseUrl}}/posts?_limit=3
Accept: application/json
''',
  '''
@baseUrl = https://jsonplaceholder.typicode.com

### Kirim data JSON
POST {{baseUrl}}/posts
Content-Type: application/json

{
  "title": "Halo",
  "body": "Dikirim dari Ncode",
  "userId": 1
}
''',
  '''
# Tulis request di sini.
# Pisahkan beberapa request dengan ###.
# Variabel: @nama = nilai, dipakai dengan {{nama}}.

### Request pertama
GET https://contoh.com/api
Accept: application/json
''',
];

/// Daftar file `.http` di workspace dan tombol membuat contoh.
class HttpFilesScreen extends StatelessWidget {
  const HttpFilesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final workspace = context.watch<WorkspaceService>();
    final files = workspace.allFiles
        .where((entry) => entry.path.toLowerCase().endsWith('.http'))
        .toList()
      ..sort((a, b) => a.relativePath.compareTo(b.relativePath));

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('HTTP client')),
        actions: <Widget>[
          IconButton(
            tooltip: context.tr('Kelola environment'),
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const HttpEnvironmentsScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: context.tr('File .http baru'),
            icon: const Icon(Icons.note_add_outlined),
            onPressed: () => _createFile(context),
          ),
          IconButton(
            tooltip: context.tr('Buat contoh api.http'),
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () => _createSample(context),
          ),
        ],
      ),
      body: files.isEmpty
          ? _EmptyHttpFiles(
              onCreateFile: () => _createFile(context),
              onCreateSample: () => _createSample(context),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(
                    context.tr('Pilih file request'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final entry in files)
                  ListTile(
                    leading: const Icon(Icons.http),
                    title: Text(entry.relativePath),
                    subtitle: Text(
                      entry.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openFile(context, entry.path),
                  ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    context.tr(
                      'File .http berisi request; pisahkan dengan ###. '
                      'Buat file sendiri lewat ikon dokumen di kanan atas.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _openFile(BuildContext context, String path) async {
    try {
      final content = await File(path).readAsString();
      if (!context.mounted) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => HttpClientScreen(
            title: baseNameOf(path),
            content: content,
            path: path,
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal membaca file: {error}', {'error': error}),
          ),
        ),
      );
    }
  }

  Future<void> _createFile(BuildContext context) async {
    final nameController = TextEditingController(text: 'request.http');
    var template = 0;
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(dialogContext.tr('File .http baru')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: nameController,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: dialogContext.tr('Nama file'),
                    suffixText: '.http',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  value: template,
                  decoration: InputDecoration(
                    labelText: dialogContext.tr('Isi awal'),
                    border: const OutlineInputBorder(),
                  ),
                  items: <DropdownMenuItem<int>>[
                    for (var index = 0; index < _kTemplateNames.length; index++)
                      DropdownMenuItem<int>(
                        value: index,
                        child: Text(dialogContext.tr(_kTemplateNames[index])),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => template = value);
                    }
                  },
                ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(dialogContext.tr('Batal')),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(nameController.text),
                child: Text(dialogContext.tr('Buat file')),
              ),
            ],
          ),
        );
      },
    );
    nameController.dispose();
    if (name == null || !context.mounted) {
      return;
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final workspace = context.read<WorkspaceService>();
    final root = workspace.rootDirectory;
    if (root == null) {
      return;
    }
    try {
      final file = await _uniqueHttpFile(root, trimmed);
      await file.writeAsString(_kTemplateBodies[template]);
      await workspace.refresh();
      if (!context.mounted) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => HttpClientScreen(
            title: baseNameOf(file.path),
            content: _kTemplateBodies[template],
            path: file.path,
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal membuat file: {error}', {'error': error}),
          ),
        ),
      );
    }
  }

  Future<File> _uniqueHttpFile(Directory root, String rawName) async {
    var name = rawName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();
    if (name.isEmpty) {
      name = 'request.http';
    }
    if (!name.toLowerCase().endsWith('.http')) {
      name = '$name.http';
    }
    var file = File('${root.path}/$name');
    if (!await file.exists()) {
      return file;
    }
    final stem = name.substring(0, name.length - 5);
    var counter = 2;
    while (await file.exists()) {
      file = File('${root.path}/$stem-$counter.http');
      counter++;
    }
    return file;
  }

  Future<void> _createSample(BuildContext context) async {
    final workspace = context.read<WorkspaceService>();
    final root = workspace.rootDirectory;
    if (root == null) {
      return;
    }
    try {
      var file = File('${root.path}/api.http');
      var counter = 2;
      while (await file.exists()) {
        file = File('${root.path}/api-$counter.http');
        counter++;
      }
      await file.writeAsString(kSampleHttpFile);
      await workspace.refresh();
      if (!context.mounted) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => HttpClientScreen(
            title: baseNameOf(file.path),
            content: kSampleHttpFile,
            path: file.path,
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal membuat file contoh: {error}', {
              'error': error,
            }),
          ),
        ),
      );
    }
  }
}

class _EmptyHttpFiles extends StatelessWidget {
  const _EmptyHttpFiles({
    required this.onCreateFile,
    required this.onCreateSample,
  });

  final VoidCallback onCreateFile;
  final VoidCallback onCreateSample;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.http, size: 64, color: scheme.primary),
            const SizedBox(height: 16),
            Text(
              context.tr('Belum ada file .http'),
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              context.tr(
                'Buat file contoh berisi request GET dan POST, lalu jalankan '
                'langsung dari sini.',
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onCreateFile,
              icon: const Icon(Icons.note_add_outlined),
              label: Text(context.tr('File .http baru')),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onCreateSample,
              icon: const Icon(Icons.auto_awesome_outlined),
              label: Text(context.tr('Buat contoh api.http')),
            ),
          ],
        ),
      ),
    );
  }
}
