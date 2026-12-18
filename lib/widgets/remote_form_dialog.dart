import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/git_remote.dart';
import '../core/i18n.dart';
import '../core/ssh_profile.dart';
import '../services/ssh_service.dart';

/// Hasil form remote Git yang sudah divalidasi dan dinormalkan.
class RemoteFormResult {
  const RemoteFormResult({
    required this.url,
    required this.username,
    required this.token,
    required this.projectName,
    this.sshProfileId = '',
    this.cloneDepth,
  });

  final String url;
  final String username;
  final String token;

  /// ID profil SSH untuk remote `ssh://` / `user@host:path`, atau kosong.
  final String sshProfileId;

  /// Kosong berarti memakai nama bawaan dari URL (hanya untuk clone).
  final String projectName;

  /// Kedalaman riwayat untuk clone dangkal, atau `null` untuk clone penuh.
  final int? cloneDepth;
}

/// Dialog pengaturan remote atau clone dari remote.
///
/// [cloneMode] `false` dipakai untuk mengatur remote proyek yang sedang
/// dibuka; `true` untuk clone repositori menjadi proyek baru.
Future<RemoteFormResult?> showRemoteFormDialog(
  BuildContext context, {
  required bool cloneMode,
  String initialUrl = '',
  String initialUsername = '',
  String initialToken = '',
  String initialSshProfileId = '',
}) {
  return showDialog<RemoteFormResult>(
    context: context,
    builder: (_) => _RemoteFormDialog(
      cloneMode: cloneMode,
      initialUrl: initialUrl,
      initialUsername: initialUsername,
      initialToken: initialToken,
      initialSshProfileId: initialSshProfileId,
    ),
  );
}

class _RemoteFormDialog extends StatefulWidget {
  const _RemoteFormDialog({
    required this.cloneMode,
    required this.initialUrl,
    required this.initialUsername,
    required this.initialToken,
    required this.initialSshProfileId,
  });

  final bool cloneMode;
  final String initialUrl;
  final String initialUsername;
  final String initialToken;
  final String initialSshProfileId;

  @override
  State<_RemoteFormDialog> createState() => _RemoteFormDialogState();
}

class _RemoteFormDialogState extends State<_RemoteFormDialog> {
  late final TextEditingController _url;
  late final TextEditingController _username;
  late final TextEditingController _token;
  late final TextEditingController _projectName;
  bool _obscureToken = true;
  bool _shallowClone = false;
  String? _error;
  String? _sshProfileId;

