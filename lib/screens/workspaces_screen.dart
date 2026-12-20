import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/git_remote.dart';
import '../core/git_repository.dart';
import '../core/i18n.dart';
import '../core/saf_folder.dart';
import '../core/workspace_registry.dart';
import '../services/editor_session.dart';
import '../services/git_credentials_service.dart';
import '../services/saf_folder_service.dart';
import '../services/ssh_service.dart';
import '../services/workspace_service.dart';
import '../widgets/import_progress_dialog.dart';
import '../widgets/remote_form_dialog.dart';
import 'saf_folder_browser_screen.dart';

/// Daftar proyek Ncode: pindah proyek, buat, ganti nama, dan hapus.
class WorkspacesScreen extends StatelessWidget {
  const WorkspacesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<WorkspaceService>();
    final safFolders = context.watch<SafFolderService>();
    final activeId = service.activeId;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Proyek')),
        actions: <Widget>[
          IconButton(
            tooltip: context.tr('Clone dari remote'),
            icon: const Icon(Icons.cloud_download_outlined),
            onPressed: () => _clone(context),
          ),
          IconButton(
            tooltip: context.tr('Proyek dari folder'),
            icon: const Icon(Icons.drive_folder_upload_outlined),
            onPressed: () => _importFolder(context),
          ),
          IconButton(
            tooltip: context.tr('Proyek baru'),
            icon: const Icon(Icons.add),
            onPressed: () => _create(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        children: <Widget>[
          for (final workspace in service.workspaces)
            _WorkspaceCard(
              workspace: workspace,
              active: workspace.id == activeId,
              canDelete: !workspace.isDefault,
              onOpen: () => _activate(context, workspace),
              onRename: () => _rename(context, workspace),
              onDuplicate: () => _duplicate(context, workspace),
              onDelete: () => _delete(context, workspace),
            ),
          if (safFolders.isSupported || safFolders.folders.isNotEmpty) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Icon(
                  Icons.folder_shared_outlined,
                  size: 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr('Folder eksternal (SAF)'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (safFolders.folders.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  context.tr(
                    'Belum ada folder eksternal. Tambahkan folder dari '
                    'penyimpanan HP lewat pemilih folder sistem; Ncode hanya '
                    'mendapat akses ke folder yang kamu pilih.',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            for (final folder in safFolders.folders)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(
                    Icons.folder_outlined,
                    color: Color(0xFFFBBF24),
                  ),
                  title: Text(context.tr(folder.name)),
                  subtitle: Text(context.tr('Akses langsung via SAF')),
                  onTap: () => _openSafFolder(context, folder),
                  trailing: IconButton(
                    tooltip: context.tr('Hapus dari daftar'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _removeSafFolder(context, folder),
                  ),
                ),
              ),
            if (safFolders.isSupported)
              OutlinedButton.icon(
                onPressed: () => _addSafFolder(context),
                icon: const Icon(Icons.create_new_folder_outlined),
                label: Text(context.tr('Tambah folder eksternal (SAF)')),
              ),
          ],
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                context.tr(
                  'Setiap proyek punya folder dan tab sendiri. Proyek '
                  'disimpan di penyimpanan internal aplikasi; ekspor ZIP '
                  'untuk memindahkannya ke perangkat lain. Fitur Proyek dari '
                  'folder menyalin folder dari penyimpanan HP menjadi proyek '
                  'baru tanpa mengubah folder aslinya. Clone dari remote '
                  'mengambil repositori Git HTTPS menjadi proyek baru. '
                  'Folder eksternal (SAF) dibaca/ditulis langsung lewat izin '
                  'folder dari sistem tanpa izin storage luas.',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _create(context),
            icon: const Icon(Icons.create_new_folder_outlined),
            label: Text(context.tr('Proyek baru')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _importFolder(context),
            icon: const Icon(Icons.drive_folder_upload_outlined),
            label: Text(context.tr('Proyek dari folder')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _clone(context),
            icon: const Icon(Icons.cloud_download_outlined),
            label: Text(context.tr('Clone dari remote')),
          ),
        ],
      ),
    );
  }

  Future<void> _activate(
    BuildContext context,
    WorkspaceInfo workspace,
  ) async {
    final service = context.read<WorkspaceService>();
    if (service.activeId == workspace.id) {
      Navigator.of(context).pop();
      return;
    }
    await service.switchWorkspace(workspace.id);
    if (!context.mounted) {
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _create(BuildContext context) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _ProjectNameDialog(
        title: context.tr('Proyek baru'),
      ),
    );
    if (name == null || !context.mounted) {
      return;
    }

    final service = context.read<WorkspaceService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final workspace = await service.createWorkspace(name);
      if (!context.mounted) {
        return;
      }
      final message = context.tr('Proyek "{name}" dibuat', {
        'name': workspace.name,
      });
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal membuat proyek: {error}', {'error': error}),
          ),
        ),
      );
    }
  }

