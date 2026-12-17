import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/ansi_terminal.dart';
import '../core/i18n.dart';
import '../core/local_terminal.dart';
import '../services/editor_session.dart';
import '../services/file_open_service.dart';
import '../services/local_terminal_service.dart';
import '../services/terminal_history_store.dart';
import '../services/workspace_service.dart';
import '../widgets/shortcuts_dialog.dart';

/// Terminal shell lokal yang berjalan di dalam folder proyek.
///
/// Bukan PTY penuh: setiap perintah dijalankan lewat `/system/bin/sh -c`.
/// Perintah sehari-hari, pipe, redirect, dan warna ANSI didukung; aplikasi
/// layar penuh seperti `vim`/`htop` belum.
///
/// Bisa dipakai sebagai layar penuh (`embedded: false`) atau sebagai panel
/// di dalam editor/pratinjau (`embedded: true`) dengan header ringkas.
class LocalTerminalScreen extends StatefulWidget {
  const LocalTerminalScreen({
    super.key,
    required this.projectRoot,
    required this.projectName,
    this.initialDirectory,
    this.embedded = false,
    this.onClose,
  });

  final String projectRoot;
  final String projectName;
  final String? initialDirectory;

  /// Mode panel: header ringkas, tanpa AppBar dan tanpa fokus otomatis.
  final bool embedded;

  /// Dipanggil saat perintah `exit` dijalankan dalam mode panel.
  final VoidCallback? onClose;

  @override
  State<LocalTerminalScreen> createState() => _LocalTerminalScreenState();
}

class _LocalTerminalScreenState extends State<LocalTerminalScreen> {
  static const Color _terminalBackground = Color(0xFF0E1116);
  static const Color _terminalForeground = Color(0xFFE6E6E6);
  static const Color _barBackground = Color(0xFF151A21);

  static const List<Color> _palette = <Color>[
    Color(0xFF000000),
    Color(0xFFCD3131),
    Color(0xFF0DBC79),
    Color(0xFFE5E510),
    Color(0xFF2472C8),
    Color(0xFFBC3FBC),
    Color(0xFF11A8CD),
    Color(0xFFE5E5E5),
    Color(0xFF666666),
    Color(0xFFF14C4C),
    Color(0xFF23D18B),
    Color(0xFFF5F543),
    Color(0xFF3B8EEA),
    Color(0xFFD670D6),
    Color(0xFF29B8DB),
    Color(0xFFFFFFFF),
  ];

  final AnsiTerminal _terminal = AnsiTerminal(maxLines: 4000);
  final ScrollController _scroll = ScrollController();
  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final TerminalHistoryStore _historyStore = const TerminalHistoryStore();
  TerminalHistory _history = TerminalHistory();
  final LocalTerminalService _service = LocalTerminalService();

  Timer? _repaintTimer;
  bool _running = false;
  bool _completing = false;
  bool _stickToBottom = true;
  bool _welcomeWritten = false;
  bool _suppressInputChange = false;
  Future<void> _saveQueue = Future<void>.value();
  String _cwd = '';
  String? _previousCwd;

  @override
  void initState() {
    super.initState();
    _cwd = _initialDirectory();
    _scroll.addListener(_handleScroll);
    unawaited(_loadHistory());
  }

  Future<void> _loadHistory() async {
    if (_rootPath.trim().isEmpty) {
      return;
    }
    try {
      final stored = await _historyStore.load(_rootPath);
      if (!mounted || stored.isEmpty) {
        return;
      }
      final current = _history.entries;
      _history = TerminalHistory(
        initialEntries: <String>[...stored, ...current],
      );
      if (current.isNotEmpty) {
        _persistHistory();
      }
    } catch (_) {
      // Riwayat persisten bersifat tambahan; kegagalan baca tidak boleh
      // menghentikan terminal.
    }
  }

