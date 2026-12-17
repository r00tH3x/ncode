import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_info.dart';
import '../core/file_utils.dart';
import '../core/i18n.dart';
import '../services/editor_session.dart';
import '../services/file_open_service.dart';
import '../services/project_io_service.dart';
import '../services/template_service.dart';
import '../services/workspace_service.dart';
import '../widgets/file_explorer.dart';
import '../widgets/import_progress_dialog.dart';
import '../widgets/quick_open_sheet.dart';
import '../widgets/recent_files_sheet.dart';
import '../widgets/zip_export_dialog.dart';
import 'dev_server_screen.dart';
import 'editor_screen.dart';
import 'git_screen.dart';
import 'http_files_screen.dart';
import 'local_terminal_screen.dart';
import 'plugin_manager_screen.dart';
import 'project_format_action.dart';
import 'project_search_screen.dart';
import 'settings_screen.dart';
import 'snippet_manager_screen.dart';
import 'sqlite_studio_screen.dart';
import 'ssh_connections_screen.dart';
import 'template_picker_screen.dart';
import 'workspaces_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<EditorSession>();
    final workspace = context.watch<WorkspaceService>();
    final activePath = session.active?.path;

    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _openWorkspaces(context),
          child: Row(
            children: <Widget>[
              const Icon(Icons.terminal, size: 22),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Text(kAppName),
                    Text(
                      workspace.activeWorkspaceName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Cari file (quick open)'),
            onPressed: () => _openQuickOpen(context),
            icon: const Icon(Icons.manage_search),
          ),
          IconButton(
            tooltip: context.tr('Cari di proyek'),
            onPressed: () => _openProjectSearch(context),
            icon: const Icon(Icons.search),
          ),
          IconButton(
            tooltip: context.tr('Terakhir dibuka'),
            onPressed: () => _openRecent(context),
            icon: const Icon(Icons.history),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'workspaces') {
                await _openWorkspaces(context);
              } else if (value == 'template') {
                await _newFromTemplate(context);
              } else if (value == 'snippets') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SnippetManagerScreen(),
                  ),
                );
              } else if (value == 'plugins') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PluginManagerScreen(),
                  ),
                );
              } else if (value == 'import_folder') {
                await _importFolder(context);
              } else if (value == 'import_files') {
                await _importFiles(context);
              } else if (value == 'import_zip') {
                await _importZip(context);
              } else if (value == 'export_zip') {
                await _exportZip(context);
              } else if (value == 'format_project') {
                await formatProjectWithConfirmation(context);
              } else if (value == 'terminal') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LocalTerminalScreen(
                      projectRoot: workspace.rootPath,
                      projectName: workspace.activeWorkspaceName,
                    ),
                  ),
                );
              } else if (value == 'http_client') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const HttpFilesScreen(),
                  ),
                );
              } else if (value == 'dev_server') {
                final id = workspace.activeId;
                if (id != null) {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DevServerScreen(
                        workspaceId: id,
                        projectName: workspace.activeWorkspaceName,
                        projectRoot: workspace.rootPath,
                      ),
                    ),
                  );
                }
              } else if (value == 'sqlite_studio') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SqliteStudioScreen(
                      projectRoot: workspace.rootPath,
                      projectName: workspace.activeWorkspaceName,
                    ),
                  ),
                );
              } else if (value == 'ssh_client') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SshConnectionsScreen(),
                  ),
                );
              } else if (value == 'git_local') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const GitScreen(),
                  ),
                );
              } else if (value == 'settings') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              }
            },
            itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'workspaces',
                child: Text(menuContext.tr('Ganti proyek')),
              ),
              PopupMenuItem<String>(
                value: 'template',
                child: Text(menuContext.tr('Proyek dari template')),
              ),
              PopupMenuItem<String>(
                value: 'snippets',
                child: Text(menuContext.tr('Snippet saya')),
              ),
              PopupMenuItem<String>(
                value: 'plugins',
                child: Text(menuContext.tr('Kelola plugin')),
              ),
              const PopupMenuDivider(),
              PopupMenuItem<String>(
                value: 'import_folder',
                child: Text(menuContext.tr('Impor folder')),
              ),
              PopupMenuItem<String>(
                value: 'import_files',
                child: Text(menuContext.tr('Impor file')),
              ),
              PopupMenuItem<String>(
                value: 'import_zip',
                child: Text(menuContext.tr('Impor ZIP')),
              ),
              PopupMenuItem<String>(
                value: 'export_zip',
                child: Text(menuContext.tr('Ekspor ZIP')),
              ),
              PopupMenuItem<String>(
                value: 'format_project',
                child: Text(menuContext.tr('Rapikan seluruh proyek')),
              ),
              PopupMenuItem<String>(
                value: 'terminal',
                child: Text(menuContext.tr('Terminal lokal')),
              ),
              PopupMenuItem<String>(
                value: 'http_client',
                child: Text(menuContext.tr('HTTP client')),
              ),
              PopupMenuItem<String>(
                value: 'dev_server',
                child: Text(menuContext.tr('Dev server')),
              ),
              PopupMenuItem<String>(
                value: 'sqlite_studio',
                child: Text(menuContext.tr('SQLite Studio')),
              ),
              PopupMenuItem<String>(
                value: 'ssh_client',
                child: Text(menuContext.tr('SSH / SFTP')),
              ),
              PopupMenuItem<String>(
                value: 'git_local',
                child: Text(menuContext.tr('Git lokal')),
              ),
              const PopupMenuDivider(),
              PopupMenuItem<String>(
                value: 'settings',
                child: Text(menuContext.tr('Pengaturan')),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (session.documents.isNotEmpty)
            _ContinueSessionCard(
              count: session.documents.length,
              title: session.active?.title ?? '',
              onOpen: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const EditorScreen(),
                  ),
                );
              },
              onClose: () async {
                await session.closeAll();
              },
            ),
          Expanded(
            child: FileExplorer(
              activePath: activePath,
              onOpenDocument: (path) async {
                await FileOpenService.openEditor(
                  context,
                  path,
                  pushEditor: true,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openWorkspaces(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const WorkspacesScreen(),
      ),
    );
  }

  Future<void> _openRecent(BuildContext context) async {
    await showRecentFilesSheet(
      context,
      onOpen: (file) async {
        if (!context.mounted) {
          return;
        }
        await FileOpenService.openEditor(
          context,
          file.path,
          pushEditor: true,
        );
      },
    );
  }

  Future<void> _openQuickOpen(BuildContext context) async {
    final workspace = context.read<WorkspaceService>();
    if (workspace.allFiles.isEmpty) {
      await workspace.refresh();
      if (!context.mounted) {
        return;
      }
    }

    await showQuickOpenSheet(
      context: context,
      files: workspace.allFiles,
      onSelected: (entry) async {
        if (!context.mounted) {
          return;
        }
        await FileOpenService.openEditor(
          context,
          entry.path,
          pushEditor: true,
        );
      },
    );
  }

  Future<void> _openProjectSearch(BuildContext context) async {
    await openProjectSearch(
      context,
      onOpen: (match) async {
        if (!context.mounted) {
          return;
        }
        await FileOpenService.openEditor(
          context,
          match.path,
          pushEditor: true,
          selectionOffset: match.offset,
        );
      },
    );
  }

  Future<void> _newFromTemplate(BuildContext context) async {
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Folder "{name}" dibuat dari template', {
              'name': baseNameOf(path),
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
            context.tr('Gagal membuat template: {error}', {'error': error}),
          ),
        ),
      );
    }
  }

  void _showImported(
    BuildContext context,
    ImportSummary summary,
  ) {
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

  Future<void> _importFolder(BuildContext context) async {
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

  Future<void> _importFiles(BuildContext context) async {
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

  Future<void> _importZip(BuildContext context) async {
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

  Future<void> _exportZip(BuildContext context) async {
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
}

/// Kartu kecil di atas pohon proyek untuk membuka kembali tab sesi terakhir.
class _ContinueSessionCard extends StatelessWidget {
  const _ContinueSessionCard({
    required this.count,
    required this.title,
    required this.onOpen,
    required this.onClose,
  });

  final int count;
  final String title;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = title.isEmpty
        ? context.tr('{count} tab dari sesi terakhir', {'count': count})
        : context.tr('{title} · {count} tab dari sesi terakhir', {
            'title': title,
            'count': count,
          });

    return Material(
      color: scheme.secondaryContainer,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          child: Row(
            children: [
              Icon(Icons.restore, size: 18, color: scheme.onSecondaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
              TextButton(
                onPressed: onOpen,
                child: Text(context.tr('Buka')),
              ),
              IconButton(
                tooltip: context.tr('Tutup semua tab sesi'),
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                icon: Icon(Icons.close, color: scheme.onSecondaryContainer),
                onPressed: onClose,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