  Future<void> _clone(BuildContext context) async {
    final result = await showRemoteFormDialog(context, cloneMode: true);
    if (result == null || !context.mounted) {
      return;
    }
    final service = context.read<WorkspaceService>();
    final ssh = context.read<SshService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final sshProfile = result.sshProfileId.trim().isEmpty
          ? null
          : ssh.profileById(result.sshProfileId.trim());
      if (result.sshProfileId.trim().isNotEmpty && sshProfile == null) {
        throw const GitRemoteException(
          'Profil SSH untuk remote ini tidak ditemukan. Atur ulang remote dan '
          'pilih profil SSH.',
        );
      }
      final knownHosts = Map<String, String>.of(ssh.knownHosts);
      final workspace = await ImportProgress.run<WorkspaceInfo>(
        context,
        context.tr('Meng-clone repositori…'),
        () => service.createClonedWorkspace(
          name: result.projectName,
          url: result.url,
          credentials: GitRemoteCredentials(
            username: result.username,
            token: result.token,
            sshProfileId: result.sshProfileId,
          ),
          sshProfile: sshProfile,
          knownHosts: knownHosts,
          depth: result.cloneDepth,
        ),
      );
      if (!context.mounted) {
        return;
      }
      await GitCredentialsService.saveForUrl(
        result.url,
        username: result.username,
        token: result.token,
        sshProfileId: result.sshProfileId,
      );
      final message = context.tr(
        'Proyek "{name}" di-clone dari remote',
        {'name': workspace.name},
      );
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal clone dari remote: {error}', {
              'error': _remoteErrorText(context, error),
            }),
          ),
        ),
      );
    }
  }

  Future<void> _openSafFolder(
    BuildContext context,
    SafFolderInfo folder,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SafFolderBrowserScreen(folder: folder),
      ),
    );
  }

  Future<void> _addSafFolder(BuildContext context) async {
    final service = context.read<SafFolderService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final folder = await service.addFolder();
      if (folder == null) {
        return;
      }
      if (!context.mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Folder eksternal ditambahkan: {name}', {
              'name': folder.name,
            }),
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal menambahkan folder eksternal: {error}', {
              'error': error,
            }),
          ),
        ),
      );
    }
  }

  Future<void> _removeSafFolder(
    BuildContext context,
    SafFolderInfo folder,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Hapus dari daftar?')),
        content: Text(
          dialogContext.tr(
            'Folder "{name}" dilepas dari Ncode. File di perangkat tidak '
            'dihapus.',
            {'name': folder.name},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Hapus dari daftar')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    await context.read<SafFolderService>().removeFolder(folder.id);
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Folder eksternal dilepas: {name}', {
            'name': folder.name,
          }),
        ),
      ),
    );
  }

  Future<void> _importFolder(BuildContext context) async {
    final service = context.read<WorkspaceService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final workspace = await ImportProgress.run<WorkspaceInfo?>(
        context,
        context.tr('Pilih folder lalu salin jadi proyek…'),
        () => service.createWorkspaceFromFolder(),
      );
      if (!context.mounted) {
        return;
      }
      if (workspace == null) {
        messenger.showSnackBar(
          SnackBar(content: Text(context.tr('Impor folder dibatalkan'))),
        );
        return;
      }
      final message = context.tr(
        'Proyek "{name}" dibuat dari folder',
        {'name': workspace.name},
      );
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal mengimpor folder: {error}', {'error': error}),
          ),
        ),
      );
    }
  }

  Future<void> _duplicate(
    BuildContext context,
    WorkspaceInfo workspace,
  ) async {
    final service = context.read<WorkspaceService>();
    final session = context.read<EditorSession>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final duplicate = await ImportProgress.run<WorkspaceInfo?>(
        context,
        context.tr('Menduplikasi proyek…'),
        () async {
          // Perubahan yang masih di buffer editor ikut tersalin.
          await session.saveAll();
          return service.duplicateWorkspace(workspace.id);
        },
      );
      if (!context.mounted) {
        return;
      }
      if (duplicate == null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(context.tr('Gagal menduplikasi proyek')),
          ),
        );
        return;
      }
      final message = context.tr(
        'Proyek "{name}" diduplikasi',
        {'name': duplicate.name},
      );
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal menduplikasi proyek: {error}', {
              'error': error,
            }),
          ),
        ),
      );
    }
  }

  Future<void> _rename(
    BuildContext context,
    WorkspaceInfo workspace,
  ) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _ProjectNameDialog(
        title: context.tr('Ganti nama proyek'),
        initial: workspace.name,
      ),
    );
    if (name == null || !context.mounted) {
      return;
    }
    await context.read<WorkspaceService>().renameWorkspace(
          workspace.id,
          name,
        );
  }

  Future<void> _delete(
    BuildContext context,
    WorkspaceInfo workspace,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('Hapus proyek')),
        content: Text(
          dialogContext.tr(
            'Hapus proyek "{name}"? Semua file di folder proyek ini akan '
            'dihapus permanen.',
            {'name': workspace.name},
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }

    final service = context.read<WorkspaceService>();
    final session = context.read<EditorSession>();
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await service.deleteWorkspace(workspace.id);
    if (deleted) {
      await session.store.clearWorkspace(workspace.id);
    }
    if (!context.mounted) {
      return;
    }
    final message = context.tr(
      deleted ? 'Proyek dihapus' : 'Gagal menghapus proyek',
    );
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}

