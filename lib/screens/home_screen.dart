import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_info.dart';
import '../core/file_utils.dart';
import '../core/language_registry.dart';
import '../services/editor_session.dart';
import '../services/project_io_service.dart';
import '../services/template_service.dart';
import '../services/workspace_service.dart';
import '../widgets/file_explorer.dart';
import '../widgets/quick_open_sheet.dart';
import 'editor_screen.dart';
import 'project_search_screen.dart';
import 'settings_screen.dart';
import 'snippet_manager_screen.dart';
import 'template_picker_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final activePath = context.watch<EditorSession>().active?.path;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.terminal, size: 22),
            SizedBox(width: 8),
            Text(kAppName),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Cari file (quick open)',
            onPressed: () => _openQuickOpen(context),
            icon: const Icon(Icons.manage_search),
          ),
          IconButton(
            tooltip: 'Cari di proyek',
            onPressed: () => _openProjectSearch(context),
            icon: const Icon(Icons.search),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'template') {
                await _newFromTemplate(context);
              } else if (value == 'snippets') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SnippetManagerScreen(),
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
              } else if (value == 'settings') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              }
            },
            itemBuilder: (_) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'template',
                child: Text('Proyek dari template'),
              ),
              PopupMenuItem<String>(
                value: 'snippets',
                child: Text('Snippet saya'),
              ),
              PopupMenuDivider(),
              PopupMenuItem<String>(
                value: 'import_folder',
                child: Text('Impor folder'),
              ),
              PopupMenuItem<String>(
                value: 'import_files',
                child: Text('Impor file'),
              ),
              PopupMenuItem<String>(
                value: 'import_zip',
                child: Text('Impor ZIP'),
              ),
              PopupMenuItem<String>(
                value: 'export_zip',
                child: Text('Ekspor ZIP'),
              ),
              PopupMenuDivider(),
              PopupMenuItem<String>(
                value: 'settings',
                child: Text('Pengaturan'),
              ),
            ],
          ),
        ],
      ),
      body: FileExplorer(
        activePath: activePath,
        onOpenDocument: (path, text) async {
          final session = context.read<EditorSession>();
          session.open(
            path: path,
            text: text,
            language: languageForPath(path),
          );

          await Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const EditorScreen()),
          );
          if (!context.mounted) {
            return;
          }
          await context.read<WorkspaceService>().refresh();
        },
      ),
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
        if (isBinaryFile(entry.path)) {
          if (!context.mounted) {
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('File biner tidak bisa dibuka')),
          );
          return;
        }

        try {
          final text = await workspace.readText(entry.path);
          if (!context.mounted) {
            return;
          }
          final session = context.read<EditorSession>();
          session.open(
            path: entry.path,
            text: text,
            language: languageForPath(entry.path),
          );

          await Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const EditorScreen()),
          );
          if (!context.mounted) {
            return;
          }
          await workspace.refresh();
        } catch (error) {
          if (!context.mounted) {
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Gagal membuka file: $error')),
          );
        }
      },
    );
  }

  Future<void> _openProjectSearch(BuildContext context) async {
    await openProjectSearch(
      context,
      onOpen: (match) async {
        final workspace = context.read<WorkspaceService>();
        try {
          final text = await workspace.readText(match.path);
          if (!context.mounted) {
            return;
          }
          final session = context.read<EditorSession>();
          final doc = session.open(
            path: match.path,
            text: text,
            language: languageForPath(match.path),
          );
          doc.controller.selection = TextSelection.collapsed(
            offset: match.offset.clamp(0, text.length).toInt(),
          );

          await Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const EditorScreen()),
          );
          if (!context.mounted) {
            return;
          }
          await workspace.refresh();
        } catch (error) {
          if (!context.mounted) {
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Gagal membuka hasil: $error')),
          );
        }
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
          content: Text('Folder "${baseNameOf(path)}" dibuat dari template'),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuat template: $error')),
      );
    }
  }

  Future<void> _importFolder(BuildContext context) async {
    final workspace = context.read<WorkspaceService>();
    try {
      final summary = await ProjectIoService.importFolder(workspace);
      if (summary == null || !context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${summary.fileCount} file diimpor ke "${summary.folderName}"',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengimpor folder: $error')),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${summary.fileCount} file diimpor ke "${summary.folderName}"',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengimpor file: $error')),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${summary.fileCount} file diimpor ke "${summary.folderName}"',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengimpor ZIP: $error')),
      );
    }
  }

  Future<void> _exportZip(BuildContext context) async {
    final workspace = context.read<WorkspaceService>();
    try {
      final file = await ProjectIoService.exportZip(workspace);
      if (file == null || !context.mounted) {
        return;
      }
      await ProjectIoService.shareFile(file);
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ZIP proyek siap dibagikan (${baseNameOf(file.path)})'),
        ),
      );
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengekspor ZIP: $error')),
      );
    }
  }
}
