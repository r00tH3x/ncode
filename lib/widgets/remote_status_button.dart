import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/remote_file.dart';
import '../models/editor_document.dart';
import '../screens/ssh_session_screen.dart';
import '../services/editor_session.dart';
import '../services/remote_edit_service.dart';
import '../services/ssh_service.dart';
import '../services/workspace_service.dart';

/// Indikator status file remote di toolbar editor.
///
/// Ketuk untuk melihat detail, menyimpan paksa, memuat ulang dari server,
/// atau membuka kembali sesi SSH saat koneksinya sudah terputus.
class RemoteStatusButton extends StatelessWidget {
  const RemoteStatusButton({super.key, required this.doc});

  final EditorDocument doc;

  @override
  Widget build(BuildContext context) {
    final ref = doc.remote;
    if (ref == null) {
      return const SizedBox.shrink();
    }
    final remote = context.watch<RemoteEditService>();
    final connected = remote.isConnected(ref.profileId);
    final uploading = remote.isUploadingFor(ref);
    final error = remote.errorFor(ref);
    final conflict = remote.hasConflict(ref);
    final scheme = Theme.of(context).colorScheme;

    final IconData icon;
    Color? color;
    if (conflict) {
      icon = Icons.sync_problem;
      color = scheme.error;
    } else if (error != null) {
      icon = Icons.cloud_off;
      color = scheme.error;
    } else if (!connected) {
      icon = Icons.cloud_off_outlined;
      color = scheme.onSurfaceVariant;
    } else {
      icon = Icons.cloud_done_outlined;
      color = scheme.primary;
    }

    return IconButton(
      tooltip: context.tr('File remote: {target}', {'target': ref.target}),
      visualDensity: VisualDensity.compact,
      iconSize: 20,
      icon: uploading
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.primary,
              ),
            )
          : Icon(icon, color: color),
      onPressed: () => _showDetails(context, ref),
    );
  }

  Future<void> _showDetails(BuildContext context, RemoteFileRef ref) async {
    final remote = context.read<RemoteEditService>();
    final session = context.read<EditorSession>();

    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final connected = remote.isConnected(ref.profileId);
        final uploading = remote.isUploadingFor(ref);
        final error = remote.errorFor(ref);
        final conflict = remote.hasConflict(ref);
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: Text(dialogContext.tr('File remote')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                <String>[
                  ref.label,
                  ref.target,
                  ref.remotePath,
                ].join('\n'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
              const SizedBox(height: 12),
              Text(
                uploading
                    ? dialogContext.tr('Mengunggah ke server…')
                    : connected
                        ? dialogContext.tr('Tersambung ke server.')
                        : dialogContext.tr(
                            'Koneksi SSH tidak aktif. File tetap aman di '
                            'salinan lokal sampai tersambung lagi.',
                          ),
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (conflict) ...[
                const SizedBox(height: 10),
                Text(
                  dialogContext.tr(
                    'File di server berubah sejak terakhir dimuat. Simpan '
                    'paksa akan menimpa versi server, atau muat ulang untuk '
                    'mengambil versi server.',
                  ),
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(
                  error,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actionsOverflowDirection: VerticalDirection.down,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.tr('Tutup')),
            ),
            if (!connected)
              FilledButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop('connect'),
                icon: const Icon(Icons.link),
                label: Text(dialogContext.tr('Buka sesi SSH')),
              ),
            if (connected)
              TextButton(
                onPressed: uploading
                    ? null
                    : () => Navigator.of(dialogContext).pop('reload'),
                child: Text(dialogContext.tr('Muat ulang dari server')),
              ),
            if (connected)
              FilledButton(
                onPressed: uploading
                    ? null
                    : () => Navigator.of(dialogContext).pop(
                          conflict ? 'force' : 'save',
                        ),
                child: Text(
                  dialogContext.tr(
                    conflict ? 'Timpa versi server' : 'Simpan sekarang',
                  ),
                ),
              ),
          ],
        );
      },
    );

    if (action == null || !context.mounted) {
      return;
    }
    switch (action) {
      case 'save':
      case 'force':
        await session.save(doc, forceRemote: action == 'force');
        if (!context.mounted) {
          return;
        }
        final error = remote.errorFor(ref);
        final conflict = remote.hasConflict(ref);
        _showMessage(
          context,
          error == null && !conflict
              ? context.tr('Tersimpan ke server: {path}', {
                  'path': ref.remotePath,
                })
              : conflict
                  ? context.tr(
                      'File di server masih berbeda. Muat ulang atau timpa '
                      'versi server.',
                    )
                  : context.tr('Gagal menyimpan ke server: {error}', {
                      'error': error,
                    }),
        );
      case 'reload':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(dialogContext.tr('Muat ulang dari server?')),
            content: Text(
              dialogContext.tr(
                'Perubahan yang belum tersimpan di editor akan hilang.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(dialogContext.tr('Batal')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(dialogContext.tr('Muat ulang')),
              ),
            ],
          ),
        );
        if (confirmed != true) {
          return;
        }
        try {
          final bytes = await remote.readFile(ref);
          final path = await remote.writeMirror(ref, bytes);
          if (!context.mounted) {
            return;
          }
          await session.reloadFromDisk(path);
          remote.clearError(ref);
          if (!context.mounted) {
            return;
          }
          _showMessage(
            context,
            context.tr('Dimuat ulang dari server: {path}', {
              'path': ref.remotePath,
            }),
          );
        } catch (error) {
          if (!context.mounted) {
            return;
          }
          _showMessage(
            context,
            context.tr('Gagal memuat dari server: {error}', {
              'error': error,
            }),
          );
        }
      case 'connect':
        final profile = context.read<SshService>().profileById(ref.profileId);
        if (profile == null) {
          _showMessage(
            context,
            context.tr('Koneksi SSH tidak ditemukan.'),
          );
          return;
        }
        final workspace = context.read<WorkspaceService>();
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SshSessionScreen(
              profileId: profile.id,
              projectRoot: workspace.rootPath,
              projectName: workspace.activeWorkspaceName,
            ),
          ),
        );
    }
  }

  void _showMessage(BuildContext context, String message) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
