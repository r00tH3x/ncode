import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/dev_server.dart';
import '../core/dev_server_config.dart';
import '../core/i18n.dart';
import '../core/node_runtime.dart';
import '../services/dev_server_service.dart';

class DevServerScreen extends StatefulWidget {
  const DevServerScreen({
    super.key,
    required this.workspaceId,
    required this.projectName,
    required this.projectRoot,
  });

  final String workspaceId;
  final String projectName;
  final String projectRoot;

  @override
  State<DevServerScreen> createState() => _DevServerScreenState();
}

class _DevServerScreenState extends State<DevServerScreen> {
  late DevServerProjectProfiles _project;
  late DevServerProfile _draft;
  late String _portText;
  bool _dirty = false;
  bool _saving = false;
  bool _canLeave = false;
  bool _obscurePassword = true;
  int _formGeneration = 0;

  @override
  void initState() {
    super.initState();
    _project =
        context.read<DevServerService>().projectProfiles(widget.workspaceId);
    if (_project.profiles.isEmpty) {
      _project = DevServerProjectProfiles.defaults();
    }
    _resetDraft();
  }

  void _resetDraft() {
    _draft = _project.activeProfile;
    _portText = '${_draft.config.port}';
    _formGeneration++;
    _dirty = false;
    _canLeave = false;
  }

  void _showSnack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _errorText(Object error) {
    if (error is DevServerException) {
      return context.tr(error.message, error.args);
    }
    return context.tr('Terjadi kesalahan: {error}', <String, Object?>{
      'error': error,
    });
  }

  bool _applyPort({bool announceError = true}) {
    final parsed = int.tryParse(_portText.trim());
    if (parsed == null || parsed < 1 || parsed > 65535) {
      if (announceError) {
        _showSnack(context.tr('Port harus berupa angka 1-65535'));
      }
      return false;
    }
    if (parsed != _draft.config.port) {
      _draft = _draft.copyWith(
        config: _draft.config.copyWith(port: parsed),
      );
    }
    return true;
  }

  void _markConfigChanged(DevServerConfig config) {
    setState(() {
      _draft = _draft.copyWith(config: config);
      _dirty = true;
      _canLeave = false;
    });
  }

  void _onPortChanged(String value) {
    setState(() {
      _portText = value;
      _dirty = true;
      _canLeave = false;
    });
  }

  void _addProxyRule() {
    final proxies = <DevServerProxyRule>[
      ..._draft.config.proxies,
      DevServerProxyRule(
        id: 'proxy-${DateTime.now().microsecondsSinceEpoch}',
        prefix: '/api',
        target: '',
      ),
    ];
    _markConfigChanged(_draft.config.copyWith(proxies: proxies));
  }

  void _removeProxyRule(String id) {
    final proxies =
        _draft.config.proxies.where((rule) => rule.id != id).toList();
    _markConfigChanged(_draft.config.copyWith(proxies: proxies));
  }

  void _updateProxyRule(
    String id, {
    String? prefix,
    String? target,
    bool? stripPrefix,
  }) {
    final proxies = <DevServerProxyRule>[
      for (final rule in _draft.config.proxies)
        if (rule.id == id)
          rule.copyWith(
            prefix: prefix,
            target: target,
            stripPrefix: stripPrefix,
          )
        else
          rule,
    ];
    _markConfigChanged(_draft.config.copyWith(proxies: proxies));
  }

  Future<bool> _save({bool announce = true}) async {
    if (_saving) {
      return false;
    }
    if (!_applyPort()) {
      return false;
    }
    setState(() {
      _saving = true;
    });
    try {
      final updated = _project.upsert(_draft);
      setState(() {
        _project = updated;
        _dirty = false;
        _canLeave = false;
      });
      await context
          .read<DevServerService>()
          .saveProjectProfiles(widget.workspaceId, updated);
      if (!mounted) {
        return false;
      }
      setState(() {
        _saving = false;
      });
      if (announce) {
        _showSnack(context.tr('Profil server disimpan'));
      }
      return true;
    } catch (error) {
      if (!mounted) {
        return false;
      }
      setState(() {
        _saving = false;
      });
      _showSnack(
        context.tr('Gagal menyimpan profil: {error}', <String, Object?>{
          'error': error,
        }),
      );
      return false;
    }
  }

  Future<bool> _saveIfDirty() async {
    if (!_dirty) {
      return true;
    }
    return _save(announce: false);
  }

  Future<void> _start(DevServerService service) async {
    if (service.isStarting || _saving) {
      return;
    }
    if (!_applyPort()) {
      return;
    }
    final config = _draft.config.copyWith(
      proxies: <DevServerProxyRule>[
        for (final rule in _draft.config.proxies)
          if (rule.prefix.trim().isNotEmpty || rule.target.trim().isNotEmpty)
            rule,
      ],
    );
    if (config.exposesToNetwork) {
      final confirmed = await _confirmExpose(config);
      if (!confirmed || !mounted) {
        return;
      }
    }
    final saved = await _save(announce: false);
    if (!saved || !mounted) {
      return;
    }
    final startProfile = _draft.copyWith(config: config);
    try {
      await service.start(
        workspaceId: widget.workspaceId,
        projectName: widget.projectName,
        projectRoot: widget.projectRoot,
        profile: startProfile,
      );
      if (mounted) {
        _showSnack(context.tr('Dev server berjalan'));
      }
    } catch (error) {
      if (mounted) {
        _showSnack(_errorText(error));
      }
    }
  }

