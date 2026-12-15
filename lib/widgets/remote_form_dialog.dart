import 'package:flutter/material.dart';

import '../core/git_remote.dart';
import '../core/i18n.dart';

/// Hasil form remote Git yang sudah divalidasi dan dinormalkan.
class RemoteFormResult {
  const RemoteFormResult({
    required this.url,
    required this.username,
    required this.token,
    required this.projectName,
  });

  final String url;
  final String username;
  final String token;

  /// Kosong berarti memakai nama bawaan dari URL (hanya untuk clone).
  final String projectName;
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
}) {
  return showDialog<RemoteFormResult>(
    context: context,
    builder: (_) => _RemoteFormDialog(
      cloneMode: cloneMode,
      initialUrl: initialUrl,
      initialUsername: initialUsername,
      initialToken: initialToken,
    ),
  );
}

class _RemoteFormDialog extends StatefulWidget {
  const _RemoteFormDialog({
    required this.cloneMode,
    required this.initialUrl,
    required this.initialUsername,
    required this.initialToken,
  });

  final bool cloneMode;
  final String initialUrl;
  final String initialUsername;
  final String initialToken;

  @override
  State<_RemoteFormDialog> createState() => _RemoteFormDialogState();
}

class _RemoteFormDialogState extends State<_RemoteFormDialog> {
  late final TextEditingController _url;
  late final TextEditingController _username;
  late final TextEditingController _token;
  late final TextEditingController _projectName;
  bool _obscureToken = true;
  String? _error;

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
    if (widget.initialUrl.trim().isNotEmpty) {
      _prefilledEndpoint = _endpointKey(widget.initialUrl);
    }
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
    if (prefilled == null) {
      return;
    }
    final next = _endpointKey(value);
    if (next == null || next == prefilled) {
      return;
    }
    _prefilledEndpoint = null;
    _username.text = 'x-access-token';
    _token.text = '';
    if (_error != null) {
      setState(() => _error = null);
    }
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
    Navigator.of(context).pop(
      RemoteFormResult(
        url: normalized,
        username: _username.text.trim(),
        token: _token.text.trim(),
        projectName: _projectName.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clone = widget.cloneMode;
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
                      'Clone repositori Git lewat HTTPS lalu buka sebagai proyek baru.',
                    )
                  : context.tr(
                      'Atur URL repositori Git remote. Token disimpan di '
                      'perangkat, bukan di folder proyek.',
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
                labelText: context.tr('URL remote (HTTPS)'),
                hintText: context.tr('Contoh: https://github.com/user/repo'),
                border: const OutlineInputBorder(),
              ),
            ),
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
