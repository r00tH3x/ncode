import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../core/project_format.dart';
import '../services/editor_session.dart';
import '../services/workspace_service.dart';
import '../widgets/import_progress_dialog.dart';

/// Menampilkan konfirmasi lalu merapikan semua file proyek yang didukung.
Future<void> formatProjectWithConfirmation(BuildContext context) async {
  final workspace = context.read<WorkspaceService>();
  if (workspace.allFiles.isEmpty) {
    await workspace.refresh();
    if (!context.mounted) {
      return;
    }
  }
  final candidates = workspace.allFiles
      .where(
        (entry) => isProjectFormatCandidate(entry.path, size: entry.size),
      )
      .toList();
  if (candidates.isEmpty) {
    _showSnack(
      context,
      context.tr('Tidak ada file yang bisa dirapikan di proyek ini.'),
    );
    return;
  }

  final projectName = workspace.activeWorkspaceName;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.tr('Rapikan seluruh proyek')),
      content: Text(
        dialogContext.tr(
          'Formatter lokal akan merapikan {count} file yang didukung di '
          'proyek "{project}". File biner, file besar, dan bahasa yang belum '
          'didukung dilewati. Perubahan yang belum disimpan akan disimpan '
          'dulu.',
          {'count': candidates.length, 'project': projectName},
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(dialogContext.tr('Batal')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(dialogContext.tr('Rapikan')),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) {
    return;
  }

  final session = context.read<EditorSession>();
  // Simpan perubahan yang masih tertunda dulu supaya isi editor tidak
  // menimpa hasil format saat dimuat ulang.
  await session.saveAll();
  if (!context.mounted) {
    return;
  }

  final progressLabel = context.tr('Merapikan seluruh proyek…');
  ProjectFormatResult result;
  try {
    result = await ImportProgress.run(
      context,
      progressLabel,
      () => formatProjectFiles(
        paths: candidates.map((entry) => entry.path),
      ),
    );
  } catch (error) {
    if (!context.mounted) {
      return;
    }
    _showSnack(
      context,
      context.tr('Gagal merapikan proyek: {error}', {'error': error}),
    );
    return;
  }
  if (!context.mounted) {
    return;
  }

  for (final path in result.changedPaths) {
    await session.reloadFromDisk(path);
  }
  if (!context.mounted) {
    return;
  }

  final rootPath = workspace.rootPath;
  if (result.filesChanged == 0 && !result.hasFailures) {
    final skipped = result.filesSkipped;
    _showSnack(
      context,
      skipped > 0
          ? context.tr('Semua file sudah rapi. {skipped} file dilewati.', {
              'skipped': skipped,
            })
          : context.tr('Semua file sudah rapi.'),
    );
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.tr('Selesai merapikan proyek')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              dialogContext.tr(
                '{changed} file dirapikan, {unchanged} sudah rapi, '
                '{skipped} dilewati.',
                {
                  'changed': result.filesChanged,
                  'unchanged': result.filesUnchanged,
                  'skipped': result.filesSkipped,
                },
              ),
            ),
            if (result.hasFailures) ...[
              const SizedBox(height: 4),
              Text(
                dialogContext.tr('{failed} file gagal dirapikan.', {
                  'failed': result.failures.length,
                }),
                style: TextStyle(
                  color: Theme.of(dialogContext).colorScheme.error,
                ),
              ),
            ],
            if (result.changedPaths.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                dialogContext.tr('File yang dirapikan'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              for (final path in result.changedPaths)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    _relativeToRoot(rootPath, path),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
            if (result.hasFailures) ...[
              const SizedBox(height: 12),
              Text(
                dialogContext.tr('Gagal dirapikan'),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(dialogContext).colorScheme.error,
                ),
              ),
              const SizedBox(height: 4),
              for (final failure in result.failures)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    '${_relativeToRoot(rootPath, failure.path)}: '
                    '${failure.message}',
                    style: TextStyle(
                      color: Theme.of(dialogContext).colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(dialogContext.tr('Tutup')),
        ),
      ],
    ),
  );
  if (!context.mounted) {
    return;
  }
  _showSnack(
    context,
    result.hasFailures
        ? context.tr('{changed} file dirapikan, {failed} file gagal.', {
            'changed': result.filesChanged,
            'failed': result.failures.length,
          })
        : context.tr(
            '{changed} file dirapikan, {unchanged} sudah rapi, '
            '{skipped} dilewati.',
            {
              'changed': result.filesChanged,
              'unchanged': result.filesUnchanged,
              'skipped': result.filesSkipped,
            },
          ),
  );
}

void _showSnack(BuildContext context, String message) {
  if (!context.mounted) {
    return;
  }
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

String _relativeToRoot(String rootPath, String path) {
  final root = rootPath.replaceAll('\\', '/');
  final normalized = path.replaceAll('\\', '/');
  if (root.isNotEmpty) {
    final prefix = root.endsWith('/') ? root : '$root/';
    if (normalized.startsWith(prefix)) {
      return normalized.substring(prefix.length);
    }
  }
  return baseNameOf(path);
}