  void _persistHistory() {
    if (_rootPath.trim().isEmpty) {
      return;
    }
    final entries = _history.entries;
    final root = _rootPath;
    _saveQueue = _saveQueue.then((_) async {
      try {
        await _historyStore.save(root, entries);
      } catch (_) {
        // Gagal menulis riwayat tidak boleh menghentikan terminal.
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_welcomeWritten) {
      return;
    }
    _welcomeWritten = true;
    _writeWelcome();
    if (widget.embedded) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _inputFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _repaintTimer?.cancel();
    _service.dispose();
    _scroll.dispose();
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  String _initialDirectory() {
    final root = widget.projectRoot;
    if (root.isEmpty) {
      return '';
    }
    final initial = widget.initialDirectory;
    if (initial == null || initial.trim().isEmpty) {
      return root;
    }
    final result = resolveTerminalDirectory(
      rootPath: root,
      currentPath: root,
      argument: initial,
    );
    return result.path ?? root;
  }

  String get _rootPath => widget.projectRoot;

  String get _prompt => terminalPrompt(_rootPath, _cwd);

  void _handleScroll() {
    if (!_scroll.hasClients) {
      return;
    }
    final position = _scroll.position;
    _stickToBottom = position.pixels >= position.maxScrollExtent - 48;
  }

  void _writeWelcome() {
    _terminal.write('\x1b[1;36mNcode Terminal\x1b[0m\n');
    _terminal.write(
      '${context.tr('Folder proyek')}: '
      '${terminalDisplayPath(_rootPath, _cwd)}\n',
    );
    _terminal.write(
      '${context.tr('Perintah berjalan di sandbox aplikasi, bukan sebagai root.')}\n',
    );
    _terminal.write(
      '${context.tr('Ketik `help` untuk bantuan. Aplikasi layar penuh seperti vim/htop belum didukung.')}\n\n',
    );
    _scheduleRepaint();
  }

  void _appendText(String text) {
    if (text.isEmpty || !mounted) {
      return;
    }
    _terminal.write(text);
    _scheduleRepaint();
  }

  void _scheduleRepaint() {
    _repaintTimer ??= Timer(const Duration(milliseconds: 60), () {
      _repaintTimer = null;
      if (!mounted) {
        return;
      }
      setState(() {});
      if (_stickToBottom) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scroll.hasClients) {
            _scroll.jumpTo(_scroll.position.maxScrollExtent);
          }
        });
      }
    });
  }

  void _ensureNewline() {
    if (_terminal.column != 0) {
      _terminal.write('\n');
    }
  }

  void _writeLine(String text) {
    _appendText('$text\n');
  }

  void _writeError(String text) {
    _appendText('\x1b[31m$text\x1b[0m\n');
  }

  void _setInput(String text) {
    _suppressInputChange = true;
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _suppressInputChange = false;
    _inputFocus.requestFocus();
  }

  void _onInputChanged(String value) {
    if (!_suppressInputChange) {
      _history.resetCursor();
    }
  }

  void _historyPrevious() {
    if (_running) {
      return;
    }
    final command = _history.previous();
    if (command != null) {
      _setInput(command);
    }
  }

  void _historyNext() {
    if (_running) {
      return;
    }
    final command = _history.next();
    if (command != null) {
      _setInput(command);
    }
  }

  Future<void> _completeInput() async {
    if (_running || _completing) {
      return;
    }
    _completing = true;
    try {
      await _completeInputNow();
    } finally {
      _completing = false;
    }
  }

  Future<void> _completeInputNow() async {
    final text = _input.text;
    final selection = _input.selection;
    final cursor = selection.isValid
        ? selection.baseOffset.clamp(0, text.length).toInt()
        : text.length;
    final query = parseTerminalCompletion(text, cursor);
    List<TerminalCompletionSuggestion> suggestions;
    if (query.isCommand) {
      suggestions = buildTerminalCommandCompletions(query.token);
    } else {
      if (query.token.startsWith('-')) {
        return;
      }
      final directory = _completionDirectory(query.token);
      if (directory == null) {
        return;
      }
      final entries = <TerminalPathEntry>[];
      try {
        await for (final entity in Directory(
          directory,
        ).list(followLinks: false)) {
          if (entries.length >= 1000) {
            break;
          }
          final name = entity.path.replaceAll('\\', '/').split('/').last;
          if (name.isEmpty) {
            continue;
          }
          final type =
              await FileSystemEntity.type(entity.path, followLinks: false);
          entries.add(
            TerminalPathEntry(
              name,
              isDirectory: type == FileSystemEntityType.directory,
            ),
          );
        }
      } catch (_) {
        return;
      }
      suggestions = buildTerminalPathCompletions(
        token: query.token,
        entries: entries,
        directoriesOnly: query.directoriesOnly,
      );
    }
    if (!mounted || suggestions.isEmpty) {
      if (mounted) {
        _showSnack(context.tr('Tidak ada saran pelengkapan.'));
      }
      return;
    }
    if (suggestions.length == 1) {
      _applyCompletion(query, suggestions.single);
      return;
    }
    final selected = await showModalBottomSheet<TerminalCompletionSuggestion>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    const Icon(Icons.keyboard_tab),
                    const SizedBox(width: 10),
                    Text(
                      sheetContext.tr('Pelengkapan perintah & path'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.55,
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: suggestions.length,
                    itemBuilder: (context, index) {
                      final suggestion = suggestions[index];
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          suggestion.isCommand
                              ? Icons.terminal
                              : suggestion.isDirectory
                                  ? Icons.folder_outlined
                                  : Icons.insert_drive_file_outlined,
                          size: 20,
                        ),
                        title: Text(
                          suggestion.display,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12.5,
                          ),
                        ),
                        onTap: () => Navigator.of(sheetContext).pop(suggestion),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted) {
      return;
    }
    if (selected != null) {
      _applyCompletion(query, selected);
    } else {
      _inputFocus.requestFocus();
    }
  }

  String? _completionDirectory(String token) {
    if (_rootPath.isEmpty) {
      return null;
    }
    final slash = token.lastIndexOf('/');
    final directoryArgument = slash < 0 ? '' : token.substring(0, slash + 1);
    if (directoryArgument.isEmpty) {
      return _cwd;
    }
    final resolved = resolveTerminalDirectory(
      rootPath: _rootPath,
      currentPath: _cwd,
      argument: directoryArgument,
    );
    return resolved.ok ? resolved.path : null;
  }

  void _applyCompletion(
    TerminalCompletionQuery query,
    TerminalCompletionSuggestion suggestion,
  ) {
    final result = applyTerminalCompletion(
      input: _input.text,
      query: query,
      suggestion: suggestion,
    );
    _suppressInputChange = true;
    _input.value = TextEditingValue(
      text: result.text,
      selection: TextSelection.collapsed(offset: result.cursor),
    );
    _suppressInputChange = false;
    _history.resetCursor();
    _inputFocus.requestFocus();
  }

  void _handleInterrupt() {
    if (_running) {
      _stopCommand();
      return;
    }
    if (_input.text.isNotEmpty) {
      _setInput('');
      _appendText('\x1b[31m^C\x1b[0m\n');
    }
  }

  void _clearInputLine() {
    if (_running) {
      return;
    }
    _setInput('');
  }

  void _showShortcuts() {
    showShortcutsDialog(
      context,
      items: <ShortcutHelpItem>[
        ShortcutHelpItem(
            '↑ / ↓', context.tr('Riwayat perintah sebelumnya/berikutnya')),
        ShortcutHelpItem('Tab', context.tr('Lengkapi nama perintah atau path')),
        ShortcutHelpItem(
          'Ctrl+C',
          context.tr('Hentikan perintah yang berjalan atau batalkan input'),
        ),
        ShortcutHelpItem('Ctrl+L', context.tr('Bersihkan layar terminal')),
        ShortcutHelpItem('Ctrl+U', context.tr('Hapus baris input')),
      ],
    );
  }

  Future<void> _submit() async {
    if (_running) {
      _showSnack(context.tr('Tunggu perintah selesai atau tekan Hentikan.'));
      return;
    }
    final raw = _input.text.trim();
    if (raw.isEmpty) {
      return;
    }
    _input.clear();
    _history.add(raw);
    _persistHistory();
    _appendText('$_prompt$raw\n');

    final line = parseTerminalLine(raw);
    final name = line.name.toLowerCase();
    switch (name) {
      case 'cd':
        await _changeDirectory(line.argument);
        return;
      case 'pwd':
        _writeLine(_cwd);
        return;
      case 'clear':
        _clearTerminal();
        return;
      case 'help':
        _writeHelp();
        return;
      case 'history':
        _writeHistory();
        return;
      case 'open':
        await _openFile(line.argument);
        return;
      case 'exit':
        if (widget.embedded) {
          widget.onClose?.call();
        } else {
          Navigator.of(context).maybePop();
        }
        return;
      default:
        await _runShell(raw);
    }
  }

  Future<void> _changeDirectory(String argument) async {
    if (argument == '-') {
      final previous = _previousCwd;
      if (previous == null) {
        _writeError(context.tr('Belum ada folder sebelumnya.'));
        return;
      }
      final old = _cwd;
      setState(() {
        _cwd = previous;
        _previousCwd = old;
      });
      _writeLine(_cwd);
      return;
    }

    final result = resolveTerminalDirectory(
      rootPath: _rootPath,
      currentPath: _cwd,
      argument: argument,
    );
    if (!result.ok) {
      _writeError(context.tr(result.error!));
      return;
    }
    final target = result.path!;
    if (!await Directory(target).exists()) {
      _writeError(
        context.tr('Folder tidak ditemukan: {path}', {
          'path': terminalDisplayPath(_rootPath, target),
        }),
      );
      return;
    }
    setState(() {
      _previousCwd = _cwd;
      _cwd = target;
    });
  }

  Future<void> _openFile(String argument) async {
    if (argument.trim().isEmpty) {
      _writeError(context.tr('Gunakan: open <file>'));
      return;
    }
    final result = resolveTerminalFile(
      rootPath: _rootPath,
      currentPath: _cwd,
      argument: argument,
    );
    if (!result.ok) {
      _writeError(context.tr(result.error!));
      return;
    }
    final path = result.path!;
    final type = await FileSystemEntity.type(path);
    if (type == FileSystemEntityType.notFound) {
      _writeError(
        context.tr('File tidak ditemukan: {path}', {
          'path': terminalDisplayPath(_rootPath, path),
        }),
      );
      return;
    }
    if (type == FileSystemEntityType.directory) {
      _writeError(
        context.tr('Bukan file: {path}', {
          'path': terminalDisplayPath(_rootPath, path),
        }),
      );
      return;
    }

    _writeLine(
      context.tr('Membuka {path}…', {
        'path': terminalDisplayPath(_rootPath, path),
      }),
    );
    await FileOpenService.openEditor(
      context,
      path,
      pushEditor: !widget.embedded,
    );
    if (mounted) {
      _inputFocus.requestFocus();
    }
  }

  void _writeHelp() {
    _appendText(
      context.tr(
        'Perintah bawaan:\n'
        '  cd <folder>   pindah folder di dalam proyek\n'
        '  pwd           tampilkan folder aktif\n'
        '  clear         bersihkan layar\n'
        '  open <file>   buka file di editor\n'
        '  history       tampilkan riwayat perintah\n'
        '  exit          tutup terminal\n'
        '\nDengan keyboard fisik: Tab melengkapi perintah/path, '
        'panah atas/bawah membuka riwayat persisten, Ctrl+C menghentikan '
        'perintah, Ctrl+L membersihkan layar.\n'
        'Perintah lain dijalankan lewat shell Android '
        '(pipe dan redirect didukung).\n',
      ),
    );
  }

  void _writeHistory() {
    final entries = _history.entries;
    if (entries.isEmpty) {
      _writeLine(context.tr('Belum ada riwayat perintah.'));
      return;
    }
    for (var index = 0; index < entries.length; index++) {
      _writeLine('  ${index + 1}. ${entries[index]}');
    }
  }

  Future<void> _runShell(String command) async {
    if (_rootPath.isEmpty) {
      _writeError(context.tr('Folder proyek tidak tersedia.'));
      return;
    }

    final session = context.read<EditorSession>();
    setState(() => _running = true);
    var refreshProject = false;
    try {
      // Simpan pekerjaan editor dulu supaya perintah terminal tidak
      // menimpa perubahan yang masih tertunda.
      await session.saveAll();
      if (!mounted) {
        return;
      }
      final result = await _service.run(
        command: command,
        workingDirectory: _cwd,
        homeDirectory: _rootPath,
        onOutput: _appendText,
      );
      if (!mounted) {
        return;
      }
      _ensureNewline();
      if (result.stopped) {
        _writeLine(context.tr('Perintah dihentikan.'));
      } else if (result.exitCode != 0) {
        _writeLine(
          context.tr('Perintah selesai dengan kode {code}.', {
            'code': result.exitCode,
          }),
        );
      }
      refreshProject = true;
    } catch (error) {
      if (mounted) {
        _ensureNewline();
        _writeError(
          context.tr('Gagal menjalankan perintah: {error}', {
            'error': error,
          }),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _running = false);
        _inputFocus.requestFocus();
      }
    }

    if (!refreshProject || !mounted) {
      return;
    }

    // Perintah shell bisa mengubah file yang sedang terbuka. Muat ulang tab
    // lokal yang isinya benar-benar berubah supaya posisi kursor dan undo
    // tidak ikut tereset saat perintah tidak menyentuh file tersebut.
    for (final doc in session.documents) {
      if (doc.remote != null) {
        continue;
      }
      final file = File(doc.path);
      if (!file.existsSync()) {
        continue;
      }
      try {
        final text = await file.readAsString();
        if (text == doc.controller.text) {
          continue;
        }
      } catch (_) {
        continue;
      }
      await session.reloadFromDisk(doc.path);
    }
    if (!mounted) {
      return;
    }
    unawaited(context.read<WorkspaceService>().refresh());
  }

  void _stopCommand() {
    if (_service.stop()) {
      _appendText('^C\n');
    }
  }

  void _clearTerminal() {
    _terminal.clear();
    setState(() {});
    _inputFocus.requestFocus();
  }

  Future<void> _copyAll() async {
    final text = _terminal.plainText;
    if (text.trim().isEmpty) {
      _showSnack(context.tr('Belum ada output untuk disalin.'));
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      _showSnack(context.tr('Output disalin.'));
    }
  }

  Future<void> _showHistorySheet() async {
    if (_history.isEmpty) {
      _showSnack(context.tr('Belum ada riwayat perintah.'));
      return;
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final entries = _history.entries.reversed.toList();
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    const Icon(Icons.history),
                    const SizedBox(width: 10),
                    Text(
                      sheetContext.tr('Riwayat perintah'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.6,
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final command = entries[index];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.chevron_right, size: 18),
                        title: Text(
                          command,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12.5,
                          ),
                        ),
                        onTap: () => Navigator.of(sheetContext).pop(command),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (selected != null && mounted) {
      _setInput(selected);
    }
  }

  void _showSnack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _handleMenuAction(String value) {
    if (value == 'copy') {
      _copyAll();
    } else if (value == 'clear') {
      _clearTerminal();
    } else if (value == 'history') {
      _showHistorySheet();
    } else if (value == 'root') {
      setState(() {
        _previousCwd = _cwd;
        _cwd = _rootPath;
      });
    } else if (value == 'shortcuts') {
      _showShortcuts();
    }
  }

  Widget _buildMenuButton({double? iconSize}) {
    return PopupMenuButton<String>(
      onSelected: _handleMenuAction,
      iconSize: iconSize,
      itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'copy',
          child: Text(menuContext.tr('Salin semua output')),
        ),
        PopupMenuItem<String>(
          value: 'clear',
          child: Text(menuContext.tr('Bersihkan layar')),
        ),
        PopupMenuItem<String>(
          value: 'history',
          child: Text(menuContext.tr('Riwayat perintah')),
        ),
        PopupMenuItem<String>(
          value: 'root',
          child: Text(menuContext.tr('Kembali ke akar proyek')),
        ),
        PopupMenuItem<String>(
          value: 'shortcuts',
          child: Text(menuContext.tr('Pintasan keyboard')),
        ),
      ],
    );
  }

  Widget _buildBody() {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowUp): _historyPrevious,
        const SingleActivator(LogicalKeyboardKey.arrowDown): _historyNext,
        const SingleActivator(LogicalKeyboardKey.tab): () {
          _completeInput();
        },
        const SingleActivator(LogicalKeyboardKey.keyC, control: true):
            _handleInterrupt,
        const SingleActivator(LogicalKeyboardKey.keyL, control: true):
            _clearTerminal,
        const SingleActivator(LogicalKeyboardKey.keyU, control: true):
            _clearInputLine,
      },
      child: Column(
        children: [
          Expanded(child: _buildTerminal()),
          if (_running) const LinearProgressIndicator(minHeight: 2),
          _buildInputBar(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Container(
        color: _terminalBackground,
        child: Column(
          children: [
            _buildEmbeddedHeader(),
            const Divider(height: 1, color: Color(0xFF2A323D)),
            Expanded(child: _buildBody()),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: _terminalBackground,
      appBar: AppBar(
        backgroundColor: _barBackground,
        foregroundColor: _terminalForeground,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.tr('Terminal lokal')),
            Text(
              '${widget.projectName} · ${terminalDisplayPath(_rootPath, _cwd)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: Color(0xFF9AA4B2),
              ),
            ),
          ],
        ),
        actions: [
          if (_running)
            IconButton(
              tooltip: context.tr('Hentikan perintah'),
              onPressed: _stopCommand,
              icon: const Icon(Icons.stop_circle_outlined),
            ),
          _buildMenuButton(),
        ],
      ),
      body: SafeArea(top: false, child: _buildBody()),
    );
  }

  Widget _buildEmbeddedHeader() {
    return Container(
      height: 36,
      color: _barBackground,
      padding: const EdgeInsets.only(left: 10, right: 2),
      child: Row(
        children: [
          const Icon(Icons.terminal, size: 15, color: Color(0xFF29B8DB)),
          const SizedBox(width: 6),
          Text(
            context.tr('Terminal'),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _terminalForeground,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              terminalDisplayPath(_rootPath, _cwd),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: Color(0xFF9AA4B2),
              ),
            ),
          ),
          if (_running)
            IconButton(
              tooltip: context.tr('Hentikan perintah'),
              visualDensity: VisualDensity.compact,
              iconSize: 17,
              onPressed: _stopCommand,
              icon: const Icon(Icons.stop_circle_outlined),
            ),
          _buildMenuButton(iconSize: 18),
          if (widget.onClose != null)
            IconButton(
              tooltip: context.tr('Kembali ke preview'),
              visualDensity: VisualDensity.compact,
              iconSize: 17,
              onPressed: widget.onClose,
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }

  Widget _buildTerminal() {
    final count = _terminal.lineCount;
    return GestureDetector(
      onTap: () => _inputFocus.requestFocus(),
      child: Container(
        color: _terminalBackground,
        child: ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
          itemCount: count,
          itemBuilder: (context, index) {
            final runs = _terminal.runsFor(index);
            if (runs.isEmpty) {
              return const Text(
                ' ',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  height: 1.35,
                ),
              );
            }
            return Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  for (final run in runs)
                    TextSpan(
                      text: run.text,
                      style: _styleFor(run.style),
                    ),
                ],
              ),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                height: 1.35,
                color: _terminalForeground,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return Material(
      color: _barBackground,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 4, 8),
        child: Row(
          children: [
            const Text(
              r'$',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 14,
                color: Color(0xFF23D18B),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _input,
                focusNode: _inputFocus,
                readOnly: _running,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  color: _terminalForeground,
                ),
                textInputAction: TextInputAction.send,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: _onInputChanged,
                onSubmitted: (_) {
                  if (!_running) {
                    _submit();
                  }
                },
                decoration: InputDecoration(
                  isDense: true,
                  hintText: _running
                      ? context.tr('Menjalankan…')
                      : context.tr('Ketik perintah lalu Enter…'),
                  hintStyle: const TextStyle(color: Color(0xFF7A8494)),
                  filled: true,
                  fillColor: const Color(0xFF0B0E13),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFF3A4250)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFF3A4250)),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: context.tr('Riwayat perintah'),
              onPressed: _running ? null : _showHistorySheet,
              icon: const Icon(Icons.history, size: 20),
            ),
            IconButton(
              tooltip: _running
                  ? context.tr('Hentikan perintah')
                  : context.tr('Jalankan perintah'),
              onPressed: _running ? _stopCommand : _submit,
              icon: Icon(_running ? Icons.stop_circle : Icons.send),
            ),
          ],
        ),
      ),
    );
  }

  Color _colorFor(AnsiColor color) {
    if (!color.isRgb) {
      final value = color.value;
      if (value >= 0 && value < _palette.length) {
        return _palette[value];
      }
      if (value >= 16 && value <= 231) {
        final cube = value - 16;
        int level(int component) {
          if (component == 0) {
            return 0;
          }
          return 55 + component * 40;
        }

        return Color.fromARGB(
          255,
          level(cube ~/ 36),
          level((cube % 36) ~/ 6),
          level(cube % 6),
        );
      }
      if (value >= 232 && value <= 255) {
        final gray = 8 + (value - 232) * 10;
        return Color.fromARGB(255, gray, gray, gray);
      }
      return _terminalForeground;
    }
    final rgb = color.value;
    return Color.fromARGB(
      255,
      (rgb >> 16) & 0xff,
      (rgb >> 8) & 0xff,
      rgb & 0xff,
    );
  }

  TextStyle _styleFor(AnsiStyle style) {
    var foreground = _colorFor(style.foreground ?? AnsiColor.index(7));
    var background =
        style.background == null ? null : _colorFor(style.background!);
    if (style.inverse) {
      final previousForeground = foreground;
      foreground = background ?? _terminalBackground;
      background = previousForeground;
    }
    return TextStyle(
      color: foreground,
      backgroundColor: background,
      fontWeight: style.bold ? FontWeight.w600 : FontWeight.normal,
      fontStyle: style.italic ? FontStyle.italic : FontStyle.normal,
      decoration: style.underline ? TextDecoration.underline : null,
      decorationColor: foreground,
    );
  }
}
