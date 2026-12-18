import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_info.dart';
import '../core/i18n.dart';
import '../services/editor_session.dart';
import '../services/file_open_service.dart';
import '../services/workspace_service.dart';
import '../widgets/file_explorer.dart';
import '../widgets/quick_open_sheet.dart';
import '../widgets/recent_files_sheet.dart';
import 'editor_screen.dart';
import 'local_terminal_screen.dart';
import 'project_search_screen.dart';
import 'settings_screen.dart';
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
              } else if (value == 'terminal') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LocalTerminalScreen(
                      projectRoot: workspace.rootPath,
                      projectName: workspace.activeWorkspaceName,
                    ),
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
                value: 'terminal',
                child: Text(menuContext.tr('Terminal lokal')),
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
