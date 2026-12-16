import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/ansi_terminal.dart';
import '../core/i18n.dart';
import '../core/ssh_profile.dart';
import '../services/remote_edit_service.dart';
import '../services/ssh_service.dart';
import '../widgets/sftp_browser.dart';

/// Sesi SSH interaktif dengan tab Terminal dan SFTP.
class SshSessionScreen extends StatefulWidget {
  const SshSessionScreen({
    super.key,
    required this.profileId,
    required this.projectRoot,
    required this.projectName,
  });

  final String profileId;
  final String projectRoot;
  final String projectName;

  @override
  State<SshSessionScreen> createState() => _SshSessionScreenState();
}

class _SshSessionScreenState extends State<SshSessionScreen> {
  static const Color _terminalBackground = Color(0xFF0E1116);
  static const Color _terminalForeground = Color(0xFFE6E6E6);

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

  final AnsiTerminal _terminal = AnsiTerminal();
  final ScrollController _scroll = ScrollController();
  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();

  RemoteEditService? _remoteEdit;
  SshProfile? _profile;
  SSHClient? _client;
  SftpClient? _sftp;
  SSHSession? _shell;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  Timer? _repaintTimer;

  bool _connecting = false;
  bool _connected = false;
  bool _stickToBottom = true;
  bool _hostKeyRejected = false;
  String? _error;
  bool _shellEnded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _remoteEdit = context.read<RemoteEditService>();
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_handleScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _connect();
      }
    });
  }

  @override
  void dispose() {
    _repaintTimer?.cancel();
    _stdoutSub?.cancel();
    _stderrSub?.cancel();
    _shell?.close();
    // Koneksi SSH tidak ditutup di sini: RemoteEditService menyimpannya supaya
    // file remote yang masih terbuka di editor bisa disimpan lagi.
    _scroll.dispose();
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scroll.hasClients) {
      return;
    }
    final position = _scroll.position;
    _stickToBottom = position.pixels >= position.maxScrollExtent - 48;
  }

  void _appendText(String text) {
    if (text.isEmpty) {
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

  Future<void> _connect() async {
    if (_connecting) {
      return;
    }
    final service = context.read<SshService>();
    final profile = service.profileById(widget.profileId);
    if (profile == null) {
      setState(() {
        _connecting = false;
        _error = context.tr('Koneksi SSH tidak ditemukan.');
      });
      return;
    }

    final remoteEdit = _remoteEdit;
    if (remoteEdit == null) {
      return;
    }
    setState(() {
      _connecting = true;
      _connected = false;
      _error = null;
      _hostKeyRejected = false;
      _profile = profile;
      _shellEnded = false;
    });
    _teardown();

    // Pakai koneksi yang masih hidup dari sesi/editor sebelumnya supaya tidak
    // perlu autentikasi dan verifikasi fingerprint lagi.
    final live = remoteEdit.connectionFor(profile.id);
    if (live != null) {
      try {
        var sftp = live.sftp;
        try {
          await sftp.absolute('.');
        } catch (_) {
          sftp = await live.client.sftp();
          remoteEdit.adopt(profile, live.client, sftp);
        }
        await _startShell(live.client);
        await service.touchProfile(profile.id);
        if (!mounted) {
          return;
        }
        setState(() {
          _client = live.client;
          _sftp = sftp;
          _connecting = false;
          _connected = true;
          _profile = service.profileById(profile.id) ?? profile;
        });
        return;
      } catch (_) {
        remoteEdit.closeConnection(profile.id);
      }
    }

    var password = profile.password;
    if (profile.authMethod == SshAuthMethod.password && password.isEmpty) {
      final entered = await _askPassword(profile);
      if (entered == null) {
        if (mounted) {
          setState(() {
            _connecting = false;
            _error = context.tr('Koneksi dibatalkan.');
          });
        }
        return;
      }
      password = entered.$1;
      if (!mounted) {
        return;
      }
      if (entered.$2) {
        await service.saveProfile(
          profile.copyWith(password: password, rememberPassword: true),
        );
        _profile = service.profileById(profile.id) ?? profile;
      }
    }

    final identities = <SSHKeyPair>[];
    if (profile.authMethod == SshAuthMethod.privateKey) {
      if (profile.privateKey.trim().isEmpty) {
        setState(() {
          _connecting = false;
          _error = context.tr('Kunci privat belum diisi untuk koneksi ini.');
        });
        return;
      }
      try {
        identities.addAll(
          SSHKeyPair.fromPem(
            profile.privateKey,
            profile.passphrase.trim().isEmpty ? null : profile.passphrase,
          ),
        );
      } catch (error) {
        setState(() {
          _connecting = false;
          _error = context.tr('Kunci privat tidak bisa dibaca: {error}', {
            'error': error,
          });
        });
        return;
      }
    }

    try {
      final socket = await SSHSocket.connect(
        profile.host,
        profile.port,
        timeout: const Duration(seconds: 20),
      );
      final client = SSHClient(
        socket,
        username: profile.username,
        identities: identities.isEmpty ? null : identities,
        onPasswordRequest:
            profile.authMethod == SshAuthMethod.password && password.isNotEmpty
                ? () => password
                : null,
        onUserInfoRequest: (request) async {
          if (profile.authMethod != SshAuthMethod.password) {
            return null;
          }
          return <String>[
            for (final prompt in request.prompts)
              prompt.echo ? profile.username : password,
          ];
        },
        onVerifyHostKey: _verifyHostKey,
      );
      _client = client;
      await client.authenticated.timeout(const Duration(seconds: 30));
      final sftp = await client.sftp();
      _sftp = sftp;
      remoteEdit.adopt(profile, client, sftp);
      await _startShell(client);

      await service.touchProfile(profile.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _connecting = false;
        _connected = true;
        _profile = service.profileById(profile.id) ?? profile;
      });
    } catch (error) {
      _teardown(closeConnection: true);
      if (!mounted) {
        return;
      }
      setState(() {
        _connecting = false;
        _connected = false;
        _error = _hostKeyRejected
            ? context.tr('Kunci host ditolak. Koneksi dibatalkan.')
            : context.tr('Gagal terhubung: {error}', {'error': error});
      });
    }
  }

  Future<bool> _verifyHostKey(String type, Uint8List rawFingerprint) async {
    final profile = _profile;
    if (profile == null) {
      return false;
    }
    final fingerprint = utf8.decode(rawFingerprint, allowMalformed: true);
    final service = context.read<SshService>();
    final stored = service.fingerprintFor(profile.host, profile.port);
    if (stored == fingerprint) {
      return true;
    }
    if (!mounted) {
      return false;
    }

    final changed = stored != null;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          changed
              ? context.tr('Kunci host berubah!')
              : context.tr('Verifikasi kunci host'),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                changed
                    ? context.tr(
                        'Kunci host tidak sama dengan yang tersimpan. Bisa jadi '
                        'server dipasang ulang, atau koneksi sedang dicegat.',
                      )
                    : context.tr(
                        'Pertama kali terhubung ke server ini. Periksa '
                        'fingerprint di server sebelum mempercayainya.',
                      ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                <String>[
                  '${context.tr('Host')}: ${profile.host}:${profile.port}',
                  '${context.tr('Tipe kunci')}: $type',
                  '${context.tr('Fingerprint SHA256')}:',
                  fingerprint,
                  if (changed) ...<String>[
                    '',
                    '${context.tr('Tersimpan')}:',
                    stored,
                  ],
                ].join('\n'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.tr('Tolak')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              changed
                  ? context.tr('Tetap percayai')
                  : context.tr('Percayai & simpan'),
            ),
          ),
        ],
      ),
    );
    if (accepted == true) {
      await service.rememberHostKey(
        profile.host,
        profile.port,
        fingerprint,
      );
      return true;
    }
    _hostKeyRejected = true;
    return false;
  }

  Future<(String, bool)?> _askPassword(SshProfile profile) async {
    final controller = TextEditingController();
    var remember = profile.rememberPassword;
    var obscure = true;
    final result = await showDialog<(String, bool)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(context.tr('Kata sandi SSH')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                profile.target,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                obscureText: obscure,
                onSubmitted: (value) {
                  if (value.isNotEmpty) {
                    Navigator.of(dialogContext).pop((value, remember));
                  }
                },
                decoration: InputDecoration(
                  labelText: context.tr('Kata sandi'),
                  suffixIcon: IconButton(
                    onPressed: () {
                      setDialogState(() => obscure = !obscure);
                    },
                    icon: Icon(
                      obscure ? Icons.visibility : Icons.visibility_off,
                    ),
                  ),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: remember,
                onChanged: (value) {
                  setDialogState(() => remember = value ?? false);
                },
                title: Text(context.tr('Simpan kata sandi di perangkat')),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.tr('Batal')),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.isEmpty) {
                  return;
                }
                Navigator.of(dialogContext).pop((controller.text, remember));
              },
              child: Text(context.tr('Masuk')),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _startShell(SSHClient client) async {
    final shell = await client.shell(
      pty: const SSHPtyConfig(width: 100, height: 40),
    );
    if (!mounted) {
      shell.close();
      return;
    }
    _shell = shell;
    _stdoutSub = const Utf8Decoder(allowMalformed: true)
        .bind(shell.stdout)
        .listen(_appendText);
    _stderrSub = const Utf8Decoder(allowMalformed: true)
        .bind(shell.stderr)
        .listen(_appendText);
    shell.done.then((_) {
      if (!mounted || _shell != shell) {
        return;
      }
      setState(() {
        _shell = null;
        _shellEnded = true;
      });
      _appendText(
        '\r\n\x1b[33m[ ${context.tr('Sesi berakhir')} ]\x1b[0m\r\n',
      );
    }).catchError((Object _) {});
  }

  void _teardown({bool closeConnection = false}) {
    _stdoutSub?.cancel();
    _stderrSub?.cancel();
    _stdoutSub = null;
    _stderrSub = null;
    final shell = _shell;
    _shell = null;
    shell?.close();
    final client = _client;
    _client = null;
    _sftp = null;
    if (!closeConnection || client == null) {
      return;
    }
    final remoteEdit = _remoteEdit;
    if (remoteEdit != null &&
        remoteEdit.connectionFor(widget.profileId)?.client == client) {
      remoteEdit.closeConnection(widget.profileId);
    } else {
      client.close();
    }
  }

  Future<void> _disconnect() async {
    _teardown(closeConnection: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _connected = false;
      _shellEnded = false;
      _error = context.tr('Koneksi diputuskan.');
    });
  }

  void _sendText(String text) {
    final shell = _shell;
    if (shell == null || text.isEmpty) {
      return;
    }
    shell.write(Uint8List.fromList(utf8.encode(text)));
    if (_stickToBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    }
  }

  void _sendLine(String text) {
    _sendText('$text\n');
    _input.clear();
    _inputFocus.requestFocus();
  }

  Future<void> _copyAll() async {
    final text = _terminal.plainText;
    if (text.isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(context.tr('Output disalin ke clipboard.'))),
      );
  }

  Future<void> _forgetHostKey() async {
    final profile = _profile;
    if (profile == null) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('Lupakan kunci host?')),
        content: Text(
          context.tr(
            'Koneksi berikutnya ke {host} akan meminta verifikasi fingerprint '
            'lagi.',
            {'host': profile.target},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.tr('Lupakan')),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await context.read<SshService>().forgetHostKey(
          profile.host,
          profile.port,
        );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(context.tr('Kunci host dilupakan.')),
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

  Widget _buildTerminal() {
    final count = _terminal.lineCount;
    return Container(
      color: _terminalBackground,
      child: Column(
        children: [
          if (_shellEnded)
            Material(
              color: const Color(0xFF3A2E12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 16,
                      color: Color(0xFFF5D78E),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr(
                          'Sesi shell berakhir. Tab SFTP masih bisa dipakai.',
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFFF5D78E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              itemCount: count,
              itemBuilder: (context, index) {
                final runs = _terminal.runsFor(index);
                if (runs.isEmpty) {
                  return const Text(
                    ' ',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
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
                    fontSize: 11.5,
                    height: 1.35,
                    color: _terminalForeground,
                  ),
                );
              },
            ),
          ),
          _buildQuickKeys(),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildQuickKeys() {
    final enabled = _shell != null;
    Widget key(String label, String data) {
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: OutlinedButton(
          onPressed: enabled ? () => _sendText(data) : null,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 30),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: _terminalForeground,
            side: const BorderSide(color: Color(0xFF3A4250)),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
            ),
          ),
        ),
      );
    }

    return Container(
      color: const Color(0xFF151A21),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            key('Ctrl+C', '\x03'),
            key('Ctrl+D', '\x04'),
            key('Ctrl+L', '\x0c'),
            key('Tab', '\t'),
            key('Esc', '\x1b'),
            key('↑', '\x1b[A'),
            key('↓', '\x1b[B'),
            key('←', '\x1b[D'),
            key('→', '\x1b[C'),
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    final enabled = _shell != null;
    return Material(
      color: const Color(0xFF151A21),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                focusNode: _inputFocus,
                enabled: enabled,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  color: _terminalForeground,
                ),
                textInputAction: TextInputAction.send,
                onSubmitted: _sendLine,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: enabled
                      ? context.tr('Ketik perintah lalu Enter…')
                      : context.tr('Sesi shell sudah berakhir'),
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
              tooltip: context.tr('Kirim'),
              onPressed: enabled ? () => _sendLine(_input.text) : null,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectionState() {
    final theme = Theme.of(context);
    if (_connecting || (!_connected && _error == null)) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(context.tr('Menghubungkan…')),
            const SizedBox(height: 4),
            Text(
              _profile?.target ?? '',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off,
                size: 42,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.error),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _connect,
                icon: const Icon(Icons.refresh),
                label: Text(context.tr('Coba lagi')),
              ),
            ],
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                profile?.name ?? context.tr('SSH / SFTP'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (profile != null)
                Text(
                  profile.target,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                ),
            ],
          ),
          actions: [
            if (_connected)
              IconButton(
                tooltip: context.tr('Hubungkan ulang'),
                onPressed: _connect,
                icon: const Icon(Icons.refresh),
              ),
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'reconnect') {
                  _connect();
                } else if (value == 'clear') {
                  _terminal.clear();
                  setState(() {});
                } else if (value == 'copy') {
                  _copyAll();
                } else if (value == 'forget') {
                  _forgetHostKey();
                } else if (value == 'disconnect') {
                  _disconnect();
                }
              },
              itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                if (_connected || _error != null)
                  PopupMenuItem<String>(
                    value: 'reconnect',
                    child: Text(menuContext.tr('Hubungkan ulang')),
                  ),
                PopupMenuItem<String>(
                  value: 'copy',
                  child: Text(menuContext.tr('Salin semua output')),
                ),
                PopupMenuItem<String>(
                  value: 'clear',
                  child: Text(menuContext.tr('Bersihkan layar')),
                ),
                if (profile != null)
                  PopupMenuItem<String>(
                    value: 'forget',
                    child: Text(menuContext.tr('Lupakan kunci host')),
                  ),
                if (_connected) ...[
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'disconnect',
                    child: Text(menuContext.tr('Putuskan')),
                  ),
                ],
              ],
            ),
          ],
        ),
        body: !_connected
            ? _buildConnectionState()
            : Column(
                children: [
                  const TabBar(
                    tabs: <Widget>[
                      Tab(icon: Icon(Icons.terminal), text: 'Terminal'),
                      Tab(icon: Icon(Icons.folder_open), text: 'SFTP'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: <Widget>[
                        _buildTerminal(),
                        if (_sftp != null && _profile != null)
                          SftpBrowser(
                            sftp: _sftp!,
                            profile: _profile!,
                            projectRoot: widget.projectRoot,
                            projectName: widget.projectName,
                          )
                        else
                          const Center(child: CircularProgressIndicator()),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
