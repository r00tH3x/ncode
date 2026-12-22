import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/dev_server_config.dart';
import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../services/dev_server_service.dart';
import '../services/project_io_service.dart';
import '../services/template_service.dart';
import '../services/workspace_service.dart';
import '../widgets/import_progress_dialog.dart';
import '../widgets/zip_export_dialog.dart';
import 'template_picker_screen.dart';

/// Membuat proyek baru dari template bawaan atau template plugin aktif.
Future<void> newProjectFromTemplate(BuildContext context) async {
  final template = await showTemplatePicker(context);
  if (template == null || !context.mounted) {
    return;
  }
  final workspace = context.read<WorkspaceService>();
  try {
    final path = await applyTemplate(workspace, template);
    if (!context.mounted) {
      return;
    }
    final folder = baseNameOf(path);
    String? serverProfile;
    final devServer = template.devServer;
    final workspaceId = workspace.activeId;
    if (devServer != null && workspaceId != null) {
      final service = context.read<DevServerService>();
      final profiles = service.projectProfiles(workspaceId);
      final profileId = 'template-${template.id}';
      final profile = DevServerProfile(
        id: profileId,
        name: template.name,
        config: DevServerConfig(
          root: folder,
          port: devServer.port,
          runtime: DevServerRuntime.node,
          nodeEntry: devServer.nodeEntry,
        ),
      );
      try {
        await service.saveProjectProfiles(
          workspaceId,
          profiles.upsert(profile).withActive(profileId),
        );
        serverProfile = template.name;
      } catch (_) {
        // Template tetap terpakai walau profil Dev Server gagal disimpan.
      }
    }
    if (!context.mounted) {
      return;
    }
    final message = serverProfile == null
        ? context.tr('Folder "{name}" dibuat dari template', {'name': folder})
        : context.tr(
            'Folder "{folder}" dibuat. Profil Dev Server "{profile}" aktif; '
            'buka Dev Server lalu tekan Mulai server.',
            <String, Object?>{
              'folder': folder,
              'profile': serverProfile,
            },
          );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  } catch (error) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Gagal membuat template: {error}', {'error': error}),
        ),
      ),
    );
  }
}

Future<void> importProjectFolder(BuildContext context) async {
  final workspace = context.read<WorkspaceService>();
  try {
    final summary = await ImportProgress.run(
      context,
      context.tr('Mengimpor folder…'),
      () => ProjectIoService.importFolder(workspace),
    );
    if (summary == null || !context.mounted) {
      return;
    }
    _showImported(context, summary);
  } catch (error) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Gagal mengimpor folder: {error}', {'error': error}),
        ),
      ),
    );
  }
}

Future<void> importProjectFiles(BuildContext context) async {
  final workspace = context.read<WorkspaceService>();
  try {
    final summary = await ProjectIoService.importFiles(workspace);
    if (summary == null || !context.mounted) {
      return;
    }
    _showImported(context, summary);
  } catch (error) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Gagal mengimpor file: {error}', {'error': error}),
        ),
      ),
    );
  }
}

Future<void> importProjectZip(BuildContext context) async {
  final workspace = context.read<WorkspaceService>();
  try {
    final summary = await ProjectIoService.importZip(workspace);
    if (summary == null || !context.mounted) {
      return;
    }
    _showImported(context, summary);
  } catch (error) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Gagal mengimpor ZIP: {error}', {'error': error}),
        ),
      ),
    );
  }
}

Future<void> exportProjectZip(BuildContext context) async {
  final workspace = context.read<WorkspaceService>();
  try {
    final task = await ProjectIoService.startExportZip(workspace);
    if (task == null || !context.mounted) {
      return;
    }
    final outcome = await ZipExportDialog.run(context, task);
    if (!context.mounted) {
      return;
    }
    if (outcome.cancelled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Ekspor ZIP dibatalkan'))),
      );
      return;
    }
    final result = outcome.result;
    if (result == null) {
      throw outcome.error ?? 'Ekspor ZIP gagal';
    }
    await ProjectIoService.shareFile(File(result.path));
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('ZIP proyek siap dibagikan ({name})', {
            'name': baseNameOf(result.path),
          }),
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
          context.tr('Gagal mengekspor ZIP: {error}', {'error': error}),
        ),
      ),
    );
  }
}

void _showImported(BuildContext context, ImportSummary summary) {
  final content = summary.fileCount == 1
      ? context.tr('1 file diimpor ke "{folder}"', {
          'folder': summary.folderName,
        })
      : context.tr('{count} file diimpor ke "{folder}"', {
          'count': summary.fileCount,
          'folder': summary.folderName,
        });
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(content)),
  );
}
