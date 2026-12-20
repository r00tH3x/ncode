import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_code_editor/flutter_code_editor.dart';
import 'package:provider/provider.dart';

import '../autocomplete/emmet.dart';
import '../autocomplete/engine.dart';
import '../autocomplete/models.dart';
import '../autocomplete/snippet_tab.dart';
import '../autocomplete/specs.dart' show kCursorMarker;
import '../core/definition_resolver.dart';
import '../core/editor_nav.dart';
import '../core/editor_theme.dart';
import '../core/editor_commands.dart';
import '../core/file_icons.dart';
import '../core/file_utils.dart';
import '../core/formatter.dart';
import '../core/git_lfs.dart';
import '../core/git_remote.dart';
import '../core/i18n.dart';
import '../core/large_file.dart' show formatByteSize;
import '../core/language_registry.dart';
import '../core/plugin.dart';
import '../core/plugin_script.dart';
import '../core/project_index.dart';
import '../core/ssh_profile.dart';
import '../core/symbol_references.dart';
import '../models/editor_document.dart';
import '../services/editor_session.dart';
import '../services/file_open_service.dart';
import '../services/git_credentials_service.dart';
import '../services/git_worker.dart';
import '../services/local_history_service.dart';
import '../services/outline_service.dart';
import '../services/plugin_service.dart';
import '../services/plugin_workspace_access.dart';
import '../services/project_index_service.dart';
import '../services/saf_folder_service.dart';
import '../services/settings_service.dart';
import '../services/snippet_service.dart';
import '../services/ssh_service.dart';
import '../services/workspace_service.dart';
import '../widgets/completion_bar.dart';
import '../widgets/file_explorer.dart';
import '../widgets/find_replace_bar.dart';
import '../widgets/history_sheet.dart';
import '../widgets/outline_sheet.dart';
import '../widgets/plugin_commands_sheet.dart';
import '../widgets/quick_open_sheet.dart';
import '../widgets/remote_status_button.dart';
import '../widgets/shortcuts_dialog.dart';
import '../widgets/symbol_references_sheet.dart';
import 'http_client_screen.dart';
import 'local_terminal_screen.dart';
import 'preview_screen.dart';
import 'project_search_screen.dart';
import 'settings_screen.dart';
import 'workspaces_screen.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<_EditorBodyState> _editorBodyKey =
      GlobalKey<_EditorBodyState>();
  final GlobalKey<FindReplaceBarState> _findBarKey =
      GlobalKey<FindReplaceBarState>();
  bool _showFind = false;
  int _findFocusRequest = 0;
  bool _showSplitPreview = false;
  final FocusNode _editorFocusNode = FocusNode(debugLabel: 'editorCodeField');
  ModalRoute<dynamic>? _route;
  SafFolderService? _safFolders;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleScreenKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    final safFolders = context.read<SafFolderService>();
    if (!identical(safFolders, _safFolders)) {
      _safFolders?.removeListener(_onSafFolderError);
      _safFolders = safFolders;
      safFolders.addListener(_onSafFolderError);
    }
  }

  void _onSafFolderError() {
    final service = _safFolders;
    final error = service?.lastError;
    if (service == null || error == null || !mounted) {
      return;
    }
    service.clearError();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _notify(
        context.tr('Gagal menyimpan ke folder eksternal: {error}', {
          'error': error,
        }),
      );
    });
  }

  @override
  void dispose() {
    _safFolders?.removeListener(_onSafFolderError);
    HardwareKeyboard.instance.removeHandler(_handleScreenKey);
    _editorFocusNode.dispose();
    super.dispose();
  }

  /// CodeField punya pintasan Ctrl+F sendiri (search bawaan library) yang
  /// menang sebelum CallbackShortcuts. Saat fokus ada di CodeField, ambil
  /// alih Ctrl+F di level HardwareKeyboard supaya membuka panel cari & ganti
  /// Ncode yang sama dengan tombol toolbar.
  bool _handleScreenKey(KeyEvent event) {
    if (event is! KeyDownEvent) {
      return false;
    }
    if (!mounted || !(_route?.isCurrent ?? false)) {
      return false;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape && _showFind) {
      _closeFindShortcut();
      return true;
    }
    if (event.logicalKey != LogicalKeyboardKey.keyF) {
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    if (!keyboard.isControlPressed ||
        keyboard.isShiftPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return false;
    }
    if (!_editorFocusNode.hasFocus) {
      return false;
    }
    if (context.read<EditorSession>().active == null) {
      return false;
    }
    _openFindShortcut();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<EditorSession>();
    final doc = session.active;
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    final explorer = FileExplorer(
      compact: true,
      activePath: doc?.path,
      onOpenDocument: _openFromExplorer,
    );

    final canPreview = doc != null && !isBinaryFile(doc.path);
    final splitActive = _showSplitPreview && canPreview;

    final editorBody = doc == null
        ? const _EmptyEditor()
        : _EditorBody(
            key: _editorBodyKey,
            doc: doc,
            showFind: _showFind,
            findFocusRequest: _findFocusRequest,
            findBarKey: _findBarKey,
            onCloseFind: _closeFindShortcut,
            editorFocusNode: _editorFocusNode,
          );

    final editor = doc == null
        ? editorBody
        : Column(
            children: [
              _EditorToolbar(
                session: session,
                doc: doc,
                onPreview: () => _openPreview(context, doc),
                onFind: _toggleFind,
                onFormat: !doc.plainMode && supportsFormatting(doc.languageId)
                    ? () => _formatActive(doc)
                    : null,
                onOutline: doc.plainMode ? null : () => _openOutline(doc),
                onDefinition: doc.plainMode ? null : () => _goToDefinition(doc),
                onEmmet: doc.languageId == 'html' && !doc.plainMode
                    ? () => _expandEmmet(doc)
                    : null,
              ),
              _TabStrip(session: session),
              Expanded(
                child: splitActive
                    ? _SplitPreviewLayout(doc: doc, editor: editorBody)
                    : editorBody,
              ),
            ],
          );

    final panel = SafeArea(
      child: Column(
        children: [
          const _PanelHeader(),
          const Divider(height: 1),
          Expanded(child: explorer),
        ],
      ),
    );

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            session.saveActive(),
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            _undoActive,
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): _redoActive,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true):
            _redoActive,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _openFindShortcut,
        const SingleActivator(LogicalKeyboardKey.keyH, control: true):
            _openFindShortcut,
        const SingleActivator(LogicalKeyboardKey.f3): _nextMatchShortcut,
        const SingleActivator(LogicalKeyboardKey.f3, shift: true):
            _previousMatchShortcut,
        const SingleActivator(LogicalKeyboardKey.keyP, control: true):
            _openQuickOpen,
        const SingleActivator(
          LogicalKeyboardKey.keyF,
          control: true,
          shift: true,
        ): () {
          unawaited(_openProjectSearch());
        },
        const SingleActivator(LogicalKeyboardKey.keyG, control: true):
            _goToLineShortcut,
        const SingleActivator(LogicalKeyboardKey.f12): _goToDefinitionShortcut,
        const SingleActivator(
          LogicalKeyboardKey.f12,
          shift: true,
        ): _findReferencesShortcut,
        const SingleActivator(LogicalKeyboardKey.f2): _renameSymbolShortcut,
        const SingleActivator(LogicalKeyboardKey.keyD, control: true):
            _duplicateLineShortcut,
        const SingleActivator(
          LogicalKeyboardKey.keyK,
          control: true,
          shift: true,
        ): _deleteLineShortcut,
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
            _moveLineShortcut(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
            _moveLineShortcut(1),
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () =>
            _insertLineShortcut(above: false),
        const SingleActivator(
          LogicalKeyboardKey.enter,
          control: true,
          shift: true,
        ): () => _insertLineShortcut(above: true),
        const SingleActivator(LogicalKeyboardKey.slash, control: true):
            _toggleCommentShortcut,
        const SingleActivator(
          LogicalKeyboardKey.keyF,
          alt: true,
          shift: true,
        ): _formatShortcut,
        const SingleActivator(LogicalKeyboardKey.tab, control: true): () =>
            _switchTab(1),
        const SingleActivator(
          LogicalKeyboardKey.tab,
          control: true,
          shift: true,
        ): () => _switchTab(-1),
        const SingleActivator(LogicalKeyboardKey.keyW, control: true): () {
          unawaited(_closeActiveTabShortcut());
        },
        const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
            _changeFontSize(1),
        const SingleActivator(
          LogicalKeyboardKey.equal,
          control: true,
          shift: true,
        ): () => _changeFontSize(1),
        const SingleActivator(LogicalKeyboardKey.add, control: true): () =>
            _changeFontSize(1),
        const SingleActivator(LogicalKeyboardKey.numpadAdd, control: true):
            () => _changeFontSize(1),
        const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
            _changeFontSize(-1),
        const SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true):
            () => _changeFontSize(-1),
        const SingleActivator(LogicalKeyboardKey.digit0, control: true):
            _resetFontSize,
        const SingleActivator(LogicalKeyboardKey.keyZ, alt: true):
            _toggleWordWrapShortcut,
        if (_showFind)
          const SingleActivator(LogicalKeyboardKey.escape): _closeFindShortcut,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          key: _scaffoldKey,
          appBar: AppBar(
            leading: const BackButton(),
            title: _EditorTitle(doc: doc),
            actions: [
              if (doc != null && !isBinaryFile(doc.path))
                IconButton(
                  tooltip: splitActive
                      ? context.tr('Tutup pratinjau samping')
                      : context.tr('Pratinjau di samping'),
                  icon: Icon(
                    Icons.vertical_split,
                    color: splitActive
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  onPressed: () => _toggleSplitPreview(doc),
                ),
              IconButton(
                tooltip: context.tr('Cari file (quick open)'),
                icon: const Icon(Icons.manage_search),
                onPressed: _openQuickOpen,
              ),
              if (!isWide)
                IconButton(
                  tooltip: context.tr('Pohon proyek'),
                  icon: const Icon(Icons.account_tree_outlined),
                  onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                ),
              PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'settings') {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  } else if (value == 'workspaces') {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const WorkspacesScreen(),
                      ),
                    );
                    if (context.mounted &&
                        context.read<EditorSession>().isEmpty) {
                      Navigator.of(context).maybePop();
                    }
                  } else if (value == 'find_project') {
                    await _openProjectSearch();
                  } else if (value == 'terminal') {
                    final workspace = context.read<WorkspaceService>();
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => LocalTerminalScreen(
                          projectRoot: workspace.rootPath,
                          projectName: workspace.activeWorkspaceName,
                        ),
                      ),
                    );
                  } else if (value == 'plugin_commands') {
                    await _runPluginCommand();
                  } else if (value == 'go_to_line') {
                    final active = context.read<EditorSession>().active;
                    if (active != null) {
                      await _goToLine(active);
                    }
                  } else if (value == 'go_to_definition') {
                    final active = context.read<EditorSession>().active;
                    if (active != null) {
                      await _goToDefinition(active);
                    }
                  } else if (value == 'find_references') {
                    final active = context.read<EditorSession>().active;
                    if (active != null) {
                      await _findReferences(active);
                    }
                  } else if (value == 'rename_symbol') {
                    final active = context.read<EditorSession>().active;
                    if (active != null) {
                      await _renameSymbol(active);
                    }
                  } else if (value == 'history') {
                    final active = context.read<EditorSession>().active;
                    if (active != null) {
                      await showFileHistorySheet(
                        context,
                        path: active.path,
                        title: active.title,
                        controller: active.controller,
                      );
                    }
                  } else if (value == 'http_request') {
                    await _openHttpClient();
                  } else if (value == 'duplicate_line') {
                    final active = context.read<EditorSession>().active;
                    if (active != null) {
                      _duplicateLine(active);
                    }
                  } else if (value == 'toggle_comment') {
                    final active = context.read<EditorSession>().active;
                    if (active != null) {
                      _toggleComment(active);
                    }
                  } else if (value == 'shortcuts') {
                    _showShortcuts();
                  } else if (value == 'close_all') {
                    await session.closeAll();
                    if (context.mounted) {
                      Navigator.of(context).maybePop();
                    }
                  }
                },
                itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(
                    value: 'workspaces',
                    child: Text(menuContext.tr('Ganti proyek')),
                  ),
                  PopupMenuItem<String>(
                    value: 'find_project',
                    child: Text(menuContext.tr('Cari di proyek')),
                  ),
                  PopupMenuItem<String>(
                    value: 'terminal',
                    child: Text(menuContext.tr('Terminal lokal')),
                  ),
                  if (doc != null && doc.path.toLowerCase().endsWith('.http'))
                    PopupMenuItem<String>(
                      value: 'http_request',
                      child: Text(menuContext.tr('HTTP request')),
                    ),
                  if (menuContext.read<PluginService>().commands.isNotEmpty)
                    PopupMenuItem<String>(
                      value: 'plugin_commands',
                      child: Text(menuContext.tr('Perintah plugin')),
                    ),
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'history',
                    child: Text(menuContext.tr('Riwayat file')),
                  ),
                  PopupMenuItem<String>(
                    value: 'go_to_line',
                    child: Text(menuContext.tr('Lompat ke baris')),
                  ),
                  PopupMenuItem<String>(
                    value: 'go_to_definition',
                    child: Text(menuContext.tr('Ke definisi')),
                  ),
                  PopupMenuItem<String>(
                    value: 'find_references',
                    child: Text(menuContext.tr('Cari referensi')),
                  ),
                  PopupMenuItem<String>(
                    value: 'rename_symbol',
                    child: Text(menuContext.tr('Ganti nama simbol')),
                  ),
                  PopupMenuItem<String>(
                    value: 'duplicate_line',
                    child: Text(menuContext.tr('Duplikat baris')),
                  ),
                  PopupMenuItem<String>(
                    value: 'toggle_comment',
                    child:
                        Text(menuContext.tr('Komentari / buka komentar baris')),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'shortcuts',
                    child: Text(menuContext.tr('Pintasan keyboard')),
                  ),
                  PopupMenuItem<String>(
                    value: 'settings',
                    child: Text(menuContext.tr('Pengaturan')),
                  ),
                  PopupMenuItem<String>(
                    value: 'close_all',
                    child: Text(menuContext.tr('Tutup semua tab')),
                  ),
                ],
              ),
            ],
          ),
          drawer: isWide
              ? null
              : Drawer(
                  width: 300,
                  child: SafeArea(
                    child: Column(
                      children: [
                        const _PanelHeader(),
                        const Divider(height: 1),
                        Expanded(child: explorer),
                      ],
                    ),
                  ),
                ),
          body: isWide
              ? Row(
                  children: [
                    SizedBox(width: 290, child: panel),
                    const VerticalDivider(width: 1),
                    Expanded(child: editor),
                  ],
                )
              : editor,
        ),
      ),
    );
  }

  bool get _editorHasFocus => _editorFocusNode.hasFocus;

  void _withActiveEditor(void Function(EditorDocument doc) action) {
    if (!_editorHasFocus) {
      return;
    }
    final doc = context.read<EditorSession>().active;
    if (doc == null) {
      return;
    }
    action(doc);
  }

  void _undoActive() {
    if (!_editorHasFocus) {
      return;
    }
    final doc = context.read<EditorSession>().active;
    if (doc != null) {
      doc.controller.historyController.undo();
    }
  }

  void _redoActive() {
    if (!_editorHasFocus) {
      return;
    }
    final doc = context.read<EditorSession>().active;
    if (doc != null) {
      doc.controller.historyController.redo();
    }
  }

  void _openFindShortcut() {
    if (context.read<EditorSession>().active == null) {
      return;
    }
    setState(() {
      _showFind = true;
      _findFocusRequest++;
    });
  }

  void _toggleFind() {
    if (_showFind) {
      _closeFindShortcut();
    } else {
      _openFindShortcut();
    }
  }

  void _closeFindShortcut() {
    if (!_showFind) {
      return;
    }
    setState(() => _showFind = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _editorFocusNode.requestFocus();
      }
    });
  }

  void _nextMatchShortcut() {
    if (!_showFind) {
      return;
    }
    _findBarKey.currentState?.nextMatch();
  }

  void _previousMatchShortcut() {
    if (!_showFind) {
      return;
    }
    _findBarKey.currentState?.previousMatch();
  }

  void _goToLineShortcut() {
    _withActiveEditor((doc) {
      unawaited(_goToLine(doc));
    });
  }

  void _goToDefinitionShortcut() {
    _withActiveEditor((doc) {
      unawaited(_goToDefinition(doc));
    });
  }

  void _findReferencesShortcut() {
    _withActiveEditor((doc) {
      unawaited(_findReferences(doc));
    });
  }

  void _renameSymbolShortcut() {
    _withActiveEditor((doc) {
      unawaited(_renameSymbol(doc));
    });
  }

  void _duplicateLineShortcut() {
    _withActiveEditor(_duplicateLine);
  }

  void _deleteLineShortcut() {
    _withActiveEditor((doc) {
      final controller = doc.controller;
      final selection = controller.selection;
      final start = selection.isValid ? selection.start : 0;
      final end = selection.isValid ? selection.end : start;
      final edit = deleteLines(controller.fullText, start, end);
      if (edit.text == controller.fullText) {
        return;
      }
      controller.value = TextEditingValue(
        text: edit.text,
        selection: TextSelection.collapsed(offset: edit.selectionStart),
      );
    });
  }

  void _moveLineShortcut(int delta) {
    _withActiveEditor((doc) {
      final controller = doc.controller;
      final selection = controller.selection;
      final start = selection.isValid ? selection.start : 0;
      final end = selection.isValid ? selection.end : start;
      final edit = moveLines(controller.fullText, start, end, delta);
      if (edit.text == controller.fullText &&
          edit.selectionStart == start &&
          edit.selectionEnd == end) {
        return;
      }
      controller.value = TextEditingValue(
        text: edit.text,
        selection: TextSelection(
          baseOffset: edit.selectionStart,
          extentOffset: edit.selectionEnd,
        ),
      );
    });
  }

  void _insertLineShortcut({required bool above}) {
    _withActiveEditor((doc) {
      final controller = doc.controller;
      final selection = controller.selection;
      final offset = selection.isValid ? selection.extentOffset : 0;
      final edit = insertLineAt(controller.fullText, offset, above: above);
      controller.value = TextEditingValue(
        text: edit.text,
        selection: TextSelection.collapsed(offset: edit.selectionStart),
      );
    });
  }

  void _toggleCommentShortcut() {
    _withActiveEditor(_toggleComment);
  }

  void _formatShortcut() {
    _withActiveEditor((doc) {
      if (doc.plainMode || !supportsFormatting(doc.languageId)) {
        return;
      }
      _formatActive(doc);
    });
  }

  void _switchTab(int delta) {
    final session = context.read<EditorSession>();
    final total = session.documents.length;
    if (total < 2) {
      return;
    }
    final next = (session.activeIndex + delta) % total;
    session.setActive(next < 0 ? next + total : next);
  }

  Future<void> _closeActiveTabShortcut() async {
    final session = context.read<EditorSession>();
    final index = session.activeIndex;
    if (index < 0) {
      return;
    }
    await session.close(index);
    if (!mounted) {
      return;
    }
    if (session.isEmpty) {
      Navigator.of(context).maybePop();
    }
  }

  void _changeFontSize(double delta) {
    final settings = context.read<SettingsService>();
    unawaited(settings.setFontSize(settings.fontSize + delta));
  }

  void _resetFontSize() {
    unawaited(context.read<SettingsService>().setFontSize(14));
  }

  void _toggleWordWrapShortcut() {
    final settings = context.read<SettingsService>();
    unawaited(settings.setWordWrap(!settings.wordWrap));
  }

  void _showShortcuts() {
    showShortcutsDialog(
      context,
      items: <ShortcutHelpItem>[
        ShortcutHelpItem('Ctrl+S', context.tr('Simpan')),
        ShortcutHelpItem(
          'Ctrl+Z / Ctrl+Shift+Z',
          context.tr('Urungkan / ulangi'),
        ),
        ShortcutHelpItem(
          'Ctrl+F / Ctrl+H',
          context.tr('Cari / cari & ganti dalam file'),
        ),
        ShortcutHelpItem(
          'F3 / Shift+F3',
          context.tr('Hasil berikutnya / sebelumnya'),
        ),
        ShortcutHelpItem(
          'Esc',
          context.tr('Tutup pencarian'),
        ),
        ShortcutHelpItem(
          'Ctrl+P',
          context.tr('Cari file (quick open)'),
        ),
        ShortcutHelpItem('Ctrl+Shift+F', context.tr('Cari di proyek')),
        ShortcutHelpItem('Ctrl+G', context.tr('Lompat ke baris')),
        ShortcutHelpItem('F12', context.tr('Ke definisi')),
        ShortcutHelpItem('Shift+F12', context.tr('Cari referensi')),
        ShortcutHelpItem('F2', context.tr('Ganti nama simbol')),
        ShortcutHelpItem('Ctrl+D', context.tr('Duplikat baris')),
        ShortcutHelpItem('Ctrl+Shift+K', context.tr('Hapus baris')),
        ShortcutHelpItem(
          'Alt+↑ / Alt+↓',
          context.tr('Pindah baris ke atas / ke bawah'),
        ),
        ShortcutHelpItem(
          'Ctrl+Enter / Ctrl+Shift+Enter',
          context.tr('Sisipkan baris di bawah / di atas'),
        ),
        ShortcutHelpItem('Ctrl+/', context.tr('Tandai/hapus komentar')),
        ShortcutHelpItem(
          'Alt+Shift+F',
          context.tr('Rapikan dokumen'),
        ),
        ShortcutHelpItem(
          'Ctrl+Tab / Ctrl+Shift+Tab',
          context.tr('Tab berikutnya / sebelumnya'),
        ),
        ShortcutHelpItem('Ctrl+W', context.tr('Tutup tab')),
        ShortcutHelpItem(
          'Ctrl+= / Ctrl+-',
          context.tr('Perbesar / perkecil ukuran font editor'),
        ),
        ShortcutHelpItem(
          'Ctrl+0',
          context.tr('Kembalikan ukuran font editor'),
        ),
        ShortcutHelpItem('Alt+Z', context.tr('Alihkan word wrap')),
      ],
    );
  }

  Future<void> _openFromExplorer(String path) async {
    final scaffold = _scaffoldKey.currentState;
    if (scaffold != null && scaffold.isDrawerOpen) {
      scaffold.closeDrawer();
    }
    await FileOpenService.openEditor(context, path);
  }

  Future<void> _openQuickOpen() async {
    final workspace = context.read<WorkspaceService>();
    if (workspace.allFiles.isEmpty) {
      await workspace.refresh();
      if (!mounted) {
        return;
      }
    }

    await showQuickOpenSheet(
      context: context,
      files: workspace.allFiles,
      onSelected: (entry) async {
        if (!mounted) {
          return;
        }
        await _openFromExplorer(entry.path);
      },
    );
  }

  Future<void> _openProjectSearch() async {
    await openProjectSearch(
      context,
      onOpen: (match) async {
        if (!mounted) {
          return;
        }
        await FileOpenService.openEditor(
          context,
          match.path,
          selectionOffset: match.offset,
        );
      },
    );
  }

  Future<void> _openHttpClient() async {
    final session = context.read<EditorSession>();
    final doc = session.active;
    if (doc == null) {
      return;
    }
    // Simpan dulu supaya file di disk sama dengan isi editor sebelum composer
    // HTTP membaca dan menulis ulang file yang sama.
    await session.save(doc);
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HttpClientScreen(
          title: doc.title,
          content: doc.controller.fullText,
          path: doc.path,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    // Muat ulang kalau composer menyimpan perubahan request ke file .http.
    await session.reloadFromDisk(doc.path);
  }

  void _expandEmmet(EditorDocument doc) {
    final controller = doc.controller;
    final selection = controller.selection;
    if (!selection.isValid) {
      return;
    }

    final text = controller.text;
    final cursor = selection.baseOffset;
    const engine = AutocompleteEngine();
    final abbreviation = engine.abbreviationAt(text, cursor);
    final expanded = EmmetExpander.expand(abbreviation);

    if (abbreviation.isEmpty || expanded == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Letakkan kursor setelah singkatan Emmet, misalnya ! atau div.container',
            ),
          ),
        ),
      );
      return;
    }

    final start = cursor - abbreviation.length;
    final before = text.substring(0, start);
    final lineStart = before.lastIndexOf('\n') + 1;
    final indent = leadingWhitespace(before.substring(lineStart));

    var insert = expanded;
    if (indent.isNotEmpty) {
      insert = insert.replaceAll('\n', '\n$indent');
    }

    var caret = start + insert.length;
    final marker = insert.indexOf(kCursorMarker);
    if (marker >= 0) {
      insert = insert.replaceFirst(kCursorMarker, '');
      caret = start + marker;
    }

    controller.selection = TextSelection(
      baseOffset: start,
      extentOffset: cursor,
    );
    controller.insertStr(insert);
    controller.setCursor(caret.clamp(0, controller.text.length).toInt());
  }

  Future<void> _openPreview(BuildContext context, EditorDocument doc) async {
    if (isBinaryFile(doc.path)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('File biner tidak bisa di-preview')),
        ),
      );
      return;
    }

    final session = context.read<EditorSession>();
    await session.save(doc);
    if (!context.mounted) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PreviewScreen(filePath: doc.path),
      ),
    );
  }

  Future<void> _toggleSplitPreview(EditorDocument doc) async {
    if (_showSplitPreview) {
      setState(() => _showSplitPreview = false);
      return;
    }

    await context.read<EditorSession>().save(doc);
    if (!mounted) {
      return;
    }
    setState(() => _showSplitPreview = true);
  }

  void _formatActive(EditorDocument doc) {
    final text = doc.controller.fullText;
    final result = formatDocument(languageId: doc.languageId, text: text);

    if (!result.ok) {
      _notify(result.error ?? context.tr('Dokumen gagal dirapikan.'));
      return;
    }

    final formatted = result.text!;
    if (formatted == text) {
      _notify(context.tr('Dokumen sudah rapi.'));
      return;
    }

    final selection = doc.controller.selection;
    final offset = selection.start;

    // Guard against CodeController's "auto close bracket" heuristic, which
    // can trigger when the replacement happens to be exactly one character
    // longer. Selecting everything makes the heuristic skip (selection is
    // not collapsed).
    if (formatted.length == text.length + 1 &&
        selection.isValid &&
        selection.isCollapsed &&
        formatted.isNotEmpty) {
      final riskyOffset = offset.clamp(0, formatted.length - 1).toInt();
      final riskyChar = formatted[riskyOffset];
      if (const <String>{'{', '[', '(', '`', '"', "'"}.contains(riskyChar)) {
        doc.controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: text.length,
        );
      }
    }

    doc.controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: offset.clamp(0, formatted.length).toInt(),
      ),
    );
    _notify(context.tr('Dokumen dirapikan.'));
  }

  /// Menduplikasi baris tempat kursor berada.
  void _duplicateLine(EditorDocument doc) {
    final controller = doc.controller;
    final edit = duplicateLine(controller.fullText, controller.selection.start);
    controller.value = TextEditingValue(
      text: edit.text,
      selection: TextSelection.collapsed(offset: edit.selectionStart),
    );
  }

  /// Menambahkan atau menghapus komentar pada baris yang dipilih.
  void _toggleComment(EditorDocument doc) {
    final syntax = commentSyntaxFor(doc.languageId);
    if (syntax == null) {
      _notify(context.tr('Bahasa ini belum mendukung komentar baris.'));
      return;
    }
    final controller = doc.controller;
    final selection = controller.selection;
    final start = selection.isValid ? selection.start : 0;
    final end = selection.isValid ? selection.end : start;
    final edit = toggleLineComment(controller.fullText, start, end, syntax);
    if (edit.text == controller.fullText) {
      return;
    }
    controller.value = TextEditingValue(
      text: edit.text,
      selection: TextSelection(
        baseOffset: edit.selectionStart,
        extentOffset: edit.selectionEnd,
      ),
    );
  }

  /// Dialog "Lompat ke baris": memindahkan kursor ke baris yang diminta.
  Future<void> _goToLine(EditorDocument doc) async {
    final text = doc.controller.fullText;
    final total = lineCount(text);
    final current = lineOfOffset(text, doc.controller.selection.start);
    final input = TextEditingController(text: '$current');
    final formKey = GlobalKey<FormState>();

    final target = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Lompat ke baris')),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: input,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: dialogContext.tr('Nomor baris'),
              helperText: '1 – $total',
            ),
            validator: (value) {
              final parsed = int.tryParse((value ?? '').trim());
              if (parsed == null) {
                return dialogContext.tr('Masukkan angka');
              }
              if (parsed < 1 || parsed > total) {
                return dialogContext.tr('Baris harus antara 1 dan {max}', {
                  'max': total,
                });
              }
              return null;
            },
            onFieldSubmitted: (_) {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(
                  int.tryParse(input.text.trim()),
                );
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(
                  int.tryParse(input.text.trim()),
                );
              }
            },
            child: Text(dialogContext.tr('Lompat')),
          ),
        ],
      ),
    );
    input.dispose();

    if (target == null || !mounted) {
      return;
    }
    if (doc.isDisposed) {
      return;
    }
    final offset = offsetForLine(text, target);
    if (offset < 0) {
      _notify(context.tr('Baris {line} tidak ditemukan', {'line': target}));
      return;
    }
    doc.controller.setCursor(offset);
  }

  /// Melompat ke definisi simbol di posisi kursor (offline, berbasis indeks).
  Future<void> _goToDefinition(EditorDocument doc) async {
    if (doc.plainMode) {
      _notify(
          context.tr('Mode ringan: definisi tidak tersedia untuk file ini'));
      return;
    }
    final projectIndex = context.read<ProjectIndexService>();
    final text = doc.controller.fullText;
    final selection = doc.controller.selection;
    final cursor = selection.isValid ? selection.baseOffset : 0;
    final target = resolveDefinition(
      index: projectIndex.index,
      languageId: doc.languageId,
      text: text,
      cursor: cursor,
      currentPath: projectIndex.relativePathFor(doc.path),
    );
    if (target == null) {
      _notify(context.tr('Definisi tidak ditemukan untuk simbol ini'));
      return;
    }
    if (target.isCurrentFile || target.path.isEmpty) {
      if (doc.isDisposed) {
        return;
      }
      doc.controller.setCursor(
        target.offset.clamp(0, doc.controller.text.length).toInt(),
      );
      return;
    }
    final root = projectIndex.rootPath;
    if (root.isEmpty) {
      _notify(context.tr('Definisi berada di luar proyek'));
      return;
    }
    if (!mounted) {
      return;
    }
    await FileOpenService.openEditor(
      context,
      '$root/${target.path}',
      selectionOffset: target.offset,
    );
  }

  Map<String, String> _openDocOverrides(ProjectIndexService projectIndex) {
    final session = context.read<EditorSession>();
    final overrides = <String, String>{};
    for (final open in session.documents) {
      if (open.isDisposed) {
        continue;
      }
      final relative = projectIndex.relativePathFor(open.path);
      if (relative != null) {
        overrides[relative] = open.controller.fullText;
      }
    }
    return overrides;
  }

  /// Mencari semua referensi simbol di posisi kursor lintas file proyek.
  Future<void> _findReferences(EditorDocument doc) async {
    if (doc.plainMode) {
      _notify(
        context.tr('Mode ringan: referensi tidak tersedia untuk file ini'),
      );
      return;
    }
    final projectIndex = context.read<ProjectIndexService>();
    if (!projectIndex.isReady) {
      await projectIndex.refresh();
      if (!mounted || doc.isDisposed) {
        return;
      }
    }
    final text = doc.controller.fullText;
    final selection = doc.controller.selection;
    final cursor = selection.isValid ? selection.baseOffset : 0;
    final result = findSymbolReferences(
      index: projectIndex.index,
      languageId: doc.languageId,
      text: text,
      cursor: cursor,
      currentPath: projectIndex.relativePathFor(doc.path),
      overrides: _openDocOverrides(projectIndex),
    );
    if (result == null) {
      _notify(context.tr('Tidak ada simbol di posisi kursor.'));
      return;
    }
    if (result.references.isEmpty) {
      _notify(
        context.tr('Referensi tidak ditemukan untuk "{name}".', {
          'name': result.target.name,
        }),
      );
      return;
    }
    if (!mounted) {
      return;
    }
    final selected = await showSymbolReferencesSheet(
      context,
      result: result,
      currentLabel: doc.title,
    );
    if (selected == null || !mounted) {
      return;
    }
    final currentRelative = projectIndex.relativePathFor(doc.path);
    final isCurrentFile = selected.path == kCurrentFileReferencePath ||
        (currentRelative != null && selected.path == currentRelative);
    if (isCurrentFile) {
      if (doc.isDisposed) {
        return;
      }
      doc.controller.setCursor(
        selected.offset.clamp(0, doc.controller.text.length).toInt(),
      );
      return;
    }
    final root = projectIndex.rootPath;
    if (root.isEmpty) {
      _notify(context.tr('Referensi berada di luar proyek'));
      return;
    }
    await FileOpenService.openEditor(
      context,
      '$root/${selected.path}',
      selectionOffset: selected.offset,
    );
  }

  /// Mengganti nama simbol di posisi kursor di seluruh file proyek.
  Future<void> _renameSymbol(EditorDocument doc) async {
    if (doc.plainMode) {
      _notify(context.tr('Mode ringan: rename tidak tersedia untuk file ini'));
      return;
    }
    final projectIndex = context.read<ProjectIndexService>();
    final initialText = doc.controller.fullText;
    final selection = doc.controller.selection;
    final cursor = selection.isValid ? selection.baseOffset : 0;
    final target = referenceTargetAt(
      languageId: doc.languageId,
      text: initialText,
      cursor: cursor,
    );
    if (target == null) {
      _notify(context.tr('Tidak ada simbol di posisi kursor.'));
      return;
    }

    final input = TextEditingController(text: target.name)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: target.name.length,
      );
    final formKey = GlobalKey<FormState>();
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        void submit() {
          if (formKey.currentState?.validate() ?? false) {
            Navigator.of(dialogContext).pop(input.text.trim());
          }
        }

        return AlertDialog(
          title: Text(dialogContext.tr('Ganti nama simbol')),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: input,
              autofocus: true,
              decoration: InputDecoration(
                labelText: dialogContext.tr('Nama baru'),
              ),
              validator: (value) {
                final trimmed = (value ?? '').trim();
                if (trimmed.isEmpty) {
                  return dialogContext.tr('Nama tidak boleh kosong');
                }
                if (trimmed == target.name) {
                  return dialogContext.tr('Nama baru sama dengan nama lama.');
                }
                if (!isValidRenameName(target.kind, trimmed)) {
                  return dialogContext.tr('Nama baru tidak valid.');
                }
                return null;
              },
              onFieldSubmitted: (_) => submit(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.tr('Batal')),
            ),
            FilledButton(
              onPressed: submit,
              child: Text(dialogContext.tr('Ganti nama')),
            ),
          ],
        );
      },
    );
    input.dispose();
    if (newName == null || !mounted || doc.isDisposed) {
      return;
    }

    if (!projectIndex.isReady) {
      await projectIndex.refresh();
      if (!mounted || doc.isDisposed) {
        return;
      }
    }
    final overrides = _openDocOverrides(projectIndex);
    RenamePlan plan;
    try {
      plan = buildRenamePlan(
        index: projectIndex.index,
        languageId: doc.languageId,
        text: doc.controller.fullText,
        cursor: cursor,
        currentPath: projectIndex.relativePathFor(doc.path),
        newName: newName,
        overrides: overrides,
      );
    } on SymbolRenameException catch (error) {
      _notify(context.tr(error.message));
      return;
    }
    if (plan.updatedTexts.isEmpty) {
      _notify(context.tr('Tidak ada perubahan dari rename simbol.'));
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Ganti nama simbol')),
        content: Text(
          dialogContext.tr(
            'Ganti nama "{old}" menjadi "{new}" di {files} file '
            '({count} kemunculan)?',
            {
              'old': plan.target.name,
              'new': plan.newName,
              'files': plan.fileCount,
              'count': plan.occurrenceCount,
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Ganti nama')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || doc.isDisposed) {
      return;
    }
    await _applyRenamePlan(doc, plan, overrides);
  }

  Future<void> _applyRenamePlan(
    EditorDocument activeDoc,
    RenamePlan plan,
    Map<String, String> overrides,
  ) async {
    final projectIndex = context.read<ProjectIndexService>();
    final session = context.read<EditorSession>();
    final workspace = context.read<WorkspaceService>();
    final history = context.read<LocalHistoryService>();
    final rootPath = projectIndex.rootPath;

    final operations = <({
      String path,
      String? absolutePath,
      String oldText,
      String newText,
      EditorDocument? doc,
    })>[];
    try {
      for (final entry in plan.updatedTexts.entries) {
        final path = entry.key;
        final newText = entry.value;
        if (path == kCurrentFileReferencePath) {
          operations.add((
            path: kCurrentFileReferencePath,
            absolutePath: null,
            oldText: activeDoc.controller.fullText,
            newText: newText,
            doc: activeDoc,
          ));
          continue;
        }
        final relative = normalizeIndexPath(path);
        if (relative.isEmpty || relative.split('/').contains('..')) {
          throw const SymbolRenameException('Path file tidak valid.');
        }
        EditorDocument? openDoc;
        for (final candidate in session.documents) {
          if (candidate.isDisposed) {
            continue;
          }
          if (projectIndex.relativePathFor(candidate.path) == relative) {
            openDoc = candidate;
            break;
          }
        }
        var oldText = openDoc?.controller.fullText ??
            overrides[relative] ??
            projectIndex.index.file(relative)?.text;
        String? absolutePath;
        if (rootPath.isNotEmpty) {
          absolutePath = '$rootPath/$relative';
          final file = File(absolutePath);
          if (FileSystemEntity.isLinkSync(absolutePath)) {
            throw const SymbolRenameException(
              'File berupa tautan simbolik; rename dilewati.',
            );
          }
          if (oldText == null && await file.exists()) {
            oldText = utf8.decode(
              await file.readAsBytes(),
              allowMalformed: true,
            );
          }
        }
        operations.add((
          path: relative,
          absolutePath: absolutePath,
          oldText: oldText ?? '',
          newText: newText,
          doc: openDoc,
        ));
      }
    } on SymbolRenameException catch (error) {
      _notify(context.tr(error.message));
      return;
    } catch (error) {
      _notify(
        context.tr('Gagal mengganti nama simbol: {error}', {
          'error': error,
        }),
      );
      return;
    }

    final written = <String, String>{};
    try {
      for (final operation in operations) {
        final absolutePath = operation.absolutePath;
        if (absolutePath == null) {
          continue;
        }
        await history.record(
          absolutePath,
          operation.oldText,
          force: true,
        );
        await workspace.writeText(absolutePath, operation.newText);
        written[absolutePath] = operation.oldText;
      }
    } catch (error) {
      for (final entry in written.entries) {
        try {
          await workspace.writeText(entry.key, entry.value);
        } catch (_) {
          // Abaikan kegagalan rollback; error asli tetap dilaporkan.
        }
      }
      if (!mounted) {
        return;
      }
      _notify(
        context.tr('Gagal mengganti nama simbol: {error}', {
          'error': error,
        }),
      );
      return;
    }

    for (final operation in operations) {
      final absolutePath = operation.absolutePath;
      if (absolutePath != null) {
        projectIndex.updateFromText(absolutePath, operation.newText);
      }
      final openDoc = operation.doc;
      if (openDoc == null || openDoc.isDisposed) {
        continue;
      }
      _replaceDocumentText(openDoc, operation.newText, plan, operation.path);
    }
    if (!mounted) {
      return;
    }
    _notify(
      context.tr(
        'Simbol "{old}" diganti menjadi "{new}" di {files} file '
        '({count} kemunculan).',
        {
          'old': plan.target.name,
          'new': plan.newName,
          'files': plan.fileCount,
          'count': plan.occurrenceCount,
        },
      ),
    );
  }

  void _replaceDocumentText(
    EditorDocument doc,
    String newText,
    RenamePlan plan,
    String referencePath,
  ) {
    final controller = doc.controller;
    final oldText = controller.fullText;
    final oldSelection = controller.selection;
    final references = plan.references
        .where((reference) => reference.path == referencePath)
        .toList();

    int mapOffset(int offset) {
      var delta = 0;
      for (final reference in references) {
        if (offset < reference.offset) {
          break;
        }
        if (offset <= reference.offset + reference.length) {
          final inside =
              (offset - reference.offset).clamp(0, plan.newName.length).toInt();
          return (reference.offset + inside + delta)
              .clamp(0, newText.length)
              .toInt();
        }
        delta += plan.newName.length - reference.length;
      }
      return (offset + delta).clamp(0, newText.length).toInt();
    }

    var base = oldSelection.isValid
        ? mapOffset(oldSelection.baseOffset)
        : newText.length;
    var extent =
        oldSelection.isValid ? mapOffset(oldSelection.extentOffset) : base;

    // Guard heuristik auto-close bracket CodeController.
    if (newText.length == oldText.length + 1 &&
        oldSelection.isValid &&
        oldSelection.isCollapsed &&
        newText.isNotEmpty) {
      final riskyOffset = base.clamp(0, newText.length - 1).toInt();
      final riskyChar = newText[riskyOffset];
      if (const <String>{'{', '[', '(', '`', '"', "'"}.contains(riskyChar)) {
        controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: oldText.length,
        );
      }
    }
    controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection(baseOffset: base, extentOffset: extent),
    );
  }

  Future<void> _openOutline(EditorDocument doc) async {
    final symbols = extractOutline(
      languageId: doc.languageId,
      text: doc.controller.fullText,
    );

    await showOutlineSheet(
      context,
      fileName: doc.title,
      symbols: symbols,
      onSelected: (symbol) {
        if (doc.isDisposed) {
          return;
        }
        doc.controller.setCursor(
          symbol.offset.clamp(0, doc.controller.text.length).toInt(),
        );
      },
    );
  }

  Future<void> _runPluginCommand() async {
    final active = context.read<EditorSession>().active;
    if (active == null) {
      return;
    }
    final entries = context.read<PluginService>().commands;
    if (entries.isEmpty) {
      _notify(context.tr('Tidak ada perintah plugin aktif.'));
      return;
    }
    final entry = await showPluginCommandsSheet(context, entries);
    if (entry == null || !mounted) {
      return;
    }
    final pluginService = context.read<PluginService>();
    if (!pluginService.hasApprovedPermissions(
      entry.pluginId,
      entry.permissions,
    )) {
      final approved = await _confirmPluginPermissions(entry);
      if (!mounted) {
        return;
      }
      if (!approved) {
        _notify(context.tr('Perintah plugin dibatalkan.'));
        return;
      }
      await pluginService.approvePermissions(
        entry.pluginId,
        entry.permissions,
      );
      if (!mounted) {
        return;
      }
    }
    final controller = active.controller;
    final text = controller.fullText;
    final selection = controller.selection;
    final length = text.length;
    final start =
        selection.isValid ? selection.start.clamp(0, length).toInt() : 0;
    final end =
        selection.isValid ? selection.end.clamp(0, length).toInt() : start;

    final access = PluginWorkspaceAccess(
      context.read<WorkspaceService>(),
    );

    PluginScriptEnvironment buildEnvironment({required bool confirmed}) {
      return PluginScriptEnvironment(
        text: text,
        selectionStart: start,
        selectionEnd: end,
        languageId: active.languageId,
        fileName: active.title,
        permissions: entry.permissions.toSet(),
        workspaceFiles: access.listFiles,
        readWorkspaceText: access.readText,
        confirmAll: confirmed,
      );
    }

    PluginScriptOutcome outcome;
    try {
      outcome = runPluginScript(
        entry.command.source,
        environment: buildEnvironment(confirmed: false),
      );
    } on PluginScriptConfirmationRequired catch (request) {
      final approved = await _confirmPluginAction(request.message);
      if (!mounted) {
        return;
      }
      if (!approved) {
        _notify(context.tr('Perintah plugin dibatalkan.'));
        return;
      }
      try {
        outcome = runPluginScript(
          entry.command.source,
          environment: buildEnvironment(confirmed: true),
        );
      } on PluginScriptConfirmationRequired {
        _notify(context.tr('Perintah plugin dibatalkan.'));
        return;
      } on PluginScriptException catch (error) {
        _showPluginScriptError(error);
        return;
      }
    } on PluginScriptException catch (error) {
      _showPluginScriptError(error);
      return;
    } catch (error) {
      _notify(
        context.tr('Gagal menjalankan perintah plugin: {error}', {
          'error': error,
        }),
      );
      return;
    }

    final clipboardText = outcome.clipboardText;
    if (clipboardText != null) {
      await Clipboard.setData(ClipboardData(text: clipboardText));
    }
    if (!mounted) {
      return;
    }

    final notices = <String>[
      if (outcome.message != null && outcome.message!.trim().isNotEmpty)
        context.tr(outcome.message!.trim()),
      ...outcome.messages.map(context.tr),
    ];
    final resultText = outcome.text;
    if (resultText == null || resultText == text) {
      _notify(
        notices.isEmpty
            ? context.tr('Tidak ada perubahan dari perintah plugin.')
            : notices.join(' · '),
      );
      return;
    }

    // Guard terhadap heuristik "auto close bracket" CodeController.
    if (resultText.length == text.length + 1 &&
        selection.isValid &&
        selection.isCollapsed &&
        resultText.isNotEmpty) {
      final riskyOffset = start.clamp(0, resultText.length - 1).toInt();
      final riskyChar = resultText[riskyOffset];
      if (const <String>{'{', '[', '(', '`', '"', "'"}.contains(riskyChar)) {
        controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: text.length,
        );
      }
    }
    final resultLength = resultText.length;
    final apiStart = outcome.selectionStart;
    final apiEnd = outcome.selectionEnd;
    final int newBase;
    final int newExtent;
    if (apiStart != null && apiEnd != null) {
      newBase = apiStart.clamp(0, resultLength).toInt();
      newExtent = apiEnd.clamp(0, resultLength).toInt();
    } else {
      newBase = selection.isValid
          ? selection.baseOffset.clamp(0, resultLength).toInt()
          : resultLength;
      newExtent = selection.isValid
          ? selection.extentOffset.clamp(0, resultLength).toInt()
          : resultLength;
    }
    controller.value = TextEditingValue(
      text: resultText,
      selection: TextSelection(baseOffset: newBase, extentOffset: newExtent),
    );
    _notify(
      notices.isEmpty
          ? context.tr('Perintah plugin dijalankan.')
          : notices.join(' · '),
    );
  }

  Future<bool> _confirmPluginPermissions(PluginCommandEntry entry) async {
    final permissionLines = entry.permissions
        .map(
          (permission) => '• ${context.tr(pluginPermissionLabel(permission))}',
        )
        .join('\n');
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          dialogContext.tr('Izinkan plugin "{name}"?', {
            'name': dialogContext.tr(entry.pluginName),
          }),
        ),
        content: Text(
          dialogContext.tr(
            'Perintah "{command}" meminta izin:\n\n{permissions}\n\nIzin tetap '
            'tanpa akses jaringan atau proses, dan diminta ulang bila plugin '
            'diperbarui atau dihapus.',
            {
              'command': dialogContext.tr(entry.command.name),
              'permissions': permissionLines,
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Izinkan')),
          ),
        ],
      ),
    );
    return approved ?? false;
  }

  Future<bool> _confirmPluginAction(String message) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Konfirmasi perintah plugin')),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Lanjutkan')),
          ),
        ],
      ),
    );
    return approved ?? false;
  }

  void _showPluginScriptError(PluginScriptException error) {
    final detail = error.detail;
    final message = detail == null || detail.isEmpty
        ? context.tr(error.message)
        : '${context.tr(error.message)} ($detail)';
    _notify(
      context.tr('Gagal menjalankan perintah plugin: {error}', {
        'error': message,
      }),
    );
  }

  void _notify(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _EditorTitle extends StatelessWidget {
  const _EditorTitle({required this.doc});

  final EditorDocument? doc;

  @override
  Widget build(BuildContext context) {
    final active = doc;
    if (active == null) {
      return Text(
        context.tr('Editor'),
        overflow: TextOverflow.ellipsis,
      );
    }

    final icon = fileTypeIconForPath(
      active.path,
      fallbackColor: Theme.of(context).colorScheme.primary,
    );

    return Row(
      children: [
        Icon(icon.icon, size: 17, color: icon.color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(active.title, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        children: [
          Icon(Icons.account_tree_outlined, size: 18, color: scheme.primary),
          const SizedBox(width: 8),
          Text(
            context.tr('Pohon proyek'),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _EditorToolbar extends StatelessWidget {
  const _EditorToolbar({
    required this.session,
    required this.doc,
    required this.onPreview,
    required this.onFind,
    required this.onOutline,
    this.onDefinition,
    this.onEmmet,
    this.onFormat,
  });

  final EditorSession session;
  final EditorDocument doc;
  final VoidCallback onPreview;
  final VoidCallback onFind;
  final VoidCallback? onOutline;
  final VoidCallback? onDefinition;
  final VoidCallback? onEmmet;
  final VoidCallback? onFormat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: context.tr('Urungkan'),
            visualDensity: VisualDensity.compact,
            iconSize: 20,
            icon: const Icon(Icons.undo),
            onPressed: () => doc.controller.historyController.undo(),
          ),
          IconButton(
            tooltip: context.tr('Ulangi'),
            visualDensity: VisualDensity.compact,
            iconSize: 20,
            icon: const Icon(Icons.redo),
            onPressed: () => doc.controller.historyController.redo(),
          ),
          IconButton(
            tooltip: context.tr('Cari & ganti (dalam file)'),
            visualDensity: VisualDensity.compact,
            iconSize: 20,
            icon: const Icon(Icons.search),
            onPressed: onFind,
          ),
          if (onFormat != null)
            IconButton(
              tooltip: context.tr('Rapikan dokumen'),
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              icon: const Icon(Icons.format_align_left),
              onPressed: onFormat,
            ),
          if (onOutline != null)
            IconButton(
              tooltip: context.tr('Outline dokumen'),
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              icon: const Icon(Icons.list_alt),
              onPressed: onOutline,
            ),
          if (onDefinition != null)
            IconButton(
              tooltip: context.tr('Ke definisi'),
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              icon: const Icon(Icons.arrow_outward),
              onPressed: onDefinition,
            ),
          if (onEmmet != null)
            IconButton(
              tooltip: context.tr(
                'Perluas Emmet (mis. ! atau div.container)',
              ),
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              icon: const Icon(Icons.auto_fix_high),
              onPressed: onEmmet,
            ),
          const Spacer(),
          if (doc.remote != null) RemoteStatusButton(doc: doc),
          IconButton(
            tooltip: context.tr('Simpan'),
            visualDensity: VisualDensity.compact,
            iconSize: 20,
            icon: const Icon(Icons.save_outlined),
            onPressed: () => session.saveActive(),
          ),
          IconButton(
            tooltip: context.tr('Live preview'),
            visualDensity: VisualDensity.compact,
            iconSize: 20,
            icon: const Icon(Icons.play_arrow_rounded),
            onPressed: onPreview,
          ),
          const SizedBox(width: 2),
        ],
      ),
    );
  }
}

class _SplitPreviewLayout extends StatefulWidget {
  const _SplitPreviewLayout({required this.doc, required this.editor});

  final EditorDocument doc;
  final Widget editor;

  @override
  State<_SplitPreviewLayout> createState() => _SplitPreviewLayoutState();
}

class _SplitPreviewLayoutState extends State<_SplitPreviewLayout> {
  bool _showTerminal = false;
  bool _terminalBuilt = false;

  void _openTerminal() {
    setState(() {
      _terminalBuilt = true;
      _showTerminal = true;
    });
  }

  void _closeTerminal() {
    setState(() => _showTerminal = false);
  }

  @override
  Widget build(BuildContext context) {
    final workspace = context.read<WorkspaceService>();
    return LayoutBuilder(
      builder: (context, constraints) {
        // IndexedStack menjaga WebView preview dan sesi terminal tetap hidup
        // saat pengguna berpindah antara pratinjau dan terminal.
        final pane = IndexedStack(
          index: _showTerminal ? 1 : 0,
          sizing: StackFit.expand,
          children: [
            PreviewPane(
              filePath: widget.doc.path,
              showToolbar: true,
              onOpenTerminal: _openTerminal,
            ),
            if (_terminalBuilt)
              LocalTerminalScreen(
                projectRoot: workspace.rootPath,
                projectName: workspace.activeWorkspaceName,
                embedded: true,
                onClose: _closeTerminal,
              )
            else
              const SizedBox.shrink(),
          ],
        );

        if (constraints.maxWidth >= 700) {
          final width =
              (constraints.maxWidth * 0.42).clamp(260.0, 460.0).toDouble();
          return Row(
            children: [
              Expanded(child: widget.editor),
              const VerticalDivider(width: 1),
              SizedBox(width: width, child: pane),
            ],
          );
        }

        return Column(
          children: [
            Expanded(flex: 3, child: widget.editor),
            const Divider(height: 1),
            Expanded(flex: 2, child: pane),
          ],
        );
      },
    );
  }
}

class _EmptyEditor extends StatelessWidget {
  const _EmptyEditor();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.code_off_rounded, size: 48, color: scheme.outline),
          const SizedBox(height: 12),
          Text(
            context.tr('Belum ada file yang dibuka'),
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _TabStrip extends StatelessWidget {
  const _TabStrip({required this.session});

  final EditorSession session;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      height: 44,
      color: scheme.surfaceContainerHighest,
      child: ReorderableListView.builder(
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        onReorder: session.reorderTabs,
        itemCount: session.documents.length,
        itemBuilder: (context, index) {
          final doc = session.documents[index];
          final selected = index == session.activeIndex;
          final icon = fileTypeIconForPath(
            doc.path,
            fallbackColor: scheme.primary,
          );

          return ReorderableDelayedDragStartListener(
            key: ValueKey<String>('tab-${doc.path}'),
            index: index,
            child: InkWell(
              onTap: () => session.setActive(index),
              child: Container(
                padding: const EdgeInsets.only(left: 12, right: 2),
                decoration: BoxDecoration(
                  color: selected ? scheme.surface : Colors.transparent,
                  border: Border(
                    right: BorderSide(color: scheme.outlineVariant),
                    bottom: BorderSide(
                      color: selected ? scheme.primary : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon.icon, size: 14, color: icon.color),
                    const SizedBox(width: 6),
                    if (doc.isDirty)
                      Tooltip(
                        message: context.tr('Belum disimpan'),
                        child: Semantics(
                          label: context.tr('Belum disimpan'),
                          child: Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: scheme.tertiary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: scheme.surface,
                                width: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Text(
                      doc.title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                        fontStyle:
                            doc.isDirty ? FontStyle.italic : FontStyle.normal,
                      ),
                    ),
                    IconButton(
                      iconSize: 16,
                      visualDensity: VisualDensity.compact,
                      tooltip: context.tr('Tutup tab'),
                      icon: const Icon(Icons.close),
                      onPressed: () async {
                        await session.close(index);
                        if (session.isEmpty && context.mounted) {
                          Navigator.of(context).maybePop();
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EditorBody extends StatefulWidget {
  const _EditorBody({
    super.key,
    required this.doc,
    required this.showFind,
    required this.findFocusRequest,
    required this.findBarKey,
    required this.onCloseFind,
    required this.editorFocusNode,
  });

  final EditorDocument doc;
  final bool showFind;
  final int findFocusRequest;
  final GlobalKey<FindReplaceBarState> findBarKey;
  final VoidCallback onCloseFind;
  final FocusNode editorFocusNode;

  @override
  State<_EditorBody> createState() => _EditorBodyState();
}

class _EditorBodyState extends State<_EditorBody> {
  static const AutocompleteEngine _engine = AutocompleteEngine();

  List<CompletionItem> _items = const <CompletionItem>[];
  String _prefix = '';
  bool _dismissed = false;
  GitLfsPointer? _lfsPointer;
  bool _lfsDownloading = false;
  final GlobalKey _editorViewportKey = GlobalKey();
  bool _restoringScroll = false;
  int _restoreToken = 0;
  List<SnippetStop> _snippetStops = const <SnippetStop>[];
  int _snippetStopIndex = -1;
  String? _snippetSnapshot;

  CodeController get _controller => widget.doc.controller;

  @override
  void initState() {
    super.initState();
    _lfsPointer = parseGitLfsPointer(_controller.fullText);
    _controller.addListener(_handleChange);
    _scheduleRestoreScroll();
  }

  @override
  void didUpdateWidget(covariant _EditorBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.doc != widget.doc) {
      if (!oldWidget.doc.isDisposed) {
        oldWidget.doc.controller.removeListener(_handleChange);
      }
      widget.doc.controller.addListener(_handleChange);
      _items = const <CompletionItem>[];
      _prefix = '';
      _dismissed = false;
      _clearSnippetState();
      _lfsPointer = parseGitLfsPointer(_controller.fullText);
      _scheduleRestoreScroll();
    }
  }

  void _scheduleRestoreScroll() {
    final token = ++_restoreToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(_restoreScroll(token));
    });
  }

  ScrollableState? _findVerticalScrollable() {
    final root = _editorViewportKey.currentContext;
    if (root is! Element) {
      return null;
    }
    ScrollableState? found;
    void visit(Element element) {
      if (found != null) {
        return;
      }
      if (element is StatefulElement) {
        final state = element.state;
        if (state is ScrollableState && state.widget.axis == Axis.vertical) {
          found = state;
          return;
        }
      }
      element.visitChildren(visit);
    }

    root.visitChildren(visit);
    return found;
  }

  Future<void> _restoreScroll(int token) async {
    final doc = widget.doc;
    final offset = doc.scrollOffset;
    if (!offset.isFinite || offset <= 0) {
      return;
    }
    _restoringScroll = true;
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        if (!mounted || token != _restoreToken || widget.doc != doc) {
          return;
        }
        final position = _findVerticalScrollable()?.position;
        if (position != null && position.hasContentDimensions) {
          final target = offset
              .clamp(position.minScrollExtent, position.maxScrollExtent)
              .toDouble();
          if ((position.pixels - target).abs() > 0.5) {
            position.jumpTo(target);
          }
          return;
        }
        await WidgetsBinding.instance.endOfFrame;
      }
    } finally {
      if (token == _restoreToken) {
        _restoringScroll = false;
      }
    }
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (_restoringScroll || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (mounted) {
      context.read<EditorSession>().recordScroll(
            widget.doc.path,
            notification.metrics.pixels,
          );
    }
    return false;
  }

  @override
  void dispose() {
    if (!widget.doc.isDisposed) {
      widget.doc.controller.removeListener(_handleChange);
    }
    super.dispose();
  }

  void _syncLfsPointer() {
    final next = parseGitLfsPointer(_controller.fullText);
    if (next?.oid == _lfsPointer?.oid && next?.size == _lfsPointer?.size) {
      return;
    }
    setState(() => _lfsPointer = next);
  }

  Future<void> _downloadLfs() async {
    if (_lfsDownloading) {
      return;
    }
    final root = context.read<WorkspaceService>().rootPath;
    final docPath = widget.doc.path.replaceAll('\\', '/');
    final rootPath = root.replaceAll('\\', '/');
    if (rootPath.isEmpty ||
        !(docPath == rootPath || docPath.startsWith('$rootPath/'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'File ini berada di luar proyek sehingga isi LFS tidak bisa '
              'diunduh dari layar ini.',
            ),
          ),
        ),
      );
      return;
    }
    final relative = docPath.substring(rootPath.length + 1);
    final messenger = ScaffoldMessenger.of(context);
    final session = context.read<EditorSession>();
    final ssh = context.read<SshService>();
    setState(() => _lfsDownloading = true);
    try {
      final remote = await GitWorker.remoteUrl(root);
      if (remote == null || remote.trim().isEmpty) {
        throw const GitRemoteException(
          'Remote Git belum diatur. Atur URL dan token dulu untuk mengunduh '
          'isi LFS.',
        );
      }
      final credentials = await GitCredentialsService.loadForUrl(remote);
      SshProfile? profile;
      if (credentials.sshProfileId.trim().isNotEmpty) {
        profile = ssh.profileById(credentials.sshProfileId.trim());
        if (profile == null) {
          throw const GitRemoteException(
            'Profil SSH untuk remote ini tidak ditemukan. Atur ulang remote '
            'dan pilih profil SSH.',
          );
        }
      }
      final summary = await GitWorker.downloadLfs(
        root,
        credentials,
        sshProfile: profile,
        knownHosts: Map<String, String>.of(ssh.knownHosts),
        path: relative,
      );
      await session.reloadFromDisk(widget.doc.path);
      if (!mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            summary.downloaded > 0
                ? context.tr('Isi LFS diunduh ({count} objek)', {
                    'count': summary.downloaded,
                  })
                : context.tr('Isi LFS sudah tersedia di perangkat'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal mengunduh isi LFS: {error}', {
              'error': error,
            }),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _lfsDownloading = false);
      }
    }
  }

  void _handleChange() {
    if (!mounted) {
      return;
    }
    _syncLfsPointer();
    final text = _controller.text;
    final snapshot = _snippetSnapshot;
    if (snapshot != null && snapshot != text) {
      _shiftSnippetStops(snapshot, text);
      _snippetSnapshot = text;
    }
    if (widget.doc.plainMode) {
      return;
    }

    final selection = _controller.selection;
    if (!selection.isValid || !selection.isCollapsed) {
      _setSuggestions(const <CompletionItem>[], '');
      return;
    }

    final cursor = selection.baseOffset;
    if (cursor < 0 || cursor > text.length) {
      _setSuggestions(const <CompletionItem>[], '');
      return;
    }

    final prefix = _engine.prefixAt(text, cursor);
    if (prefix != _prefix) {
      _dismissed = false;
    }

    // Emmet-lite: `!`, `div.container`, `ul>li*3`, dll. Ditangani sebelum
    // prefix biasa karena `!`, `.`, `>` bukan karakter kata.
    if (widget.doc.languageId == 'html' &&
        !_engine.inHtmlRawText(text, cursor)) {
      final abbreviation = _engine.abbreviationAt(text, cursor);
      if (EmmetExpander.shouldOffer(abbreviation)) {
        final expanded = EmmetExpander.expand(abbreviation);
        if (expanded != null) {
          final key = '\u0000emmet:$abbreviation';
          if (key != _prefix) {
            _dismissed = false;
          }
          _setSuggestions(
            _dismissed
                ? const <CompletionItem>[]
                : <CompletionItem>[
                    CompletionItem(
                      label: 'Emmet: $abbreviation',
                      insert: expanded,
                      replaceStart: cursor - abbreviation.length,
                      detail: context.tr('Perluas singkatan'),
                      kind: CompletionKind.snippet,
                    ),
                  ],
            key,
          );
          return;
        }
      }
    }

    if (_dismissed) {
      _setSuggestions(const <CompletionItem>[], prefix);
      return;
    }

    final projectIndex = context.read<ProjectIndexService>();
    final items = _engine.suggest(
      text: text,
      cursor: cursor,
      spec: widget.doc.spec,
      languageId: widget.doc.languageId,
      index: projectIndex.index,
      filePath: projectIndex.relativePathFor(widget.doc.path),
    );
    _setSuggestions(
      _withUserSnippets(items, prefix, widget.doc.languageId, cursor),
      prefix,
    );
  }

  /// Menambahkan snippet buatan pengguna dan plugin di atas saran bawaan.
  List<CompletionItem> _withUserSnippets(
    List<CompletionItem> items,
    String prefix,
    String languageId,
    int cursor,
  ) {
    if (prefix.isEmpty) {
      return items;
    }
    final lower = prefix.toLowerCase();
    final custom = <CompletionItem>[];
    for (final snippet in context.read<SnippetService>().forLanguage(
          languageId,
        )) {
      if (!snippet.label.toLowerCase().startsWith(lower)) {
        continue;
      }
      custom.add(
        CompletionItem(
          label: snippet.label,
          insert: snippet.body,
          replaceStart: cursor - prefix.length,
          detail: snippet.description.isEmpty
              ? context.tr('Snippet saya')
              : snippet.description,
          kind: CompletionKind.snippet,
        ),
      );
      if (custom.length >= 4) {
        break;
      }
    }
    for (final entry in context.read<PluginService>().snippetsForLanguage(
          languageId,
        )) {
      if (custom.length >= 6) {
        break;
      }
      final snippet = entry.snippet;
      if (!snippet.label.toLowerCase().startsWith(lower)) {
        continue;
      }
      custom.add(
        CompletionItem(
          label: snippet.label,
          insert: snippet.body,
          replaceStart: cursor - prefix.length,
          detail: snippet.description.isEmpty
              ? entry.pluginName
              : '${entry.pluginName} · ${snippet.description}',
          kind: CompletionKind.snippet,
        ),
      );
    }
    if (custom.isEmpty) {
      return items;
    }
    return <CompletionItem>[...custom, ...items];
  }

  void _setSuggestions(List<CompletionItem> items, String prefix) {
    if (prefix == _prefix && _sameItems(items, _items)) {
      return;
    }
    setState(() {
      _items = items;
      _prefix = prefix;
    });
  }

  bool _sameItems(List<CompletionItem> a, List<CompletionItem> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i].label != b[i].label ||
          a[i].insertText != b[i].insertText ||
          a[i].kind != b[i].kind ||
          a[i].detail != b[i].detail) {
        return false;
      }
    }
    return true;
  }

  void _dismiss() {
    setState(() {
      _dismissed = true;
      _items = const <CompletionItem>[];
    });
  }

  void _insert(CompletionItem item) {
    final controller = _controller;
    final text = controller.text;
    final selection = controller.selection;
    if (!selection.isValid) {
      return;
    }

    final cursor = selection.baseOffset;
    if (cursor < 0 || cursor > text.length) {
      return;
    }

    final prefix = _engine.prefixAt(text, cursor);
    final start = item.replaceStart ?? (cursor - prefix.length);

    final before = start > 0 ? text.substring(0, start) : '';
    final lineStart = before.lastIndexOf('\n') + 1;
    final indent = leadingWhitespace(text.substring(lineStart, start));

    var insert = _engine.contextualInsert(
      text: text,
      prefixStart: start,
      item: item,
    );
    if (indent.isNotEmpty) {
      insert = insert.replaceAll('\n', '\n$indent');
    }

    final parsed = parseSnippet(insert);
    insert = parsed.text;

    controller.selection = TextSelection(
      baseOffset: start,
      extentOffset: cursor,
    );
    controller.insertStr(insert);

    final insertedEnd =
        (start + insert.length).clamp(0, controller.text.length).toInt();
    if (parsed.hasMarkers && parsed.stops.length > 1) {
      _startSnippetSession(start, parsed);
    } else {
      _clearSnippetState();
      var caret = insertedEnd;
      if (parsed.hasMarkers && parsed.stops.isNotEmpty) {
        caret = (start + parsed.stops.last.offset)
            .clamp(0, controller.text.length)
            .toInt();
      }
      controller.setCursor(caret);
    }

    setState(() {
      _items = const <CompletionItem>[];
      _prefix = '';
    });
  }

  void _startSnippetSession(int start, ParsedSnippet parsed) {
    _snippetStops = parsed.stops
        .map(
          (stop) => SnippetStop(
            order: stop.order,
            offset: start + stop.offset,
            length: stop.length,
            placeholder: stop.placeholder,
          ),
        )
        .toList(growable: false);
    _snippetStopIndex = -1;
    _snippetSnapshot = _controller.text;
    _selectSnippetStop(0);
  }

  void _selectSnippetStop(int index) {
    if (index < 0 || index >= _snippetStops.length) {
      _clearSnippetState();
      setState(() {});
      return;
    }
    final stop = _snippetStops[index];
    final text = _controller.text;
    final offset = stop.offset.clamp(0, text.length).toInt();
    final end = (stop.offset + stop.length).clamp(offset, text.length).toInt();
    _snippetStopIndex = index;
    _snippetSnapshot = text;
    _controller.selection = TextSelection(
      baseOffset: offset,
      extentOffset: end,
    );
    setState(() {});
  }

  void _nextSnippetStop() {
    if (_snippetStops.isEmpty) {
      return;
    }
    final next = _snippetStopIndex + 1;
    if (next >= _snippetStops.length) {
      _finishSnippetSession();
      return;
    }
    _selectSnippetStop(next);
  }

  void _finishSnippetSession() {
    final stops = _snippetStops;
    final index = _snippetStopIndex;
    var caret = _controller.selection.extentOffset;
    if (index >= 0 && index < stops.length) {
      final stop = stops[index];
      caret = stop.offset + stop.length;
    }
    _clearSnippetState();
    _controller.setCursor(
      caret.clamp(0, _controller.text.length).toInt(),
    );
    setState(() {});
  }

  void _clearSnippetState() {
    _snippetStops = const <SnippetStop>[];
    _snippetStopIndex = -1;
    _snippetSnapshot = null;
  }

  void _shiftSnippetStops(String oldText, String newText) {
    if (_snippetStops.isEmpty || oldText == newText) {
      return;
    }
    final minLength =
        oldText.length < newText.length ? oldText.length : newText.length;
    var start = 0;
    while (start < minLength &&
        oldText.codeUnitAt(start) == newText.codeUnitAt(start)) {
      start++;
    }
    var oldEnd = oldText.length;
    var newEnd = newText.length;
    while (oldEnd > start &&
        newEnd > start &&
        oldText.codeUnitAt(oldEnd - 1) == newText.codeUnitAt(newEnd - 1)) {
      oldEnd--;
      newEnd--;
    }
    final delta = newText.length - oldText.length;
    _snippetStops = _snippetStops.map((stop) {
      var offset = stop.offset;
      var length = stop.length;
      final editedInside =
          stop.offset < oldEnd && stop.offset + stop.length > start;
      if (offset >= oldEnd) {
        offset += delta;
      } else if (offset > start) {
        offset = start;
      }
      if (editedInside) {
        length = 0;
      }
      final safeOffset = offset.clamp(0, newText.length).toInt();
      final safeLength = length.clamp(0, newText.length - safeOffset).toInt();
      return SnippetStop(
        order: stop.order,
        offset: safeOffset,
        length: safeLength,
        placeholder: stop.placeholder,
      );
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    final pluginThemes = context.watch<PluginService>().themes;
    final theme = editorThemeById(settings.editorThemeId, extra: pluginThemes);
    final gutterWidth = 20 + settings.fontSize * 3;
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Column(
      children: [
        if (widget.doc.plainMode) const _PlainModeBanner(),
        if (_lfsPointer != null)
          _LfsPointerBanner(
            pointer: _lfsPointer!,
            downloading: _lfsDownloading,
            onDownload: _downloadLfs,
          ),
        if (widget.showFind)
          FindReplaceBar(
            key: widget.findBarKey,
            controller: _controller,
            focusRequest: widget.findFocusRequest,
            onClose: widget.onCloseFind,
          ),
        Expanded(
          child: CodeTheme(
            data: CodeThemeData(styles: theme.styles),
            child: Container(
              color: theme.background,
              child: NotificationListener<ScrollNotification>(
                onNotification: _onScrollNotification,
                child: KeyedSubtree(
                  key: _editorViewportKey,
                  child: CodeField(
                    key: PageStorageKey<String>(
                      'editor-scroll-${widget.doc.path}',
                    ),
                    controller: _controller,
                    focusNode: widget.editorFocusNode,
                    expands: true,
                    wrap: settings.wordWrap,
                    background: theme.background,
                    cursorColor: theme.foreground,
                    padding: const EdgeInsets.only(right: 12, bottom: 32),
                    textStyle: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: settings.fontSize,
                      height: 1.45,
                      color: theme.foreground,
                    ),
                    gutterStyle: settings.showLineNumbers
                        ? GutterStyle(
                            width: gutterWidth,
                            background: theme.background,
                            showErrors: false,
                            showFoldingHandles: !widget.doc.plainMode,
                            textStyle: TextStyle(
                              fontSize: settings.fontSize * 0.85,
                              color: theme.foreground.withAlpha(115),
                            ),
                          )
                        : GutterStyle.none,
                  ),
                ),
              ),
            ),
          ),
        ),
        _EditorStatusBar(doc: widget.doc),
        if (settings.showAutocomplete &&
            !widget.doc.plainMode &&
            _items.isNotEmpty)
          CompletionBar(
            items: _items,
            onSelected: _insert,
            onDismiss: _dismiss,
          ),
        if (_snippetStops.isNotEmpty)
          _SnippetNavBar(
            current: _snippetStopIndex,
            total: _snippetStops.length,
            onNext: _nextSnippetStop,
            onDone: _finishSnippetSession,
          ),
        if (keyboardVisible)
          _QuickKeysBar(
            controller: _controller,
            onTab: _snippetStops.isEmpty ? null : _nextSnippetStop,
          ),
      ],
    );
  }
}

class _LfsPointerBanner extends StatelessWidget {
  const _LfsPointerBanner({
    required this.pointer,
    required this.downloading,
    required this.onDownload,
  });

  final GitLfsPointer pointer;
  final bool downloading;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              Icons.link_off,
              size: 17,
              color: scheme.onTertiaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.tr(
                  'Ini pointer Git LFS untuk file {size} ({oid}). Ketuk Unduh '
                  'isi LFS untuk mengambil isi asli dari remote.',
                  {
                    'size': formatByteSize(pointer.size),
                    'oid': '${pointer.digest.substring(0, 12)}…',
                  },
                ),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onTertiaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (downloading)
              const Padding(
                padding: EdgeInsets.all(8),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(
                onPressed: onDownload,
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onTertiaryContainer,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(context.tr('Unduh isi LFS')),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlainModeBanner extends StatelessWidget {
  const _PlainModeBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(Icons.speed, size: 16, color: scheme.onSecondaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.tr(
                  'Mode ringan: file besar — highlight & autocomplete dimatikan',
                ),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSecondaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditorStatusBar extends StatelessWidget {
  const _EditorStatusBar({required this.doc});

  final EditorDocument doc;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: doc.controller,
      builder: (context, value, _) {
        final selection = value.selection;
        final caret = selection.isValid ? selection.extentOffset : 0;
        final status = editorStatusFor(
          value.text,
          caret,
          selectionStart: selection.isValid ? selection.start : -1,
          selectionEnd: selection.isValid ? selection.end : -1,
        );
        final leftParts = <String>[
          context.tr('Baris {line}, kolom {column}', {
            'line': status.line,
            'column': status.column,
          }),
          if (status.selectedCharacters > 0)
            context.tr('{count} karakter dipilih', {
              'count': status.selectedCharacters,
            }),
        ];
        final right = '${languageLabelForId(doc.languageId)} · '
            '${context.tr('{count} baris total', {
              'count': status.totalLines,
            })}';

        return Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            border: Border(
              top: BorderSide(color: scheme.outlineVariant, width: 0.6),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  leftParts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: Text(
                  right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SnippetNavBar extends StatelessWidget {
  const _SnippetNavBar({
    required this.current,
    required this.total,
    required this.onNext,
    required this.onDone,
  });

  final int current;
  final int total;
  final VoidCallback onNext;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shown = (current < 0 ? 0 : current) + 1;
    final isLast = current >= total - 1;
    return Material(
      color: scheme.secondaryContainer,
      child: SizedBox(
        height: 40,
        child: Row(
          children: [
            const SizedBox(width: 12),
            Icon(
              Icons.keyboard_tab,
              size: 16,
              color: scheme.onSecondaryContainer,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                context.tr('Tab {current}/{total}', {
                  'current': shown > total ? total : shown,
                  'total': total,
                }),
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSecondaryContainer,
                ),
              ),
            ),
            if (!isLast)
              TextButton(
                onPressed: onNext,
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onSecondaryContainer,
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(context.tr('Berikutnya')),
              ),
            TextButton(
              onPressed: onDone,
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSecondaryContainer,
                visualDensity: VisualDensity.compact,
              ),
              child: Text(context.tr('Selesai')),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickKeysBar extends StatelessWidget {
  const _QuickKeysBar({required this.controller, this.onTab});

  final CodeController controller;
  final VoidCallback? onTab;

  static const List<String> _keys = <String>[
    'Tab',
    '←',
    '→',
    '↑',
    '↓',
    '(',
    ')',
    '{',
    '}',
    '[',
    ']',
    '<',
    '>',
    '=',
    ';',
    ':',
    '"',
    "'",
    '/',
    '*',
    '+',
    '-',
    '_',
    '!',
    '?',
    '@',
    '#',
    '.',
    ',',
  ];

  void _handle(String key) {
    final selection = controller.selection;
    if (!selection.isValid) {
      return;
    }

    switch (key) {
      case 'Tab':
        if (onTab != null) {
          onTab!();
        } else {
          controller.insertStr('  ');
        }
      case '←':
        final back = selection.baseOffset - 1;
        controller.setCursor(back < 0 ? 0 : back);
      case '→':
        final forward = selection.baseOffset + 1;
        final max = controller.text.length;
        controller.setCursor(forward > max ? max : forward);
      case '↑':
        controller.setCursor(moveCaretVertically(
          controller.text,
          selection.baseOffset,
          -1,
        ));
      case '↓':
        controller.setCursor(moveCaretVertically(
          controller.text,
          selection.baseOffset,
          1,
        ));
      default:
        controller.insertStr(key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: scheme.surfaceContainerHighest,
      child: SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          itemCount: _keys.length,
          separatorBuilder: (_, __) => const SizedBox(width: 4),
          itemBuilder: (context, index) {
            final key = _keys[index];
            final isTab = key == 'Tab';
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _handle(key),
              child: Container(
                alignment: Alignment.center,
                padding: EdgeInsets.symmetric(horizontal: isTab ? 12 : 9),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: scheme.outlineVariant, width: 0.6),
                ),
                child: Text(
                  key,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: isTab ? FontWeight.w600 : FontWeight.w400,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
