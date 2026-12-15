import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/http_environment.dart';
import '../core/i18n.dart';
import '../services/http_environment_service.dart';

/// Daftar environment HTTP dan pengaturan variabelnya.
class HttpEnvironmentsScreen extends StatelessWidget {
  const HttpEnvironmentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<HttpEnvironmentService>();
    final environments = service.environments;
    final hasMissingDefaults = defaultHttpEnvironments().any(
      (sample) =>
          !environments.any((environment) => environment.id == sample.id),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Environment HTTP')),
        actions: <Widget>[
          IconButton(
            tooltip: context.tr('Environment baru'),
            icon: const Icon(Icons.add),
            onPressed: () => _openEditor(context),
          ),
        ],
      ),
      body: environments.isEmpty
          ? _EmptyEnvironments(
              onCreateDefaults: () => service.addDefaults(),
              onCreate: () => _openEditor(context),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 28),
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.block),
                  title: Text(context.tr('Tanpa environment')),
                  subtitle: Text(
                    context.tr('Hanya pakai variabel dari file .http'),
                  ),
                  trailing:
                      service.activeId == null ? const Icon(Icons.check) : null,
                  onTap: () => service.setActive(null),
                ),
                const Divider(),
                for (final environment in environments)
                  ListTile(
                    leading: const Icon(Icons.lan_outlined),
                    title: Text(environment.name),
                    subtitle: Text(
                      context.tr('{count} variabel · {secrets} rahasia', {
                        'count': environment.variables.length,
                        'secrets': environment.variables
                            .where((variable) => variable.secret)
                            .length,
                      }),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (service.activeId == environment.id)
                          Icon(
                            Icons.check,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        PopupMenuButton<String>(
                          onSelected: (value) async {
                            switch (value) {
                              case 'activate':
                                await service.setActive(environment.id);
                              case 'edit':
                                await _openEditor(context, environment);
                              case 'duplicate':
                                await service.save(
                                  environment.copyWith(
                                    id: _newId(),
                                    name: context.tr('{name} (salinan)', {
                                      'name': environment.name,
                                    }),
                                  ),
                                );
                              case 'delete':
                                await _confirmDelete(
                                  context,
                                  service,
                                  environment,
                                );
                            }
                          },
                          itemBuilder: (menuContext) =>
                              <PopupMenuEntry<String>>[
                            PopupMenuItem<String>(
                              value: 'activate',
                              child: Text(
                                menuContext.tr('Jadikan aktif'),
                              ),
                            ),
                            PopupMenuItem<String>(
                              value: 'edit',
                              child: Text(menuContext.tr('Edit')),
                            ),
                            PopupMenuItem<String>(
                              value: 'duplicate',
                              child: Text(menuContext.tr('Duplikat')),
                            ),
                            PopupMenuItem<String>(
                              value: 'delete',
                              child: Text(menuContext.tr('Hapus')),
                            ),
                          ],
                        ),
                      ],
                    ),
                    onTap: () => service.setActive(environment.id),
                  ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text(
                    context.tr(
                      'Environment disimpan lokal di aplikasi, bukan di file '
                      'proyek. Nilai rahasia tidak ditampilkan di ringkasan '
                      'request.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (hasMissingDefaults)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: OutlinedButton.icon(
                      onPressed: () => service.addDefaults(),
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(
                        context.tr('Tambahkan contoh dev/staging/prod'),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    HttpEnvironmentService service,
    HttpEnvironment environment,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(environment.name),
        content: Text(
          dialogContext.tr('Hapus environment "{name}"?', {
            'name': environment.name,
          }),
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
    if (confirmed == true) {
      await service.remove(environment.id);
    }
  }

  Future<void> _openEditor(
    BuildContext context, [
    HttpEnvironment? environment,
  ]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HttpEnvironmentEditScreen(environment: environment),
      ),
    );
  }
}

class _EmptyEnvironments extends StatelessWidget {
  const _EmptyEnvironments({
    required this.onCreateDefaults,
    required this.onCreate,
  });

  final VoidCallback onCreateDefaults;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.lan_outlined,
                size: 64, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              context.tr('Belum ada environment'),
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              context.tr(
                'Environment menyimpan base URL, token, dan variabel lain di '
                'luar file .http.',
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onCreateDefaults,
              icon: const Icon(Icons.auto_awesome),
              label: Text(context.tr('Buat environment dev/staging/prod')),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: Text(context.tr('Environment baru')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Form nama environment + daftar variabel.
class HttpEnvironmentEditScreen extends StatefulWidget {
  const HttpEnvironmentEditScreen({super.key, this.environment});

  final HttpEnvironment? environment;

  @override
  State<HttpEnvironmentEditScreen> createState() =>
      _HttpEnvironmentEditScreenState();
}

class _HttpEnvironmentEditScreenState extends State<HttpEnvironmentEditScreen> {
  late final TextEditingController _name;
  late final List<_VariableDraft> _drafts;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.environment?.name ?? '');
    final variables =
        widget.environment?.variables ?? const <HttpEnvVariable>[];
    _drafts = variables.isEmpty
        ? <_VariableDraft>[_VariableDraft.empty()]
        : <_VariableDraft>[
            for (final variable in variables) _VariableDraft.from(variable),
          ];
  }

  @override
  void dispose() {
    _name.dispose();
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty) {
      _showMessage(context.tr('Nama environment wajib diisi'));
      return;
    }

    final variables = <HttpEnvVariable>[];
    final seen = <String>{};
    for (final draft in _drafts) {
      final variableName = draft.name.text.trim();
      final value = draft.value.text;
      if (variableName.isEmpty && value.isEmpty) {
        continue;
      }
      if (variableName.isEmpty) {
        _showMessage(context.tr('Nama variabel wajib diisi'));
        return;
      }
      if (!seen.add(variableName)) {
        _showMessage(
          context.tr('Nama variabel tidak boleh sama: {name}', {
            'name': variableName,
          }),
        );
        return;
      }
      variables.add(
        HttpEnvVariable(
          name: variableName,
          value: value,
          secret: draft.secret,
        ),
      );
    }

    setState(() => _saving = true);
    try {
      await context.read<HttpEnvironmentService>().save(
            HttpEnvironment(
              id: widget.environment?.id ?? _newId(),
              name: name,
              variables: variables,
            ),
          );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      _showMessage(
        context.tr('Gagal menyimpan environment: {error}', {'error': error}),
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.tr(
            widget.environment == null
                ? 'Environment baru'
                : 'Edit environment',
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: <Widget>[
          TextField(
            controller: _name,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: context.tr('Nama environment'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            context.tr('Variabel environment'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < _drafts.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildVariableCard(context, index),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                setState(() => _drafts.add(_VariableDraft.empty()));
              },
              icon: const Icon(Icons.add),
              label: Text(context.tr('Tambah variabel')),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'Variabel rahasia disamarkan di UI dan tidak ditulis ke file '
              'proyek. Environment disimpan di preferensi privat aplikasi.',
            ),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save),
          label: Text(context.tr('Simpan environment')),
        ),
      ),
    );
  }

  Widget _buildVariableCard(BuildContext context, int index) {
    final draft = _drafts[index];
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 12),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: draft.name,
                    decoration: InputDecoration(
                      labelText: context.tr('Nama variabel'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Hapus variabel'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    setState(() {
                      _drafts.removeAt(index);
                      if (_drafts.isEmpty) {
                        _drafts.add(_VariableDraft.empty());
                      }
                    });
                    // Tunggu frame berikutnya supaya TextField lama tidak
                    // memakai controller yang sudah di-dispose.
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      draft.dispose();
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: draft.value,
                    obscureText: draft.secret && !draft.revealed,
                    decoration: InputDecoration(
                      labelText: context.tr('Nilai'),
                      border: const OutlineInputBorder(),
                      suffixIcon: draft.secret
                          ? IconButton(
                              tooltip: context.tr(
                                draft.revealed
                                    ? 'Sembunyikan nilai'
                                    : 'Tampilkan nilai',
                              ),
                              icon: Icon(
                                draft.revealed
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                              onPressed: () {
                                setState(
                                    () => draft.revealed = !draft.revealed);
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  avatar: Icon(
                    draft.secret ? Icons.lock : Icons.lock_open,
                    size: 18,
                  ),
                  label: Text(context.tr('Rahasia')),
                  selected: draft.secret,
                  onSelected: (value) {
                    setState(() {
                      draft.secret = value;
                      // Saat ditandai rahasia lagi, nilai langsung
                      // disembunyikan walau sebelumnya sempat ditampilkan.
                      draft.revealed = !value;
                    });
                  },
                ),
                const SizedBox(width: 8),
              ],
            ),
            if (draft.secret)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    context.tr('Nilai disamarkan di UI'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _VariableDraft {
  _VariableDraft({
    required this.name,
    required this.value,
    required this.secret,
  });

  factory _VariableDraft.empty() => _VariableDraft(
        name: TextEditingController(),
        value: TextEditingController(),
        secret: false,
      );

  factory _VariableDraft.from(HttpEnvVariable variable) => _VariableDraft(
        name: TextEditingController(text: variable.name),
        value: TextEditingController(text: variable.value),
        secret: variable.secret,
      );

  final TextEditingController name;
  final TextEditingController value;
  bool secret;
  bool revealed = false;

  void dispose() {
    name.dispose();
    value.dispose();
  }
}

String _newId() => DateTime.now().microsecondsSinceEpoch.toString();