class _WorkspaceCard extends StatelessWidget {
  const _WorkspaceCard({
    required this.workspace,
    required this.active,
    required this.canDelete,
    required this.onOpen,
    required this.onRename,
    required this.onDuplicate,
    required this.onDelete,
  });

  final WorkspaceInfo workspace;
  final bool active;
  final bool canDelete;
  final VoidCallback onOpen;
  final VoidCallback onRename;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: active ? primary.withOpacity(0.10) : null,
      child: ListTile(
        leading: Icon(
          active ? Icons.folder_special_outlined : Icons.folder_outlined,
          color: active ? primary : null,
        ),
        title: Text(
          workspace.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        subtitle: Text(
          active
              ? context.tr('Sedang dibuka')
              : context.tr(
                  workspace.isDefault
                      ? 'Proyek bawaan · ketuk untuk membuka'
                      : 'Ketuk untuk membuka',
                ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (active) Icon(Icons.check_circle, color: primary),
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'open':
                    onOpen();
                  case 'rename':
                    onRename();
                  case 'duplicate':
                    onDuplicate();
                  case 'delete':
                    onDelete();
                }
              },
              itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                if (!active)
                  PopupMenuItem<String>(
                    value: 'open',
                    child: Text(menuContext.tr('Buka')),
                  ),
                PopupMenuItem<String>(
                  value: 'rename',
                  child: Text(menuContext.tr('Ganti nama')),
                ),
                PopupMenuItem<String>(
                  value: 'duplicate',
                  child: Text(menuContext.tr('Duplikat proyek')),
                ),
                if (canDelete)
                  PopupMenuItem<String>(
                    value: 'delete',
                    child: Text(menuContext.tr('Hapus')),
                  ),
              ],
            ),
          ],
        ),
        onTap: onOpen,
      ),
    );
  }
}

class _ProjectNameDialog extends StatefulWidget {
  const _ProjectNameDialog({required this.title, this.initial = ''});

  final String title;
  final String initial;

  @override
  State<_ProjectNameDialog> createState() => _ProjectNameDialogState();
}

class _ProjectNameDialogState extends State<_ProjectNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: context.tr('Nama proyek'),
          hintText: context.tr('Contoh: Blog pribadi'),
          border: const OutlineInputBorder(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Batal')),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(context.tr('Simpan')),
        ),
      ],
    );
  }
}

String _remoteErrorText(BuildContext context, Object error) {
  if (error is GitRemoteException) {
    return context.tr(error.message, error.args);
  }
  if (error is GitObjectException) {
    return context.tr(error.message, error.args);
  }
  if (error is GitWorkingTreeDirty) {
    return context.tr(error.message, error.args);
  }
  if (error is GitBranchNotMerged) {
    return context.tr(error.message, error.args);
  }
  return '$error';
}