  /// Endpoint remote yang kredensialnya sedang diisi otomatis di form.
  ///
  /// Kalau pengguna mengganti host/skema, token lama dikosongkan supaya token
  /// server sebelumnya tidak ikut tersimpan atau terkirim ke server baru.
  String? _prefilledEndpoint;

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: widget.initialUrl);
    _username = TextEditingController(
      text: widget.initialUsername.trim().isEmpty
          ? 'x-access-token'
          : widget.initialUsername,
    );
    _token = TextEditingController(text: widget.initialToken);
    _projectName = TextEditingController();
    _sshProfileId = widget.initialSshProfileId.trim().isEmpty
        ? null
        : widget.initialSshProfileId.trim();
    if (widget.initialUrl.trim().isNotEmpty) {
      _prefilledEndpoint = _endpointKey(widget.initialUrl);
    }
  }

  GitSshLocation? _sshLocation() {
    final raw = _url.text.trim();
    if (raw.isEmpty || !isGitSshRemote(raw)) {
      return null;
    }
    try {
      return parseGitSshLocation(normalizeGitRemoteUrl(raw));
    } on GitRemoteException {
      return null;
    }
  }

  List<SshProfile> _matchingProfiles(List<SshProfile> all) {
    final location = _sshLocation();
    if (location == null) {
      return const <SshProfile>[];
    }
    final host = location.host.toLowerCase();
    return all
        .where(
          (profile) =>
              profile.host.trim().toLowerCase() == host &&
              profile.port == location.port,
        )
        .toList();
  }

  static String? _endpointKey(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.host.isEmpty) {
      return null;
    }
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    return uri.hasPort ? '$scheme://$host:${uri.port}' : '$scheme://$host';
  }

  void _onUrlChanged(String value) {
    final prefilled = _prefilledEndpoint;
    if (prefilled != null) {
      final next = _endpointKey(value);
      if (next != null && next != prefilled) {
        _prefilledEndpoint = null;
        _username.text = 'x-access-token';
        _token.text = '';
        _sshProfileId = null;
      }
    }
    setState(() => _error = null);
  }

  @override
  void dispose() {
    _url.dispose();
    _username.dispose();
    _token.dispose();
    _projectName.dispose();
    super.dispose();
  }

  void _submit() {
    final String normalized;
    try {
      normalized = normalizeGitRemoteUrl(_url.text);
    } on GitRemoteException catch (error) {
      setState(() => _error = context.tr(error.message, error.args));
      return;
    }
    final ssh = isGitSshRemote(normalized);
    if (ssh) {
      final profiles = _matchingProfiles(context.read<SshService>().profiles);
      final selected = profiles.where((p) => p.id == _sshProfileId).toList();
      if (selected.isEmpty) {
        setState(() {
          _error = context.tr('Pilih profil SSH untuk remote ini.');
        });
        return;
      }
      Navigator.of(context).pop(
        RemoteFormResult(
          url: normalized,
          username: '',
          token: '',
          sshProfileId: selected.first.id,
          projectName: _projectName.text.trim(),
          cloneDepth: widget.cloneMode && _shallowClone ? 1 : null,
        ),
      );
      return;
    }
    Navigator.of(context).pop(
      RemoteFormResult(
        url: normalized,
        username: _username.text.trim(),
        token: _token.text.trim(),
        projectName: _projectName.text.trim(),
        cloneDepth: widget.cloneMode && _shallowClone ? 1 : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clone = widget.cloneMode;
    final ssh = _sshLocation() != null;
    final sshProfiles = ssh
        ? _matchingProfiles(context.watch<SshService>().sortedProfiles)
        : const <SshProfile>[];
    if (_sshProfileId != null &&
        !sshProfiles.any((profile) => profile.id == _sshProfileId)) {
      _sshProfileId = null;
    }
    return AlertDialog(
      title: Text(
        clone
            ? context.tr('Clone dari remote')
            : context.tr('Pengaturan remote'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              clone
                  ? context.tr(
                      'Clone repositori Git lewat HTTPS atau SSH lalu buka '
                      'sebagai proyek baru.',
                    )
                  : context.tr(
                      'Atur URL repositori Git remote. Token atau profil SSH '
                      'disimpan di perangkat, bukan di folder proyek.',
                    ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _url,
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: _onUrlChanged,
              decoration: InputDecoration(
                labelText: context.tr('URL remote (HTTPS atau SSH)'),
                hintText: context.tr(
                  'Contoh: https://github.com/user/repo atau '
                  'git@github.com:user/repo.git',
                ),
                helperMaxLines: 2,
                border: const OutlineInputBorder(),
              ),
            ),
            if (ssh) ...<Widget>[
              const SizedBox(height: 12),
              if (sshProfiles.isEmpty)
                Text(
                  context.tr(
                    'Belum ada profil SSH untuk {host}. Tambahkan dulu lewat '
                    'menu SSH / SFTP.',
                    {
                      'host': '${_sshLocation()!.host}:${_sshLocation()!.port}',
                    },
                  ),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                )
              else
                DropdownButtonFormField<String>(
                  value: _sshProfileId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: context.tr('Profil SSH (autentikasi)'),
                    helperText: context.tr(
                      'Autentikasi remote SSH memakai profil yang dipilih.',
                    ),
                    helperMaxLines: 2,
                    border: const OutlineInputBorder(),
                  ),
                  items: <DropdownMenuItem<String>>[
                    for (final profile in sshProfiles)
                      DropdownMenuItem<String>(
                        value: profile.id,
                        child: Text(
                          '${profile.name} — ${profile.target}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _sshProfileId = value;
                      _error = null;
                    });
                  },
                ),
            ] else ...<Widget>[
              const SizedBox(height: 12),
              TextField(
                controller: _username,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: context.tr('Username (opsional)'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _token,
                obscureText: _obscureToken,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: context.tr('Token akses (opsional)'),
                  helperText: context.tr(
                    'Disimpan di penyimpanan privat aplikasi, tidak ditulis ke proyek.',
                  ),
                  helperMaxLines: 2,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _obscureToken
                        ? context.tr('Tampilkan token')
                        : context.tr('Sembunyikan token'),
                    icon: Icon(
                      _obscureToken
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () {
                      setState(() => _obscureToken = !_obscureToken);
                    },
                  ),
                ),
              ),
            ],
            if (clone) ...<Widget>[
              const SizedBox(height: 12),
              TextField(
                controller: _projectName,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: context.tr('Nama proyek (opsional)'),
                  helperText: context.tr(
                    'Kosongkan untuk memakai nama dari URL.',
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.compress_outlined),
                title: Text(context.tr('Clone dangkal (depth 1)')),
                subtitle: Text(
                  context.tr(
                    'Hanya ambil commit terbaru. Riwayat penuh bisa diambil '
                    'nanti dari layar Git.',
                  ),
                ),
                value: _shallowClone,
                onChanged: (value) => setState(() => _shallowClone = value),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Batal')),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(clone ? context.tr('Clone') : context.tr('Simpan')),
        ),
      ],
    );
  }
}