  Future<void> _exposeToLan(DevServerService service) async {
    if (service.isStarting || _saving) {
      return;
    }
    setState(() {
      _draft = _draft.copyWith(
        config: _draft.config.copyWith(bindMode: DevServerBindMode.lan),
      );
      _dirty = true;
      _canLeave = false;
    });
    await _start(service);
  }

  Future<void> _stop(DevServerService service) async {
    try {
      await service.stop();
      if (mounted) {
        _showSnack(context.tr('Dev server dihentikan'));
      }
    } catch (error) {
      if (mounted) {
        _showSnack(_errorText(error));
      }
    }
  }

  Future<bool> _confirmExpose(DevServerConfig config) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          dialogContext.tr('Buka server ke jaringan?'),
        ),
        content: Text(
          config.runsNode
              ? dialogContext.tr(
                  'Perangkat lain di jaringan yang sama bisa mengakses server '
                  'Node.js lewat alamat yang ditampilkan. Pastikan aplikasi '
                  'Node Anda memakai process.env.HOST dan tidak membuka data '
                  'sensitif.',
                )
              : dialogContext.tr(
                  'Perangkat lain di jaringan yang sama bisa mengakses server '
                  'ini lewat alamat yang ditampilkan. Aktifkan Basic auth '
                  'kalau tidak ingin sembarang orang bisa membuka file '
                  'proyek.',
                ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Tetap mulai')),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) {
      return true;
    }
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Buang perubahan profil?')),
        content: Text(
          dialogContext.tr(
            'Perubahan konfigurasi server yang belum disimpan akan hilang.',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.tr('Buang perubahan')),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _confirmLeave() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Simpan perubahan server?')),
        content: Text(
          dialogContext.tr(
            'Perubahan konfigurasi server belum disimpan ke profil.',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(dialogContext.tr('Batal')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('discard'),
            child: Text(dialogContext.tr('Buang perubahan')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('save'),
            child: Text(dialogContext.tr('Simpan')),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) {
      return;
    }
    if (choice == 'save') {
      final saved = await _save(announce: false);
      if (!saved || !mounted) {
        return;
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _dirty = false;
      _canLeave = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).pop();
      }
    });
  }

  Future<String?> _promptText({
    required String title,
    required String initial,
  }) async {
    return showDialog<String>(
      context: context,
      builder: (_) => _TextPromptDialog(title: title, initial: initial),
    );
  }

  Future<void> _changeProfile(String? id) async {
    if (id == null || id == _project.activeProfileId) {
      return;
    }
    if (!await _confirmDiscard() || !mounted) {
      return;
    }
    final updated = _project.withActive(id);
    setState(() {
      _project = updated;
      _resetDraft();
    });
    await context
        .read<DevServerService>()
        .saveProjectProfiles(widget.workspaceId, updated);
  }

  Future<void> _addProfile() async {
    if (!await _saveIfDirty() || !mounted) {
      return;
    }
    final name = await _promptText(
      title: context.tr('Profil server baru'),
      initial: context.tr('Profil {n}', <String, Object?>{
        'n': _project.profiles.length + 1,
      }),
    );
    if (name == null || !mounted) {
      return;
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final id = newDevServerProfileId();
    final profile = DevServerProfile(
      id: id,
      name: trimmed,
      config: _draft.config,
    );
    final updated = _project.upsert(profile).withActive(id);
    setState(() {
      _project = updated;
      _resetDraft();
    });
    await context
        .read<DevServerService>()
        .saveProjectProfiles(widget.workspaceId, updated);
  }

  Future<void> _duplicateProfile() async {
    if (!await _saveIfDirty() || !mounted) {
      return;
    }
    final name = await _promptText(
      title: context.tr('Duplikat profil'),
      initial: context.tr('{name} (salinan)', <String, Object?>{
        'name': _draft.name,
      }),
    );
    if (name == null || !mounted) {
      return;
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final id = newDevServerProfileId();
    final profile = DevServerProfile(
      id: id,
      name: trimmed,
      config: _draft.config,
    );
    final updated = _project.upsert(profile).withActive(id);
    setState(() {
      _project = updated;
      _resetDraft();
    });
    await context
        .read<DevServerService>()
        .saveProjectProfiles(widget.workspaceId, updated);
  }

  Future<void> _renameProfile() async {
    final name = await _promptText(
      title: context.tr('Ganti nama profil'),
      initial: _draft.name,
    );
    if (name == null || !mounted) {
      return;
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == _draft.name) {
      return;
    }
    final renamed = _draft.copyWith(name: trimmed);
    final updated = _project.upsert(renamed);
    setState(() {
      _draft = renamed;
      _project = updated;
    });
    await context
        .read<DevServerService>()
        .saveProjectProfiles(widget.workspaceId, updated);
  }

  Future<void> _deleteProfile() async {
    if (_project.profiles.length <= 1) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Hapus profil "{name}"?', {
          'name': _draft.name,
        })),
        content: Text(
          dialogContext.tr(
            'Konfigurasi profil ini akan dihapus dari proyek.',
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
    if (confirmed != true || !mounted) {
      return;
    }
    final updated = _project.remove(_draft.id);
    setState(() {
      _project = updated;
      _resetDraft();
    });
    await context
        .read<DevServerService>()
        .saveProjectProfiles(widget.workspaceId, updated);
  }

  Future<void> _copyText(
    BuildContext messengerContext,
    String text,
    String message,
  ) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(messengerContext).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openBrowser(DevServerService service) async {
    final url = service.localOrigin;
    if (url == null) {
      return;
    }
    final config = service.runningConfig;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ServerBrowserScreen(
          url: url,
          title: widget.projectName,
          username: config?.username ?? '',
          password: config?.password ?? '',
        ),
      ),
    );
  }

  void _showLogDetail(DevServerLogEntry entry) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${entry.method} ${entry.target}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _detailRow(
                    sheetContext,
                    sheetContext.tr('Waktu'),
                    entry.timestamp.toLocal().toString(),
                  ),
                  _detailRow(
                    sheetContext,
                    sheetContext.tr('Status'),
                    '${entry.statusCode}',
                  ),
                  _detailRow(
                    sheetContext,
                    sheetContext.tr('Durasi'),
                    '${entry.durationMs} ms',
                  ),
                  _detailRow(
                    sheetContext,
                    sheetContext.tr('Ukuran'),
                    _formatBytes(entry.bytesSent),
                  ),
                  _detailRow(
                    sheetContext,
                    sheetContext.tr('Remote'),
                    entry.remoteAddress,
                  ),
                  if (entry.userAgent != null && entry.userAgent!.isNotEmpty)
                    _detailRow(
                      sheetContext,
                      'User-Agent',
                      entry.userAgent!,
                    ),
                  if (entry.proxiedTo != null)
                    _detailRow(
                      sheetContext,
                      sheetContext.tr('Proxy'),
                      entry.proxiedTo!,
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: entry.toCopyText()),
                            );
                            if (sheetContext.mounted) {
                              Navigator.of(sheetContext).pop();
                            }
                            _showSnack(context.tr('Log disalin'));
                          },
                          icon: const Icon(Icons.copy_all_outlined),
                          label: Text(sheetContext.tr('Salin log')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: entry.target),
                            );
                            if (sheetContext.mounted) {
                              Navigator.of(sheetContext).pop();
                            }
                            _showSnack(context.tr('URL disalin'));
                          },
                          icon: const Icon(Icons.link),
                          label: Text(sheetContext.tr('Salin URL')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 86,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<DevServerService>();
    return PopScope<void>(
      canPop: _canLeave || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_confirmLeave());
        }
      },
      child: DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text(context.tr('Dev server')),
            actions: <Widget>[
              IconButton(
                tooltip: context.tr('Simpan profil'),
                onPressed: _dirty && !_saving ? () => unawaited(_save()) : null,
                icon: Icon(_dirty ? Icons.save : Icons.save_outlined),
              ),
            ],
            bottom: TabBar(
              tabs: <Widget>[
                Tab(
                  icon: const Icon(Icons.dns_outlined),
                  text: context.tr('Server'),
                ),
                Tab(
                  icon: service.logRuntime == DevServerRuntime.node
                      ? const Icon(Icons.terminal_outlined)
                      : const Icon(Icons.receipt_long_outlined),
                  text: context.tr('Log ({count})', <String, Object?>{
                    'count': service.logRuntime == DevServerRuntime.node
                        ? service.nodeLogs.length
                        : service.logs.length,
                  }),
                ),
              ],
            ),
          ),
          floatingActionButton: _buildFab(context, service),
          body: TabBarView(
            children: <Widget>[
              _buildConfigTab(context, service),
              _buildLogsTab(context, service),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFab(BuildContext context, DevServerService service) {
    final scheme = Theme.of(context).colorScheme;
    final runningHere =
        service.isRunning && service.runningWorkspaceId == widget.workspaceId;
    final busy = _saving || service.isStarting;
    if (runningHere) {
      return FloatingActionButton.extended(
        onPressed: busy ? null : () => unawaited(_stop(service)),
        backgroundColor: scheme.errorContainer,
        foregroundColor: scheme.onErrorContainer,
        icon: const Icon(Icons.stop_circle_outlined),
        label: Text(context.tr('Hentikan')),
      );
    }
    return FloatingActionButton.extended(
      onPressed: busy ? null : () => unawaited(_start(service)),
      icon: service.isStarting
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.play_arrow_rounded),
      label: Text(
        service.isStarting
            ? context.tr('Memulai...')
            : context.tr('Mulai server'),
      ),
    );
  }

  Widget _buildConfigTab(BuildContext context, DevServerService service) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: <Widget>[
        _buildStatusCard(context, service),
        const SizedBox(height: 16),
        _buildProfileSelector(context),
        const SizedBox(height: 18),
        _sectionTitle(context, 'Konfigurasi server'),
        _buildConfigFields(context),
        if (_draft.config.runsNode) ...<Widget>[
          const SizedBox(height: 18),
          _buildNodeNotice(context),
        ] else ...<Widget>[
          const SizedBox(height: 18),
          _sectionTitle(context, 'Reverse proxy'),
          Text(
            context.tr(
              'Teruskan prefix path tertentu ke backend lain, misalnya /api ke '
              'server Express di port 3000. Upgrade WebSocket (ws/wss) juga '
              'ikut diteruskan.',
            ),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          ..._buildProxyRules(context),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _addProxyRule,
            icon: const Icon(Icons.add),
            label: Text(context.tr('Tambah aturan proxy')),
          ),
          const SizedBox(height: 18),
          _sectionTitle(context, 'HTTPS lokal (opsional)'),
          Text(
            context.tr(
              'Isi path sertifikat dan kunci privat PEM (relatif terhadap folder '
              'proyek) untuk melayani HTTPS. Biarkan kosong untuk HTTP biasa.',
            ),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              'Browser dalam aplikasi bisa menolak sertifikat self-signed; '
              'gunakan browser eksternal untuk sertifikat seperti itu.',
            ),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          const SizedBox(height: 18),
          _sectionTitle(context, 'HTTPS lokal (opsional)'),
          Text(
            context.tr(
              'Isi path sertifikat dan kunci privat PEM (relatif terhadap '
              'folder proyek) untuk melayani HTTPS. Biarkan kosong untuk '
              'HTTP biasa.',
            ),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              'Browser dalam aplikasi bisa menolak sertifikat self-signed; '
              'gunakan browser eksternal untuk sertifikat seperti itu.',
            ),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          _buildTlsFields(context),
        ],
      ],
    );
  }

  Widget _buildStatusCard(BuildContext context, DevServerService service) {
    final scheme = Theme.of(context).colorScheme;
    final runningHere =
        service.isRunning && service.runningWorkspaceId == widget.workspaceId;
    final runningOther = service.isRunning && !runningHere;
    final title = runningHere
        ? context.tr('Server berjalan')
        : runningOther
            ? context.tr('Server proyek lain sedang berjalan')
            : context.tr('Server berhenti');
    final subtitle = runningHere
        ? '${service.runningProfileName ?? _draft.name} · ${widget.projectName}'
        : runningOther
            ? context.tr(
                '{project} ({profile}) sedang aktif. Tekan Mulai server untuk '
                'menghentikannya dan menjalankan profil ini.',
                <String, Object?>{
                  'project': service.runningProjectName ?? '-',
                  'profile': service.runningProfileName ?? '-',
                },
              )
            : context.tr('Atur profil lalu tekan Mulai server.');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: runningHere ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                runningHere
                    ? Icons.circle
                    : runningOther
                        ? Icons.circle_outlined
                        : Icons.power_settings_new,
                size: runningHere ? 12 : 18,
                color: runningHere
                    ? const Color(0xFF2E7D32)
                    : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (runningHere)
                _schemeBadge(
                  context,
                  service.runningRuntime == DevServerRuntime.node
                      ? 'NODE'
                      : service.isSecure
                          ? 'HTTPS'
                          : 'HTTP',
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (!service.isRunning &&
              service.logRuntime == DevServerRuntime.node &&
              service.lastNodeExitMessage != null) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.error_outline,
                    size: 16,
                    color: scheme.onErrorContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr(
                        service.lastNodeExitMessage!,
                        service.lastNodeExitArgs,
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (service.isStarting) ...<Widget>[
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
          ],
          if (runningHere) ...<Widget>[
            const SizedBox(height: 10),
            for (final origin in service.origins)
              Row(
                children: <Widget>[
                  Expanded(
                    child: SelectableText(
                      origin,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Salin URL'),
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: () => unawaited(
                      _copyText(
                        context,
                        origin,
                        context.tr('URL disalin'),
                      ),
                    ),
                    icon: const Icon(Icons.copy_outlined),
                  ),
                ],
              ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  service.exposesToNetwork
                      ? Icons.wifi_tethering
                      : Icons.phonelink_lock_outlined,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    service.exposesToNetwork
                        ? (service.origins.length > 1
                            ? context.tr(
                                'Bisa dibuka dari perangkat lain di jaringan '
                                'yang sama lewat URL IP di atas.',
                              )
                            : context.tr(
                                'Tidak ada IP jaringan lokal yang terdeteksi. '
                                'Pastikan Wi-Fi/LAN aktif lalu mulai ulang.',
                              ))
                        : context.tr(
                            'Hanya bisa dibuka di perangkat ini. Untuk '
                            'perangkat lain, ubah Alamat bind ke Jaringan '
                            'lokal (0.0.0.0) atau tekan tombol di bawah.',
                          ),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.tonalIcon(
                  onPressed: () => unawaited(_openBrowser(service)),
                  icon: const Icon(Icons.open_in_browser),
                  label: Text(context.tr('Buka di browser')),
                ),
                OutlinedButton.icon(
                  onPressed: service.origins.isEmpty
                      ? null
                      : () => unawaited(
                            _copyText(
                              context,
                              service.origins.join('\n'),
                              context.tr('Semua URL disalin'),
                            ),
                          ),
                  icon: const Icon(Icons.link),
                  label: Text(context.tr('Salin semua URL')),
                ),
                if (!service.exposesToNetwork)
                  OutlinedButton.icon(
                    onPressed: (_saving || service.isStarting)
                        ? null
                        : () => unawaited(_exposeToLan(service)),
                    icon: const Icon(Icons.wifi_tethering),
                    label: Text(context.tr('Buka ke jaringan lokal')),
                  ),
                OutlinedButton.icon(
                  onPressed: (_saving || service.isStarting)
                      ? null
                      : () => unawaited(_start(service)),
                  icon: const Icon(Icons.restart_alt),
                  label: Text(context.tr('Mulai ulang')),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _schemeBadge(BuildContext context, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: scheme.onPrimaryContainer,
        ),
      ),
    );
  }

  Widget _buildProfileSelector(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: DropdownButtonFormField<String>(
            key: ValueKey<String>(
              'profile-select-$_formGeneration-${_project.activeProfileId}',
            ),
            value: _project.activeProfileId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: context.tr('Profil server'),
              border: const OutlineInputBorder(),
            ),
            items: <DropdownMenuItem<String>>[
              for (final profile in _project.profiles)
                DropdownMenuItem<String>(
                  value: profile.id,
                  child: Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) => unawaited(_changeProfile(value)),
          ),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<_ProfileAction>(
          tooltip: context.tr('Aksi profil'),
          icon: const Icon(Icons.more_vert),
          onSelected: (action) {
            switch (action) {
              case _ProfileAction.add:
                unawaited(_addProfile());
              case _ProfileAction.duplicate:
                unawaited(_duplicateProfile());
              case _ProfileAction.rename:
                unawaited(_renameProfile());
              case _ProfileAction.delete:
                unawaited(_deleteProfile());
            }
          },
          itemBuilder: (menuContext) => <PopupMenuEntry<_ProfileAction>>[
            PopupMenuItem<_ProfileAction>(
              value: _ProfileAction.add,
              child: Text(menuContext.tr('Profil baru')),
            ),
            PopupMenuItem<_ProfileAction>(
              value: _ProfileAction.duplicate,
              child: Text(menuContext.tr('Duplikat profil')),
            ),
            PopupMenuItem<_ProfileAction>(
              value: _ProfileAction.rename,
              child: Text(menuContext.tr('Ganti nama profil')),
            ),
            PopupMenuItem<_ProfileAction>(
              value: _ProfileAction.delete,
              enabled: _project.profiles.length > 1,
              child: Text(menuContext.tr('Hapus profil')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: scheme.primary,
        ),
      ),
    );
  }

  Widget _buildConfigFields(BuildContext context) {
    final config = _draft.config;
    final gen = _formGeneration;
    return Column(
      key: ValueKey<String>('config-form-$gen'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DropdownButtonFormField<DevServerRuntime>(
          key: ValueKey<String>('runtime-$gen-${config.runtime.name}'),
          value: config.runtime,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: context.tr('Jenis server'),
            helperText: config.runsNode
                ? context.tr(
                    'Node.js {version} tertanam di Ncode tanpa Termux atau '
                    'aplikasi tambahan.',
                    <String, Object?>{'version': kEmbeddedNodeVersion},
                  )
                : context.tr(
                    'Server statis menyajikan file dan mendukung fallback '
                    'SPA, proxy HTTP/WebSocket, CORS, Basic auth, dan HTTPS.',
                  ),
            helperMaxLines: 3,
            border: const OutlineInputBorder(),
          ),
          items: <DropdownMenuItem<DevServerRuntime>>[
            DropdownMenuItem<DevServerRuntime>(
              value: DevServerRuntime.staticFiles,
              child: Text(context.tr('File statis (SPA)')),
            ),
            DropdownMenuItem<DevServerRuntime>(
              value: DevServerRuntime.node,
              child: Text(context.tr('Node.js tertanam')),
            ),
          ],
          onChanged: (value) {
            if (value == null) {
              return;
            }
            _markConfigChanged(config.copyWith(runtime: value));
          },
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: ValueKey<String>('port-$gen'),
          initialValue: _portText,
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
          ],
          decoration: InputDecoration(
            labelText: context.tr('Port'),
            helperText: context.tr('1-65535; port 8080 sering dipakai'),
            border: const OutlineInputBorder(),
          ),
          onChanged: _onPortChanged,
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: ValueKey<String>('root-$gen'),
          initialValue: config.root,
          decoration: InputDecoration(
            labelText: config.runsNode
                ? context.tr('Folder kerja (relatif proyek)')
                : context.tr('Folder root (relatif proyek)'),
            hintText: config.runsNode ? '. atau backend' : '. atau public',
            helperText: config.runsNode
                ? context.tr(
                    'Direktori kerja Node (cwd), mis. . atau backend',
                  )
                : context.tr('Folder yang di-serve, mis. . atau dist'),
            border: const OutlineInputBorder(),
          ),
          onChanged: (value) => _markConfigChanged(
            config.copyWith(root: value),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<DevServerBindMode>(
          key: ValueKey<String>(
            'bind-$gen-${config.bindMode.name}',
          ),
          value: config.bindMode,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: context.tr('Alamat bind'),
            helperText: config.bindMode == DevServerBindMode.lan
                ? context.tr(
                    'Perangkat lain di Wi-Fi yang sama bisa membuka URL IP '
                    'HP yang muncul di kartu status.',
                  )
                : config.bindMode == DevServerBindMode.custom
                    ? context.tr(
                        'Hanya alamat IP kustom ini yang di-bind. Pastikan '
                        'alamatnya milik perangkat ini.',
                      )
                    : context.tr(
                        'Lokal hanya bisa dibuka dari HP ini. Pilih Jaringan '
                        'lokal (0.0.0.0) agar perangkat lain di Wi-Fi yang '
                        'sama bisa membuka URL IP HP.',
                      ),
            helperMaxLines: 3,
            border: const OutlineInputBorder(),
          ),
          items: <DropdownMenuItem<DevServerBindMode>>[
            for (final mode in DevServerBindMode.values)
              DropdownMenuItem<DevServerBindMode>(
                value: mode,
                child: Text(_bindLabel(context, mode)),
              ),
          ],
          onChanged: (mode) {
            if (mode == null) {
              return;
            }
            _markConfigChanged(config.copyWith(bindMode: mode));
          },
        ),
        if (config.bindMode == DevServerBindMode.custom) ...<Widget>[
          const SizedBox(height: 12),
          TextFormField(
            key: ValueKey<String>('custom-host-$gen'),
            initialValue: config.customHost,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: context.tr('Alamat IP kustom'),
              hintText: '192.168.1.10',
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => _markConfigChanged(
              config.copyWith(customHost: value),
            ),
          ),
        ],
        if (config.runsNode) ...<Widget>[
          const SizedBox(height: 12),
          TextFormField(
            key: ValueKey<String>('node-entry-$gen'),
            initialValue: config.nodeEntry,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: context.tr('Entry Node (relatif folder kerja)'),
              hintText: 'server.js',
              helperText: context.tr(
                'File .js/.cjs/.mjs yang dijalankan, mis. server.js atau '
                'src/index.js',
              ),
              helperMaxLines: 2,
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => _markConfigChanged(
              config.copyWith(nodeEntry: value),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: ValueKey<String>('node-args-$gen'),
            initialValue: config.nodeArgs,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: context.tr('Argumen Node (opsional)'),
              hintText: '--mode dev',
              helperText: context.tr(
                'Argumen dipisah spasi; gunakan tanda kutip untuk nilai '
                'berspasi',
              ),
              helperMaxLines: 2,
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => _markConfigChanged(
              config.copyWith(nodeArgs: value),
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.healing_outlined),
            title: Text(
              context.tr('Mode kompatibilitas (tanpa JIT)'),
            ),
            subtitle: Text(
              context.tr(
                'Nonaktifkan JIT V8 bila Node.js langsung berhenti atau '
                'crash di perangkat tertentu. Lebih lambat, tetapi lebih '
                'stabil.',
              ),
            ),
            value: config.nodeCompatMode,
            onChanged: (value) => _markConfigChanged(
              config.copyWith(nodeCompatMode: value),
            ),
          ),
        ],
        if (!config.runsNode) ...<Widget>[
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.route_outlined),
            title: Text(context.tr('Fallback SPA (index.html)')),
            subtitle: Text(
              context.tr(
                'Path tanpa ekstensi diarahkan ke index.html untuk React/Vue',
              ),
            ),
            value: config.spaFallback,
            onChanged: (value) => _markConfigChanged(
              config.copyWith(spaFallback: value),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.public),
            title: Text(context.tr('CORS')),
            subtitle: Text(
              context.tr(
                'Izinkan request lintas origin dan preflight OPTIONS. Ini tidak '
                'membuka server ke perangkat lain — atur Alamat bind untuk itu.',
              ),
            ),
            value: config.cors,
            onChanged: (value) {
              _markConfigChanged(config.copyWith(cors: value));
              if (value && config.bindMode == DevServerBindMode.localhost) {
                _showSnack(
                  context.tr(
                    'CORS tidak membuka akses LAN. Pilih Alamat bind '
                    '"Jaringan lokal (0.0.0.0)" agar perangkat lain bisa '
                    'membuka URL IP HP.',
                  ),
                );
              }
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.lock_outline),
            title: Text(context.tr('Basic auth')),
            subtitle: Text(
              context.tr('Minta username dan password untuk semua request'),
            ),
            value: config.authEnabled,
            onChanged: (value) => _markConfigChanged(
              config.copyWith(authEnabled: value),
            ),
          ),
          if (config.authEnabled) ...<Widget>[
            const SizedBox(height: 4),
            TextFormField(
              key: ValueKey<String>('auth-user-$gen'),
              initialValue: config.username,
              decoration: InputDecoration(
                labelText: context.tr('Username'),
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) => _markConfigChanged(
                config.copyWith(username: value),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: ValueKey<String>('auth-pass-$gen'),
              initialValue: config.password,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                labelText: context.tr('Password'),
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? context.tr('Tampilkan password')
                      : context.tr('Sembunyikan password'),
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              onChanged: (value) => _markConfigChanged(
                config.copyWith(password: value),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildNodeNotice(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.terminal_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr(
                    'Node.js {version} tertanam',
                    <String, Object?>{'version': kEmbeddedNodeVersion},
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _noticeBullet(
            context,
            'Pastikan node_modules sudah ada di proyek. Ncode tidak bisa '
            'menjalankan npm install di HP.',
          ),
          _noticeBullet(
            context,
            'Aplikasi Node harus membaca process.env.PORT dan '
            'process.env.HOST. Ncode mengisi PORT, HOST, '
            'NODE_ENV=development, dan NCODE=1.',
          ),
          _noticeBullet(
            context,
            'Batasan nodejs-mobile: child_process, cluster, modul intl/ICU, '
            'debugger V8, dan addon native tidak didukung. Modul npm murni '
            'JavaScript yang sudah ada di node_modules tetap bisa dipakai.',
          ),
          _noticeBullet(
            context,
            'Fitur khusus file statis (fallback SPA, CORS, Basic auth, HTTPS, '
            'reverse proxy) tidak dipakai saat mode Node.js.',
          ),
        ],
      ),
    );
  }

  Widget _noticeBullet(BuildContext context, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Icon(Icons.circle, size: 5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr(text),
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _bindLabel(BuildContext context, DevServerBindMode mode) {
    switch (mode) {
      case DevServerBindMode.localhost:
        return context.tr('Lokal (127.0.0.1)');
      case DevServerBindMode.lan:
        return context.tr('Jaringan lokal (0.0.0.0)');
      case DevServerBindMode.custom:
        return context.tr('Alamat kustom');
    }
  }

  List<Widget> _buildProxyRules(BuildContext context) {
    final rules = _draft.config.proxies;
    if (rules.isEmpty) {
      return <Widget>[
        Text(
          context.tr('Belum ada aturan proxy.'),
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ];
    }
    final scheme = Theme.of(context).colorScheme;
    final gen = _formGeneration;
    return <Widget>[
      for (var index = 0; index < rules.length; index++)
        Container(
          key: ValueKey<String>('proxy-card-${rules[index].id}'),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      context.tr('Aturan {n}', <String, Object?>{
                        'n': index + 1,
                      }),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Hapus aturan'),
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: () => _removeProxyRule(rules[index].id),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
              TextFormField(
                key: ValueKey<String>(
                  'proxy-prefix-${rules[index].id}-$gen',
                ),
                initialValue: rules[index].prefix,
                decoration: InputDecoration(
                  labelText: context.tr('Prefix path'),
                  hintText: '/api',
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (value) => _updateProxyRule(
                  rules[index].id,
                  prefix: value,
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: ValueKey<String>(
                  'proxy-target-${rules[index].id}-$gen',
                ),
                initialValue: rules[index].target,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: context.tr('URL target'),
                  hintText: 'http://127.0.0.1:3000',
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (value) => _updateProxyRule(
                  rules[index].id,
                  target: value,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  context.tr('Buang prefix path'),
                  style: const TextStyle(fontSize: 13),
                ),
                subtitle: Text(
                  context.tr('Contoh: /api/users → /users di target'),
                  style: const TextStyle(fontSize: 11),
                ),
                value: rules[index].stripPrefix,
                onChanged: (value) => _updateProxyRule(
                  rules[index].id,
                  stripPrefix: value,
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _buildTlsFields(BuildContext context) {
    final config = _draft.config;
    final gen = _formGeneration;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextFormField(
          key: ValueKey<String>('tls-cert-$gen'),
          initialValue: config.tlsCertPath,
          decoration: InputDecoration(
            labelText: context.tr('Sertifikat PEM'),
            hintText: 'certs/dev-cert.pem',
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          onChanged: (value) => _markConfigChanged(
            config.copyWith(tlsCertPath: value),
          ),
        ),
        const SizedBox(height: 10),
        TextFormField(
          key: ValueKey<String>('tls-key-$gen'),
          initialValue: config.tlsKeyPath,
          decoration: InputDecoration(
            labelText: context.tr('Kunci privat PEM'),
            hintText: 'certs/dev-key.pem',
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          onChanged: (value) => _markConfigChanged(
            config.copyWith(tlsKeyPath: value),
          ),
        ),
      ],
    );
  }

  Widget _buildLogsTab(BuildContext context, DevServerService service) {
    if (service.logRuntime == DevServerRuntime.node) {
      return _buildNodeLogsTab(context, service);
    }
    final logs = service.logs;
    if (logs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.receipt_long_outlined,
                size: 44,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                context.tr(
                  'Belum ada request masuk. Jalankan server lalu buka URL-nya.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  context.tr('{count} request terbaru', <String, Object?>{
                    'count': logs.length,
                  }),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => unawaited(service.clearLogs()),
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: Text(context.tr('Bersihkan')),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: logs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final entry = logs[index];
              return _buildLogTile(context, entry);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildNodeLogsTab(BuildContext context, DevServerService service) {
    final lines = service.nodeLogs;
    if (lines.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.terminal_outlined,
                size: 44,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                context.tr(
                  'Belum ada output Node.js. Jalankan server untuk melihat '
                  'stdout/stderr.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  context.tr('{count} baris log terbaru', <String, Object?>{
                    'count': lines.length,
                  }),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => unawaited(
                  _copyText(
                    context,
                    lines.join('\n'),
                    context.tr('Semua log disalin'),
                  ),
                ),
                icon: const Icon(Icons.copy_all_outlined, size: 18),
                label: Text(context.tr('Salin semua')),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => unawaited(service.clearLogs()),
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: Text(context.tr('Bersihkan')),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.separated(
            reverse: true,
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: lines.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final line = lines[lines.length - 1 - index];
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                child: SelectableText(
                  line.isEmpty ? ' ' : line,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLogTile(BuildContext context, DevServerLogEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    final statusColor = _statusColor(context, entry.statusCode);
    return ListTile(
      dense: true,
      onTap: () => _showLogDetail(entry),
      leading: SizedBox(
        width: 54,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              entry.method,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            Text(
              '${entry.statusCode}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ],
        ),
      ),
      title: Text(
        entry.target,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
        ),
      ),
      subtitle: Text(
        '${_timeOf(entry.timestamp)} · ${entry.durationMs} ms · '
        '${_formatBytes(entry.bytesSent)}'
        '${entry.proxiedTo != null ? ' · proxy' : ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11),
      ),
      trailing: const Icon(Icons.chevron_right, size: 18),
    );
  }

  Color _statusColor(BuildContext context, int statusCode) {
    if (statusCode >= 500) {
      return Theme.of(context).colorScheme.error;
    }
    if (statusCode >= 400) {
      return const Color(0xFFEF6C00);
    }
    if (statusCode >= 300) {
      return const Color(0xFF1565C0);
    }
    return const Color(0xFF2E7D32);
  }

  String _timeOf(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}

enum _ProfileAction { add, duplicate, rename, delete }

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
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
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          hintText: context.tr('Nama profil'),
        ),
        onSubmitted: (_) => _submit(),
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

class _ServerBrowserScreen extends StatefulWidget {
  const _ServerBrowserScreen({
    required this.url,
    required this.title,
    this.username = '',
    this.password = '',
  });

  final String url;
  final String title;
  final String username;
  final String password;

  @override
  State<_ServerBrowserScreen> createState() => _ServerBrowserScreenState();
}

class _ServerBrowserScreenState extends State<_ServerBrowserScreen> {
  WebViewController? _controller;
  late final TextEditingController _urlController;
  late final FocusNode _urlFocus;
  bool _loading = true;
  String? _error;
  String _currentUrl = '';

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.url);
    _urlFocus = FocusNode();
    _currentUrl = widget.url;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_load(widget.url));
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    _urlFocus.dispose();
    super.dispose();
  }

  Uri? _normalizeUrl(String raw) {
    var value = raw.trim();
    if (value.isEmpty) {
      return null;
    }
    final base = Uri.tryParse(
      _currentUrl.isNotEmpty ? _currentUrl : widget.url,
    );
    if (value.startsWith('/') ||
        value.startsWith('?') ||
        value.startsWith('#')) {
      return base?.resolve(value);
    }
    if (!value.contains('://')) {
      value = '${base?.scheme ?? 'http'}://$value';
    }
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasScheme ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    return uri;
  }

  WebViewController _createController(Uri uri) {
    return WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0F1117))
      ..setNavigationDelegate(
        NavigationDelegate(
          onHttpAuthRequest: (request) {
            if (widget.username.isEmpty && widget.password.isEmpty) {
              request.onCancel();
              return;
            }
            request.onProceed(
              WebViewCredential(
                user: widget.username,
                password: widget.password,
              ),
            );
          },
          onUrlChange: (change) {
            final url = change.url;
            if (url == null || !mounted) {
              return;
            }
            setState(() {
              _currentUrl = url;
              if (!_urlFocus.hasFocus) {
                _urlController.text = url;
              }
            });
          },
          onPageFinished: (_) {
            if (mounted) {
              setState(() {
                _loading = false;
              });
            }
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame == false) {
              return;
            }
            setState(() {
              _loading = false;
              _error = error.description;
            });
          },
        ),
      )
      ..loadRequest(uri);
  }

  Future<void> _load([String? target]) async {
    final uri = _normalizeUrl(target ?? _urlController.text);
    if (uri == null) {
      setState(() {
        _loading = false;
        _error = context.tr('URL tidak valid');
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _currentUrl = uri.toString();
    });
    _urlController.text = uri.toString();
    try {
      final existing = _controller;
      if (existing != null) {
        await existing.loadRequest(uri);
        return;
      }
      final created = _createController(uri);
      if (!mounted) {
        return;
      }
      setState(() {
        _controller = created;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _reload() async {
    final controller = _controller;
    if (controller == null) {
      await _load(_currentUrl);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    await controller.reload();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              _currentUrl,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: context.tr('Muat ulang'),
            onPressed: () => unawaited(_reload()),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _urlController,
                    focusNode: _urlFocus,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.go,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: context.tr('Alamat URL'),
                      prefixIcon: const Icon(Icons.link, size: 18),
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => unawaited(_load()),
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Buka'),
                  onPressed: () => unawaited(_load()),
                  icon: const Icon(Icons.arrow_forward),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: <Widget>[
                if (_controller != null)
                  WebViewWidget(controller: _controller!),
                if (_loading) const Center(child: CircularProgressIndicator()),
                if (_error != null)
                  Container(
                    color: scheme.surface,
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.error_outline,
                            size: 44,
                            color: scheme.error,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            context.tr('Halaman gagal dimuat'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () => unawaited(_load()),
                            icon: const Icon(Icons.refresh),
                            label: Text(context.tr('Coba lagi')),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
