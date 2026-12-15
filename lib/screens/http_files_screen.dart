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
            tooltip: context.tr('Buat contoh api.http'),
            icon: const Icon(Icons.note_add_outlined),
            onPressed: () => _createSample(context),
          ),
        ],
      ),
      body: files.isEmpty
          ? _EmptyHttpFiles(onCreate: () => _createSample(context))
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
                      'File .http berisi request; pisahkan dengan ###.',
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
  const _EmptyHttpFiles({required this.onCreate});

  final VoidCallback onCreate;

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
              onPressed: onCreate,
              icon: const Icon(Icons.note_add_outlined),
              label: Text(context.tr('Buat contoh api.http')),
            ),
          ],
        ),
      ),
    );
  }
}
