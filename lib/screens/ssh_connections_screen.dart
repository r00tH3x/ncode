import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/ssh_profile.dart';
import '../services/remote_edit_service.dart';
import '../services/ssh_service.dart';
import '../services/workspace_service.dart';
import 'ssh_session_screen.dart';

/// Daftar profil SSH/SFTP yang tersimpan di perangkat.
class SshConnectionsScreen extends StatefulWidget {
  const SshConnectionsScreen({super.key});

  @override
  State<SshConnectionsScreen> createState() => _SshConnectionsScreenState();
}

class _SshConnectionsScreenState extends State<SshConnectionsScreen> {
  Future<void> _openEditor({SshProfile? profile}) async {
    final service = context.read<SshService>();
    final result = await showModalBottomSheet<SshProfile>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SshProfileSheet(profile: profile),
    );
    if (result == null) {
      return;
    }
    await service.saveProfile(result);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(context.tr('Koneksi tersimpan.'))),
      );
  }

  Future<void> _open(SshProfile profile) async {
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

  Future<void> _delete(SshProfile profile) async {
    final service = context.read<SshService>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('Hapus koneksi "{name}"?', {
          'name': profile.name,
        })),
        content: Text(
          context.tr(
            'Profil dan kata sandi tersimpan akan dihapus dari perangkat.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.tr('Hapus')),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      context.read<RemoteEditService>().closeConnection(profile.id);
      await service.removeProfile(profile.id);
    }
  }

  Future<void> _forgetHostKey(SshProfile profile) async {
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

  @override
  Widget build(BuildContext context) {
    final service = context.watch<SshService>();
    final profiles = service.sortedProfiles;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('SSH / SFTP')),
        actions: [
          IconButton(
            tooltip: context.tr('Tambah koneksi'),
            onPressed: () => _openEditor(),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: profiles.isEmpty
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.dns_outlined,
                      size: 56,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      context.tr('Belum ada koneksi SSH'),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.tr(
                        'Simpan host, kunci, atau kata sandi untuk server yang '
                        'sering dipakai. Semua data disimpan lokal di perangkat, '
                        'bukan di file proyek.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: () => _openEditor(),
                      icon: const Icon(Icons.add),
                      label: Text(context.tr('Tambah koneksi pertama')),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: profiles.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final profile = profiles[index];
                final hasKnownHost = service.fingerprintFor(
                      profile.host,
                      profile.port,
                    ) !=
                    null;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    foregroundColor: theme.colorScheme.onPrimaryContainer,
                    child: const Icon(Icons.terminal),
                  ),
                  title: Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${profile.target} · ${context.tr(profile.authMethod.label)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _open(profile),
                  trailing: PopupMenuButton<String>(
                    tooltip: context.tr('Aksi koneksi'),
                    onSelected: (value) {
                      if (value == 'edit') {
                        _openEditor(profile: profile);
                      } else if (value == 'delete') {
                        _delete(profile);
                      } else if (value == 'forget') {
                        _forgetHostKey(profile);
                      }
                    },
                    itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'edit',
                        child: Text(menuContext.tr('Edit')),
                      ),
                      if (hasKnownHost)
                        PopupMenuItem<String>(
                          value: 'forget',
                          child: Text(
                            menuContext.tr('Lupakan kunci host'),
                          ),
                        ),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text(menuContext.tr('Hapus')),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _SshProfileSheet extends StatefulWidget {
  const _SshProfileSheet({this.profile});

  final SshProfile? profile;

  @override
  State<_SshProfileSheet> createState() => _SshProfileSheetState();
}

class _SshProfileSheetState extends State<_SshProfileSheet> {
  late final TextEditingController _name;
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _privateKey;
  late final TextEditingController _passphrase;

  late SshAuthMethod _method;
  var _rememberPassword = true;
  var _obscurePassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _name = TextEditingController(text: profile?.name ?? '');
    _host = TextEditingController(text: profile?.host ?? '');
    _port = TextEditingController(text: '${profile?.port ?? 22}');
    _username = TextEditingController(text: profile?.username ?? '');
    _password = TextEditingController(text: profile?.password ?? '');
    _privateKey = TextEditingController(text: profile?.privateKey ?? '');
    _passphrase = TextEditingController(text: profile?.passphrase ?? '');
    _method = profile?.authMethod ?? SshAuthMethod.password;
    _rememberPassword = profile?.rememberPassword ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _host.dispose();
    _port.dispose();
    _username.dispose();
    _password.dispose();
    _privateKey.dispose();
    _passphrase.dispose();
    super.dispose();
  }

  Future<void> _importKey() async {
    try {
      final picked = await FilePicker.platform.pickFiles(withData: true);
      if (picked == null || picked.files.isEmpty) {
        return;
      }
      final file = picked.files.single;
      String? text;
      if (file.bytes != null) {
        text = utf8.decode(file.bytes!, allowMalformed: true);
      } else if (file.path != null) {
        text = await File(file.path!).readAsString();
      }
      if (text == null) {
        return;
      }
      if (!mounted) {
        return;
      }
      _privateKey.text = text.trim();
      setState(() => _method = SshAuthMethod.privateKey);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = context.tr('Gagal membaca file kunci: {error}', {
          'error': error,
        });
      });
    }
  }

  void _save() {
    final host = normalizeSshHost(_host.text);
    final port = parseSshPort(_port.text);
    final username = _username.text.trim();
    if (host.isEmpty) {
      setState(() => _error = context.tr('Host wajib diisi.'));
      return;
    }
    if (port == null) {
      setState(() => _error = context.tr('Port harus angka 1–65535.'));
      return;
    }
    if (username.isEmpty) {
      setState(() => _error = context.tr('Pengguna wajib diisi.'));
      return;
    }
    if (_method == SshAuthMethod.privateKey &&
        _privateKey.text.trim().isEmpty) {
      setState(
        () => _error = context.tr('Kunci privat wajib diisi untuk metode ini.'),
      );
      return;
    }

    final existing = widget.profile;
    final name = _name.text.trim();
    final profile = SshProfile(
      id: existing?.id ?? newSshProfileId(DateTime.now()),
      name: name.isEmpty ? '$username@$host' : name,
      host: host,
      username: username,
      port: port,
      authMethod: _method,
      password: _rememberPassword ? _password.text : '',
      privateKey: _privateKey.text.trim(),
      passphrase: _passphrase.text,
      rememberPassword: _rememberPassword,
      lastUsed: existing?.lastUsed ?? 0,
    );
    Navigator.of(context).pop(profile);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final isEditing = widget.profile != null;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: FractionallySizedBox(
        heightFactor: 0.92,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isEditing
                          ? context.tr('Edit koneksi SSH')
                          : context.tr('Koneksi SSH baru'),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.none,
                    decoration: InputDecoration(
                      labelText: context.tr('Nama koneksi (opsional)'),
                      hintText: context.tr('mis. server-produksi'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _host,
                    autocorrect: false,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: context.tr('Host'),
                      hintText: context.tr('mis. 192.168.1.10 atau domain.com'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _username,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: context.tr('Pengguna'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _port,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: context.tr('Port'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<SshAuthMethod>(
                    value: _method,
                    decoration: InputDecoration(
                      labelText: context.tr('Metode autentikasi'),
                    ),
                    items: <DropdownMenuItem<SshAuthMethod>>[
                      for (final method in SshAuthMethod.values)
                        DropdownMenuItem<SshAuthMethod>(
                          value: method,
                          child: Text(context.tr(method.label)),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _method = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_method == SshAuthMethod.password) ...[
                    TextField(
                      controller: _password,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: context.tr('Kata sandi'),
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(
                              () => _obscurePassword = !_obscurePassword,
                            );
                          },
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                        ),
                      ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _rememberPassword,
                      onChanged: (value) {
                        setState(
                          () => _rememberPassword = value ?? false,
                        );
                      },
                      title: Text(
                        context.tr('Simpan kata sandi di perangkat'),
                      ),
                      subtitle: Text(
                        context.tr(
                          'Kalau dimatikan, aplikasi menanyakan kata sandi '
                          'setiap kali terhubung.',
                        ),
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: _privateKey,
                      minLines: 4,
                      maxLines: 8,
                      autocorrect: false,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                      decoration: InputDecoration(
                        labelText: context.tr('Kunci privat (PEM)'),
                        hintText: '-----BEGIN OPENSSH PRIVATE KEY-----',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _importKey,
                        icon: const Icon(Icons.file_open),
                        label: Text(context.tr('Impor dari file')),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passphrase,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: context.tr('Frasa sandi kunci (opsional)'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    context.tr(
                      'Kata sandi & kunci disimpan di preferensi privat '
                      'aplikasi, bukan di file proyek.',
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save),
                    label: Text(context.tr('Simpan')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
