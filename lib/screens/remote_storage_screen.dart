import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/remote_storage.dart';
import '../services/remote_storage_service.dart';
import 'remote_storage_browser_screen.dart';

/// Daftar profil FTP/FTPS/WebDAV yang tersimpan di perangkat.
class RemoteStorageScreen extends StatefulWidget {
  const RemoteStorageScreen({super.key});

  @override
  State<RemoteStorageScreen> createState() => _RemoteStorageScreenState();
}

class _RemoteStorageScreenState extends State<RemoteStorageScreen> {
  Future<void> _openEditor({RemoteStorageProfile? profile}) async {
    final service = context.read<RemoteStorageService>();
    final result = await showModalBottomSheet<RemoteStorageProfile>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RemoteProfileSheet(profile: profile),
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

  Future<void> _open(RemoteStorageProfile profile) async {
    var password = profile.password;
    if (!profile.rememberPassword && password.isEmpty) {
      final entered = await _askPassword(profile);
      if (entered == null) {
        return;
      }
      password = entered;
    }
    if (!mounted) {
      return;
    }
    await context.read<RemoteStorageService>().touchProfile(profile.id);
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RemoteStorageBrowserScreen(
          profile: profile,
          passwordOverride: password,
        ),
      ),
    );
  }

  Future<String?> _askPassword(RemoteStorageProfile profile) async {
    final controller = TextEditingController();
    var obscure = true;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(
            context.tr('Kata sandi untuk {name}', {'name': profile.name}),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.tr(
                  'Profil ini tidak menyimpan kata sandi. Masukkan kata sandi '
                  'untuk terhubung.',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                obscureText: obscure,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: context.tr('Kata sandi'),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => obscure = !obscure),
                    icon: Icon(
                      obscure ? Icons.visibility : Icons.visibility_off,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.tr('Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: Text(context.tr('Lanjut')),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _delete(RemoteStorageProfile profile) async {
    final service = context.read<RemoteStorageService>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          context.tr('Hapus koneksi "{name}"?', {'name': profile.name}),
        ),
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
      await service.removeProfile(profile.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<RemoteStorageService>();
    final profiles = service.sortedProfiles;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('FTP / WebDAV')),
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
                      Icons.cloud_queue_outlined,
                      size: 56,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      context.tr('Belum ada koneksi FTP / WebDAV'),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.tr(
                        'Simpan profil FTP, FTPS, atau WebDAV untuk mengunggah '
                        'dan mengunduh file proyek. Koneksi hanya dibuka saat '
                        'Anda memilih profil.',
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
                final icon = profile.kind.isWebDav
                    ? Icons.cloud_outlined
                    : Icons.dns_outlined;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    foregroundColor: theme.colorScheme.onPrimaryContainer,
                    child: Icon(icon),
                  ),
                  title: Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${profile.kind.label} · ${profile.target}',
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
                      }
                    },
                    itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'edit',
                        child: Text(menuContext.tr('Edit')),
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

class _RemoteProfileSheet extends StatefulWidget {
  const _RemoteProfileSheet({this.profile});

  final RemoteStorageProfile? profile;

  @override
  State<_RemoteProfileSheet> createState() => _RemoteProfileSheetState();
}

class _RemoteProfileSheetState extends State<_RemoteProfileSheet> {
  late final TextEditingController _name;
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _basePath;
  late final TextEditingController _username;
  late final TextEditingController _password;

  late RemoteStorageKind _kind;
  var _rememberPassword = true;
  var _allowSelfSigned = false;
  var _obscurePassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _kind = profile?.kind ?? RemoteStorageKind.ftp;
    _name = TextEditingController(text: profile?.name ?? '');
    _host = TextEditingController(text: profile?.host ?? '');
    _port = TextEditingController(
      text: '${profile?.port ?? _kind.defaultPort}',
    );
    _basePath = TextEditingController(
      text: profile?.normalizedBasePath ?? '/',
    );
    _username = TextEditingController(text: profile?.username ?? '');
    _password = TextEditingController(text: profile?.password ?? '');
    _rememberPassword = profile?.rememberPassword ?? true;
    _allowSelfSigned = profile?.allowSelfSigned ?? false;
  }

  @override
  void dispose() {
    _name.dispose();
    _host.dispose();
    _port.dispose();
    _basePath.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  void _save() {
    final host = normalizeRemoteStorageHost(_host.text);
    final port = parseRemoteStoragePort(_port.text);
    final rawBasePath = _basePath.text.trim();
    if (host.isEmpty) {
      setState(() => _error = context.tr('Host wajib diisi.'));
      return;
    }
    if (RegExp(r'\s').hasMatch(host)) {
      setState(() => _error = context.tr('Host tidak valid'));
      return;
    }
    if (port == null) {
      setState(() => _error = context.tr('Port harus angka 1–65535.'));
      return;
    }
    if (rawBasePath.contains('\n') ||
        rawBasePath.contains('\r') ||
        rawBasePath.contains('\u0000') ||
        rawBasePath.contains('\\')) {
      setState(() => _error = context.tr('Path remote tidak valid'));
      return;
    }
    final username = _username.text.trim();
    if (username.contains('\n') || username.contains('\r')) {
      setState(() => _error = context.tr('Nama pengguna tidak valid'));
      return;
    }
    final existing = widget.profile;
    final name = _name.text.trim();
    final profile = RemoteStorageProfile(
      id: existing?.id ?? newRemoteStorageProfileId(DateTime.now()),
      name: name.isEmpty ? (username.isEmpty ? host : '$username@$host') : name,
      kind: _kind,
      host: host,
      port: port,
      basePath: normalizeRemotePath(rawBasePath),
      username: username,
      password: _rememberPassword ? _password.text : '',
      rememberPassword: _rememberPassword,
      allowSelfSigned: _allowSelfSigned,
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
                          ? context.tr('Edit koneksi FTP / WebDAV')
                          : context.tr('Koneksi FTP / WebDAV baru'),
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
                  DropdownButtonFormField<RemoteStorageKind>(
                    value: _kind,
                    decoration: InputDecoration(
                      labelText: context.tr('Protokol'),
                    ),
                    items: <DropdownMenuItem<RemoteStorageKind>>[
                      for (final kind in RemoteStorageKind.values)
                        DropdownMenuItem<RemoteStorageKind>(
                          value: kind,
                          child: Text(kind.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }
                      final oldDefault = '${_kind.defaultPort}';
                      setState(() {
                        _kind = value;
                        if (_port.text.trim().isEmpty ||
                            _port.text.trim() == oldDefault) {
                          _port.text = '${value.defaultPort}';
                        }
                        if (!value.usesTls) {
                          _allowSelfSigned = false;
                        }
                      });
                    },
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
                            hintText: context.tr('Kosongkan untuk anonim'),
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
                  const SizedBox(height: 12),
                  TextField(
                    controller: _basePath,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: context.tr('Folder awal / prefix URL'),
                      hintText: '/',
                    ),
                  ),
                  const SizedBox(height: 12),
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
                      setState(() => _rememberPassword = value ?? false);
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
                  if (_kind.usesTls)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _allowSelfSigned,
                      onChanged: (value) {
                        setState(() => _allowSelfSigned = value ?? false);
                      },
                      title: Text(
                        context.tr('Izinkan sertifikat self-signed'),
                      ),
                      subtitle: Text(
                        context.tr(
                          'Hanya aktifkan untuk server pribadi yang Anda percaya.',
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(
                      'Kata sandi disimpan di preferensi privat aplikasi, '
                      'bukan di file proyek.',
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
