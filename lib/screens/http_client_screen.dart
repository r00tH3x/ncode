import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/http_document.dart';
import '../core/http_environment.dart';
import '../core/http_file.dart';
import '../core/http_history.dart';
import '../core/i18n.dart';
import '../core/large_file.dart' show formatByteSize;
import '../services/http_client_service.dart';
import '../services/http_environment_service.dart';
import '../services/http_history_service.dart';
import 'http_environments_screen.dart';

const String _noEnvironment = '__none__';

const List<String> _httpMethods = <String>[
  'GET',
  'POST',
  'PUT',
  'PATCH',
  'DELETE',
  'HEAD',
  'OPTIONS',
  'TRACE',
  'CONNECT',
];

enum _AuthType { none, bearer, basic }

/// Editor request `.http` bergaya Postman: composer method/URL/params/header/
/// body/auth, manajemen request, simpan balik ke file, panel respons, dan
/// riwayat persisten yang aman dari nilai rahasia.
class HttpClientScreen extends StatefulWidget {
  const HttpClientScreen({
    super.key,
    required this.title,
    required this.content,
    this.path,
  });

  final String title;
  final String content;
  final String? path;

  @override
  State<HttpClientScreen> createState() => _HttpClientScreenState();
}

class _HttpClientScreenState extends State<HttpClientScreen> {
  late HttpFileDocument _document;
  late final TextEditingController _nameController;
  late final TextEditingController _urlController;
  late final TextEditingController _bodyController;
  late final TextEditingController _authTokenController;
  late final TextEditingController _authUserController;
  late final TextEditingController _authPassController;

  int _selected = 0;
  int _composerTab = 0;
  int _responseTab = 0;
  int _idCounter = 0;
  String _method = 'GET';
  _AuthType _authType = _AuthType.none;
  List<_KVRow> _paramRows = <_KVRow>[];
  List<_KVRow> _headerRows = <_KVRow>[];
  bool _dirty = false;
  bool _canLeave = false;
  bool _sending = false;
  bool _saving = false;
  HttpHistoryEntry? _viewing;

  @override
  void initState() {
    super.initState();
    _document = HttpFileDocument.parse(widget.content);
    _nameController = TextEditingController();
    _urlController = TextEditingController();
    _bodyController = TextEditingController();
    _authTokenController = TextEditingController();
    _authUserController = TextEditingController();
    _authPassController = TextEditingController();
    if (_document.requests.isNotEmpty) {
      _applyTemplate(_document.requests.first, disposeOld: false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _bodyController.dispose();
    _authTokenController.dispose();
    _authUserController.dispose();
    _authPassController.dispose();
    for (final row in <_KVRow>[..._paramRows, ..._headerRows]) {
      row.dispose();
    }
    super.dispose();
  }

  void _disposeRowsAfterFrame(Iterable<_KVRow> rows) {
    final old = rows.toList(growable: false);
    if (old.isEmpty) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in old) {
        row.dispose();
      }
    });
  }

  void _applyTemplate(HttpRequestTemplate template, {bool disposeOld = true}) {
    final oldRows = <_KVRow>[..._paramRows, ..._headerRows];
    _nameController.text = template.name;
    _urlController.text = template.url;
    _bodyController.text = template.body;
    final method = template.method.toUpperCase();
    _method = _httpMethods.contains(method) ? method : 'GET';
    final parsed = splitHttpQuery(template.url);
    _paramRows = <_KVRow>[
      for (final param in parsed.params)
        _KVRow(key: param.key, value: param.value),
    ];
    _headerRows = <_KVRow>[
      for (final header in template.headers.entries)
        _KVRow(key: header.key, value: header.value),
    ];
    _detectAuth(template.headers);
    if (disposeOld) {
      _disposeRowsAfterFrame(oldRows);
    }
  }

  void _clearTemplate() {
    final oldRows = <_KVRow>[..._paramRows, ..._headerRows];
    _nameController.clear();
    _urlController.clear();
    _bodyController.clear();
    _authTokenController.clear();
    _authUserController.clear();
    _authPassController.clear();
    _method = 'GET';
    _authType = _AuthType.none;
    _paramRows = <_KVRow>[];
    _headerRows = <_KVRow>[];
    _disposeRowsAfterFrame(oldRows);
  }

  void _detectAuth(Map<String, String> headers) {
    _authType = _AuthType.none;
    _authTokenController.clear();
    _authUserController.clear();
    _authPassController.clear();
    String? authorization;
    for (final entry in headers.entries) {
      if (entry.key.trim().toLowerCase() == 'authorization') {
        authorization = entry.value;
        break;
      }
    }
    if (authorization == null) {
      return;
    }
    final bearer = RegExp(
      r'^Bearer\s+(.*)$',
      caseSensitive: false,
    ).firstMatch(authorization);
    if (bearer != null) {
      _authType = _AuthType.bearer;
      _authTokenController.text = bearer.group(1) ?? '';
      return;
    }
    final basic = RegExp(
      r'^Basic\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(authorization);
    if (basic != null) {
      try {
        final decoded = utf8.decode(base64Decode(basic.group(1)!.trim()));
        final colon = decoded.indexOf(':');
        if (colon >= 0) {
          _authType = _AuthType.basic;
          _authUserController.text = decoded.substring(0, colon);
          _authPassController.text = decoded.substring(colon + 1);
        }
      } catch (_) {
        // Header Basic manual yang bukan base64 valid dibiarkan di tab Headers.
      }
    }
  }

  Map<String, String> _collectHeaders() {
    final headers = <String, String>{};
    for (final row in _headerRows) {
      if (!row.enabled) {
        continue;
      }
      final key = row.keyController.text.trim();
      if (key.isEmpty) {
        continue;
      }
      headers[key] = row.valueController.text;
    }
    return headers;
  }

  HttpRequestTemplate _currentTemplate() {
    return HttpRequestTemplate(
      name: _nameController.text.trim(),
      method: _method,
      url: _urlController.text.trim(),
      headers: _collectHeaders(),
      body: _bodyController.text,
    );
  }

  void _syncDocument() {
    if (_document.requests.isEmpty ||
        _selected < 0 ||
        _selected >= _document.requests.length) {
      return;
    }
    _document = _document.updateRequest(_selected, _currentTemplate());
    _dirty = true;
    _canLeave = false;
  }

  void _syncDocumentIfPossible() {
    if (_document.requests.isNotEmpty) {
      _syncDocument();
    }
  }

  String _requestLabel(HttpRequestTemplate template, List<String> secrets) {
    final label = template.name.trim().isEmpty
        ? '${template.method} ${template.url}'
        : template.name;
    return maskHttpSecrets(label, secrets);
  }

  void _selectRequest(int value) {
    if (_sending ||
        value == _selected ||
        value < 0 ||
        value >= _document.requests.length) {
      return;
    }
    setState(() {
      _selected = value;
      _applyTemplate(_document.requests[value]);
      _viewing = null;
      _responseTab = 0;
    });
  }

  void _onNameChanged(String _) {
    setState(_syncDocument);
  }

  void _onUrlChanged(String value) {
    final parsed = splitHttpQuery(value);
    final oldRows = _paramRows;
    setState(() {
      _paramRows = <_KVRow>[
        for (final param in parsed.params)
          _KVRow(key: param.key, value: param.value),
      ];
      _disposeRowsAfterFrame(oldRows);
      _syncDocument();
    });
  }

  void _onMethodChanged(String? value) {
    if (value == null) {
      return;
    }
    setState(() {
      _method = value;
      _syncDocument();
    });
  }

  void _rebuildUrlFromParams() {
    final base = splitHttpQuery(_urlController.text).base;
    final params = <MapEntry<String, String>>[
      for (final row in _paramRows)
        if (row.enabled)
          MapEntry<String, String>(
            row.keyController.text.trim(),
            row.valueController.text,
          ),
    ];
    final built = buildHttpUrl(base, params);
    if (_urlController.text == built) {
      return;
    }
    _urlController.value = TextEditingValue(
      text: built,
      selection: TextSelection.collapsed(offset: built.length),
    );
  }

  void _onParamChanged() {
    setState(() {
      _rebuildUrlFromParams();
      _syncDocument();
    });
  }

  void _addParamRow() {
    setState(() {
      _paramRows = <_KVRow>[..._paramRows, _KVRow()];
    });
  }

  void _removeParamRow(_KVRow row) {
    setState(() {
      _paramRows = _paramRows.where((item) => !identical(item, row)).toList();
      _disposeRowsAfterFrame(<_KVRow>[row]);
      _rebuildUrlFromParams();
      _syncDocument();
    });
  }

  void _toggleParamRow(_KVRow row, bool enabled) {
    setState(() {
      row.enabled = enabled;
      _rebuildUrlFromParams();
      _syncDocument();
    });
  }

  void _onHeaderChanged() {
    setState(_syncDocument);
  }

  void _addHeaderRow() {
    setState(() {
      _headerRows = <_KVRow>[..._headerRows, _KVRow()];
    });
  }

  void _removeHeaderRow(_KVRow row) {
    setState(() {
      _headerRows = _headerRows.where((item) => !identical(item, row)).toList();
      _disposeRowsAfterFrame(<_KVRow>[row]);
      _syncDocument();
    });
  }

  void _toggleHeaderRow(_KVRow row, bool enabled) {
    setState(() {
      row.enabled = enabled;
      _syncDocument();
    });
  }

  void _onBodyChanged(String _) {
    setState(_syncDocument);
  }

  void _prettifyBody() {
    final pretty = prettyJsonBody(_bodyController.text);
    if (pretty == _bodyController.text) {
      return;
    }
    setState(() {
      _bodyController.text = pretty;
      _syncDocument();
    });
  }

  _KVRow? _findHeaderRow(String key) {
    final wanted = key.toLowerCase();
    for (final row in _headerRows) {
      if (row.keyController.text.trim().toLowerCase() == wanted) {
        return row;
      }
    }
    return null;
  }

  String? _authorizationHeaderValue() {
    final row = _findHeaderRow('authorization');
    if (row == null || !row.enabled) {
      return null;
    }
    return row.valueController.text;
  }

  void _setAuthorizationHeader(String? value) {
    final existing = _findHeaderRow('authorization');
    if (value == null) {
      if (existing != null) {
        _headerRows =
            _headerRows.where((item) => !identical(item, existing)).toList();
        _disposeRowsAfterFrame(<_KVRow>[existing]);
      }
      return;
    }
    if (existing != null) {
      existing.keyController.text = 'Authorization';
      existing.valueController.text = value;
      existing.enabled = true;
      return;
    }
    _headerRows = <_KVRow>[
      ..._headerRows,
      _KVRow(key: 'Authorization', value: value),
    ];
  }

  String _rawBasicToken() {
    return base64Encode(
      utf8.encode(
        '${_authUserController.text}:${_authPassController.text}',
      ),
    );
  }

  void _applyAuthHeader() {
    switch (_authType) {
      case _AuthType.none:
        _setAuthorizationHeader(null);
      case _AuthType.bearer:
        _setAuthorizationHeader('Bearer ${_authTokenController.text}');
      case _AuthType.basic:
        _setAuthorizationHeader('Basic ${_rawBasicToken()}');
    }
  }

  void _onAuthTypeChanged(_AuthType? type) {
    setState(() {
      _authType = type ?? _AuthType.none;
      if (_authType == _AuthType.none) {
        _authTokenController.clear();
        _authUserController.clear();
        _authPassController.clear();
      }
      _applyAuthHeader();
      _syncDocument();
    });
  }

  void _onBearerChanged(String _) {
    if (_authType != _AuthType.bearer) {
      return;
    }
    setState(() {
      _applyAuthHeader();
      _syncDocument();
    });
  }

  void _onBasicChanged(String _) {
    if (_authType != _AuthType.basic) {
      return;
    }
    setState(() {
      _applyAuthHeader();
      _syncDocument();
    });
  }

  String _uniqueName(String base) {
    final names =
        _document.requests.map((request) => request.name.trim()).toSet();
    if (!names.contains(base)) {
      return base;
    }
    var counter = 2;
    while (names.contains('$base $counter')) {
      counter++;
    }
    return '$base $counter';
  }

  void _addRequest() {
    _syncDocumentIfPossible();
    final name = _uniqueName('Request ${_document.requests.length + 1}');
    final template = HttpRequestTemplate(
      name: name,
      method: 'GET',
      url: '{{baseUrl}}/',
    );
    setState(() {
      _document = _document.addRequest(template);
      _selected = _document.requests.length - 1;
      _applyTemplate(template);
      _viewing = null;
      _responseTab = 0;
      _composerTab = 0;
      _dirty = true;
      _canLeave = false;
    });
  }

  void _duplicateRequest() {
    if (_document.requests.isEmpty) {
      return;
    }
    _syncDocumentIfPossible();
    final source = _document.requests[_selected];
    final baseName =
        source.name.trim().isEmpty ? 'Request' : source.name.trim();
    final copyName = _uniqueName(
      context.tr('{name} (salinan)', <String, Object?>{'name': baseName}),
    );
    final next = _document.duplicateRequest(_selected, newName: copyName);
    setState(() {
      _document = next;
      _selected = _selected + 1;
      _applyTemplate(next.requests[_selected]);
      _viewing = null;
      _responseTab = 0;
      _composerTab = 0;
      _dirty = true;
      _canLeave = false;
    });
  }

  Future<void> _renameRequest() async {
    if (_document.requests.isEmpty) {
      return;
    }
    final controller = TextEditingController(text: _nameController.text);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Ganti nama request')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: dialogContext.tr('Nama request'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(dialogContext.tr('Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(dialogContext.tr('Simpan')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) {
      return;
    }
    setState(() {
      _nameController.text = result.trim();
      _syncDocument();
    });
  }

  Future<void> _deleteRequest() async {
    if (_document.requests.isEmpty) {
      return;
    }
    final displayName = _requestLabel(
      _document.requests[_selected],
      const <String>[],
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          dialogContext.tr(
            'Hapus request "{name}"?',
            <String, Object?>{'name': displayName},
          ),
        ),
        content: Text(
          dialogContext.tr('Request akan dihapus dari file .http.'),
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
    setState(() {
      _document = _document.removeRequest(_selected);
      if (_document.requests.isEmpty) {
        _selected = 0;
        _clearTemplate();
      } else {
        _selected = _selected.clamp(0, _document.requests.length - 1);
        _applyTemplate(_document.requests[_selected]);
      }
      _viewing = null;
      _responseTab = 0;
      _dirty = true;
      _canLeave = false;
    });
  }

  Future<void> _openEnvironments() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const HttpEnvironmentsScreen(),
      ),
    );
  }

  Future<bool> _save() async {
    if (_saving) {
      return false;
    }
    final path = widget.path;
    if (path == null) {
      return false;
    }
    _syncDocumentIfPossible();
    setState(() {
      _saving = true;
    });
    try {
      final content = _document.serialize();
      await File(path).writeAsString(content, flush: true);
      if (!mounted) {
        return true;
      }
      setState(() {
        _saving = false;
        _dirty = false;
        _canLeave = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Request disimpan'))),
      );
      return true;
    } catch (error) {
      if (!mounted) {
        return false;
      }
      setState(() {
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Gagal menyimpan file: {error}', {'error': error}),
          ),
        ),
      );
      return false;
    }
  }

  Future<void> _confirmLeave() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Simpan perubahan?')),
        content: Text(
          dialogContext.tr('Perubahan request belum disimpan ke file .http.'),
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
      final saved = await _save();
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

  Future<void> _confirmClearHistory(HttpHistoryService service) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('Hapus semua riwayat request?')),
        content: Text(
          dialogContext.tr(
            'Semua riwayat request dan respons yang tersimpan akan dihapus.',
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
    if (confirmed != true) {
      return;
    }
    await service.clear();
    if (mounted && _viewing != null) {
      // Entri yang sedang dilihat tetap tampil sampai pengguna berpindah.
    }
  }

  Future<void> _send() async {
    if (_sending) {
      return;
    }
    final environmentService = context.read<HttpEnvironmentService>();
    final historyService = context.read<HttpHistoryService>();
    final environment = environmentService.active;
    final secrets = environmentService.activeSecrets;
    final variables = _document.variablesMap(
      environment: environmentService.activeVariables,
    );
    final template = _currentTemplate();
    var request = template.resolve(variables);
    if (_authType == _AuthType.basic) {
      final generated = 'Basic ${_rawBasicToken()}';
      if (_authorizationHeaderValue() == generated) {
        final user = substituteHttpVariables(
          _authUserController.text,
          variables,
        );
        final pass = substituteHttpVariables(
          _authPassController.text,
          variables,
        );
        final resolvedHeader =
            'Basic ${base64Encode(utf8.encode('$user:$pass'))}';
        final headers = <String, String>{
          for (final entry in request.headers.entries)
            if (entry.key.trim().toLowerCase() != 'authorization')
              entry.key: entry.value,
          'Authorization': resolvedHeader,
        };
        request = HttpRequestSpec(
          name: request.name,
          method: request.method,
          url: request.url,
          headers: headers,
          body: request.body,
        );
      }
    }
    setState(() {
      _sending = true;
    });
    final stopwatch = Stopwatch()..start();
    try {
      final response = await sendHttpRequest(request);
      stopwatch.stop();
      final entry = HttpHistoryEntry.create(
        id: '${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}',
        timestamp: DateTime.now(),
        name: request.name,
        method: request.method,
        url: request.url,
        requestHeaders: request.headers,
        requestBody: request.body,
        environmentName: environment?.name,
        duration: response.duration,
        secrets: secrets,
        statusCode: response.statusCode,
        reasonPhrase: response.reasonPhrase,
        bodyBytes: response.bodyBytes,
        truncated: response.truncated,
        contentType: response.contentType,
        responseIsText: response.isText,
        responseBody: response.body,
        responseHeaders: response.headers,
      );
      await historyService.add(entry);
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _viewing = entry;
        _responseTab = 0;
      });
    } catch (error) {
      stopwatch.stop();
      final entry = HttpHistoryEntry.create(
        id: '${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}',
        timestamp: DateTime.now(),
        name: request.name,
        method: request.method,
        url: request.url,
        requestHeaders: request.headers,
        requestBody: request.body,
        environmentName: environment?.name,
        duration: stopwatch.elapsed,
        secrets: secrets,
        responseIsText: false,
        error: error,
      );
      await historyService.add(entry);
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _viewing = entry;
        _responseTab = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final environmentService = context.watch<HttpEnvironmentService>();
    final historyService = context.watch<HttpHistoryService>();
    final active = environmentService.active;
    final secrets = environmentService.activeSecrets;
    final requests = _document.requests;
    final hasRequests =
        requests.isNotEmpty && _selected >= 0 && _selected < requests.length;
    final fileVariables = _document.fileVariables(
      environment: environmentService.activeVariables,
    );

    return PopScope<void>(
      canPop: _canLeave || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_confirmLeave());
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('HTTP client')),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 16, bottom: 8),
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
          ),
          actions: <Widget>[
            IconButton(
              tooltip: context.tr('Kelola environment'),
              icon: const Icon(Icons.tune),
              onPressed: _sending ? null : _openEnvironments,
            ),
            IconButton(
              tooltip: context.tr('Simpan file'),
              icon: Icon(_dirty ? Icons.save : Icons.save_outlined),
              onPressed: (!_dirty || _sending || _saving || widget.path == null)
                  ? null
                  : () => unawaited(_save()),
            ),
          ],
        ),
        body: !hasRequests
            ? _EmptyRequests(title: widget.title, onCreate: _addRequest)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: environmentService.activeId ?? _noEnvironment,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: context.tr('Environment'),
                            helperText: context.tr(
                              'Environment menimpa variabel file',
                            ),
                            border: const OutlineInputBorder(),
                          ),
                          items: <DropdownMenuItem<String>>[
                            DropdownMenuItem<String>(
                              value: _noEnvironment,
                              child: Text(context.tr('Tanpa environment')),
                            ),
                            for (final environment
                                in environmentService.environments)
                              DropdownMenuItem<String>(
                                value: environment.id,
                                child: Text(environment.name),
                              ),
                          ],
                          onChanged: _sending
                              ? null
                              : (value) async {
                                  await environmentService.setActive(
                                    value == _noEnvironment ? null : value,
                                  );
                                },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (active != null &&
                      active.variables.isNotEmpty) ...<Widget>[
                    Text(
                      context.tr('Variabel environment'),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final variable in active.variables)
                          Chip(
                            label: Text(
                              '${variable.name} = '
                              '${variable.secret ? _secretLabel(variable.value) : variable.value}',
                              style: theme.textTheme.bodySmall,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (fileVariables.isNotEmpty) ...<Widget>[
                    Text(
                      context.tr('Variabel file'),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final variable in fileVariables)
                          Chip(
                            label: Text(
                              '${variable.name} = '
                              '${maskHttpSecrets(variable.value, secrets)}',
                              style: theme.textTheme.bodySmall,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: _selected,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: context.tr('Request'),
                            border: const OutlineInputBorder(),
                          ),
                          items: <DropdownMenuItem<int>>[
                            for (var i = 0; i < requests.length; i++)
                              DropdownMenuItem<int>(
                                value: i,
                                child: Text(
                                  _requestLabel(requests[i], secrets),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: _sending
                              ? null
                              : (value) {
                                  if (value != null) {
                                    _selectRequest(value);
                                  }
                                },
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('Request baru'),
                        icon: const Icon(Icons.add),
                        onPressed: _sending ? null : _addRequest,
                      ),
                      PopupMenuButton<String>(
                        tooltip: context.tr('Kelola request'),
                        icon: const Icon(Icons.more_vert),
                        enabled: !_sending,
                        onSelected: (value) {
                          switch (value) {
                            case 'duplicate':
                              _duplicateRequest();
                            case 'rename':
                              unawaited(_renameRequest());
                            case 'delete':
                              unawaited(_deleteRequest());
                          }
                        },
                        itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                          PopupMenuItem<String>(
                            value: 'duplicate',
                            child: Text(menuContext.tr('Duplikat request')),
                          ),
                          PopupMenuItem<String>(
                            value: 'rename',
                            child: Text(menuContext.tr('Ganti nama request')),
                          ),
                          PopupMenuItem<String>(
                            value: 'delete',
                            child: Text(menuContext.tr('Hapus request')),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          TextField(
                            controller: _nameController,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: context.tr('Nama request'),
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: _onNameChanged,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              SizedBox(
                                width: 114,
                                child: DropdownButtonFormField<String>(
                                  value: _method,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    labelText: context.tr('Method'),
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 12,
                                    ),
                                  ),
                                  items: <DropdownMenuItem<String>>[
                                    for (final method in _httpMethods)
                                      DropdownMenuItem<String>(
                                        value: method,
                                        child: Text(
                                          method,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                  onChanged: _sending ? null : _onMethodChanged,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _urlController,
                                  keyboardType: TextInputType.url,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontFamily: 'monospace',
                                  ),
                                  decoration: InputDecoration(
                                    labelText: context.tr('URL'),
                                    hintText: 'https://example.com/api',
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  onChanged: _onUrlChanged,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: <Widget>[
                              ChoiceChip(
                                label: Text(context.tr('Params')),
                                selected: _composerTab == 0,
                                onSelected: (_) =>
                                    setState(() => _composerTab = 0),
                              ),
                              ChoiceChip(
                                label: Text(context.tr('Headers')),
                                selected: _composerTab == 1,
                                onSelected: (_) =>
                                    setState(() => _composerTab = 1),
                              ),
                              ChoiceChip(
                                label: Text(context.tr('Body')),
                                selected: _composerTab == 2,
                                onSelected: (_) =>
                                    setState(() => _composerTab = 2),
                              ),
                              ChoiceChip(
                                label: Text(context.tr('Auth')),
                                selected: _composerTab == 3,
                                onSelected: (_) =>
                                    setState(() => _composerTab = 3),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (_composerTab == 0) _buildParamsTab(context),
                          if (_composerTab == 1) _buildHeadersTab(context),
                          if (_composerTab == 2) _buildBodyTab(context),
                          if (_composerTab == 3) _buildAuthTab(context),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _sending ? null : _send,
                            icon: _sending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.send),
                            label: Text(
                              context.tr(
                                _sending ? 'Mengirim…' : 'Kirim request',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_sending) ...<Widget>[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                    const SizedBox(height: 6),
                    Text(
                      context.tr('Menunggu respons…'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  if (_viewing != null) ...<Widget>[
                    const SizedBox(height: 16),
                    _ResponsePanel(
                      entry: _viewing!,
                      tab: _responseTab,
                      onTabChanged: (value) {
                        setState(() => _responseTab = value);
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  _HistoryCard(
                    entries: historyService.entries,
                    selectedId: _viewing?.id,
                    onSelect: (entry) {
                      setState(() {
                        _viewing = entry;
                        _responseTab = 0;
                      });
                    },
                    onClear: () => unawaited(
                      _confirmClearHistory(historyService),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildParamsTab(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_paramRows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              context.tr('Belum ada parameter query.'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        for (final row in _paramRows)
          _KeyValueEditorRow(
            row: row,
            keyHint: context.tr('Key'),
            valueHint: context.tr('Value'),
            onChanged: _onParamChanged,
            onToggle: (value) => _toggleParamRow(row, value),
            onRemove: () => _removeParamRow(row),
          ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _addParamRow,
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.tr('Tambah parameter')),
          ),
        ),
      ],
    );
  }

  Widget _buildHeadersTab(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_headerRows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              context.tr('Belum ada header.'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        for (final row in _headerRows)
          _KeyValueEditorRow(
            row: row,
            keyHint: context.tr('Header'),
            valueHint: context.tr('Value'),
            onChanged: _onHeaderChanged,
            onToggle: (value) => _toggleHeaderRow(row, value),
            onRemove: () => _removeHeaderRow(row),
          ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _addHeaderRow,
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.tr('Tambah header')),
          ),
        ),
      ],
    );
  }

  Widget _buildBodyTab(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _bodyController,
          minLines: 5,
          maxLines: 12,
          keyboardType: TextInputType.multiline,
          style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
          decoration: InputDecoration(
            labelText: context.tr('Body'),
            alignLabelWithHint: true,
            hintText: '{\n  "key": "value"\n}',
            border: const OutlineInputBorder(),
          ),
          onChanged: _onBodyChanged,
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _prettifyBody,
            icon: const Icon(Icons.auto_fix_high, size: 18),
            label: Text(context.tr('Rapikan JSON')),
          ),
        ),
      ],
    );
  }

  Widget _buildAuthTab(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DropdownButtonFormField<_AuthType>(
          value: _authType,
          decoration: InputDecoration(
            labelText: context.tr('Auth'),
            border: const OutlineInputBorder(),
          ),
          items: <DropdownMenuItem<_AuthType>>[
            DropdownMenuItem<_AuthType>(
              value: _AuthType.none,
              child: Text(context.tr('Tanpa auth')),
            ),
            DropdownMenuItem<_AuthType>(
              value: _AuthType.bearer,
              child: Text(context.tr('Bearer token')),
            ),
            DropdownMenuItem<_AuthType>(
              value: _AuthType.basic,
              child: Text(context.tr('Basic auth')),
            ),
          ],
          onChanged: _onAuthTypeChanged,
        ),
        const SizedBox(height: 10),
        if (_authType == _AuthType.none) ...<Widget>[
          Text(
            context.tr('Tidak memakai Authorization.'),
            style: theme.textTheme.bodySmall,
          ),
          if (_authorizationHeaderValue() != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              context.tr(
                'Header Authorization manual tetap dipakai dari tab Headers.',
              ),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ] else if (_authType == _AuthType.bearer) ...<Widget>[
          TextField(
            controller: _authTokenController,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: context.tr('Token'),
              hintText: '{{token}}',
              helperText: context.tr('Dikirim sebagai Authorization: Bearer …'),
              border: const OutlineInputBorder(),
            ),
            onChanged: _onBearerChanged,
          ),
        ] else ...<Widget>[
          TextField(
            controller: _authUserController,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: context.tr('Username'),
              border: const OutlineInputBorder(),
            ),
            onChanged: _onBasicChanged,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _authPassController,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: context.tr('Password'),
              border: const OutlineInputBorder(),
            ),
            onChanged: _onBasicChanged,
          ),
          const SizedBox(height: 6),
          Text(
            context.tr(
              'Dikirim sebagai Authorization: Basic (base64). Variabel '
              '{{nama}} di username/password diselesaikan saat dikirim.',
            ),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  String _secretLabel(String value) =>
      value.isEmpty ? context.tr('(kosong)') : '••••••';
}

class _KVRow {
  _KVRow({String key = '', String value = ''})
      : keyController = TextEditingController(text: key),
        valueController = TextEditingController(text: value);

  final TextEditingController keyController;
  final TextEditingController valueController;
  bool enabled = true;

  void dispose() {
    keyController.dispose();
    valueController.dispose();
  }
}

class _KeyValueEditorRow extends StatelessWidget {
  const _KeyValueEditorRow({
    required this.row,
    required this.keyHint,
    required this.valueHint,
    required this.onChanged,
    required this.onToggle,
    required this.onRemove,
  });

  final _KVRow row;
  final String keyHint;
  final String valueHint;
  final VoidCallback onChanged;
  final ValueChanged<bool> onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final decoration = InputDecoration(
      hintText: '',
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      border: const OutlineInputBorder(),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 32,
            child: Checkbox(
              value: row.enabled,
              onChanged: (value) => onToggle(value ?? true),
            ),
          ),
          Expanded(
            flex: 2,
            child: TextField(
              controller: row.keyController,
              autocorrect: false,
              enableSuggestions: false,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
              decoration: decoration.copyWith(hintText: keyHint),
              onChanged: (_) => onChanged(),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 3,
            child: TextField(
              controller: row.valueController,
              autocorrect: false,
              enableSuggestions: false,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
              decoration: decoration.copyWith(hintText: valueHint),
              onChanged: (_) => onChanged(),
            ),
          ),
          IconButton(
            tooltip: context.tr('Hapus'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 18),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _ResponsePanel extends StatelessWidget {
  const _ResponsePanel({
    required this.entry,
    required this.tab,
    required this.onTabChanged,
  });

  final HttpHistoryEntry entry;
  final int tab;
  final ValueChanged<int> onTabChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusCode = entry.statusCode;
    final color = entry.isError
        ? Colors.red
        : entry.isSuccess
            ? Colors.green
            : (statusCode ?? 0) >= 500
                ? Colors.red
                : Colors.orange;
    final statusLabel = entry.isError
        ? context.tr('Gagal')
        : '${statusCode ?? '-'} ${entry.reasonPhrase}'.trim();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    statusLabel,
                    style: theme.textTheme.labelLarge?.copyWith(color: color),
                  ),
                ),
                const Spacer(),
                Text(
                  '${entry.durationMs} ms',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(width: 10),
                Text(
                  formatByteSize(entry.bodyBytes),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            if (entry.error != null) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  entry.error!,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ],
            if (entry.truncated) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                context.tr(
                  'Respons dipotong agar aplikasi tetap ringan '
                  '({size} ditampilkan)',
                  {'size': formatByteSize(entry.bodyBytes)},
                ),
                style:
                    theme.textTheme.bodySmall?.copyWith(color: Colors.orange),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                ChoiceChip(
                  label: Text(context.tr('Pretty')),
                  selected: tab == 0,
                  onSelected: (_) => onTabChanged(0),
                ),
                ChoiceChip(
                  label: Text(context.tr('Raw')),
                  selected: tab == 1,
                  onSelected: (_) => onTabChanged(1),
                ),
                ChoiceChip(
                  label: Text(context.tr('Headers')),
                  selected: tab == 2,
                  onSelected: (_) => onTabChanged(2),
                ),
                ChoiceChip(
                  label: Text(context.tr('Request')),
                  selected: tab == 3,
                  onSelected: (_) => onTabChanged(3),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (tab == 0) ...<Widget>[
              _bodySection(
                context,
                text: entry.responseIsText
                    ? prettyJsonBody(entry.responseBody)
                    : '',
                copyLabel: context.tr('Salin body'),
              ),
            ] else if (tab == 1) ...<Widget>[
              _bodySection(
                context,
                text: entry.responseBody,
                copyLabel: context.tr('Salin body'),
              ),
            ] else if (tab == 2) ...<Widget>[
              if (entry.responseHeaders.isEmpty)
                Text(
                  context.tr('(kosong)'),
                  style: theme.textTheme.bodySmall,
                )
              else
                for (final header in entry.responseHeaders.entries)
                  SelectableText(
                    '${header.key}: ${header.value}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
            ] else ...<Widget>[
              Row(
                children: <Widget>[
                  _MethodBadge(method: entry.method),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SelectableText(
                      entry.url,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ],
              ),
              if (entry.environmentName != null) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  context.tr('Environment: {name}', {
                    'name': entry.environmentName,
                  }),
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 8),
              for (final header in entry.requestHeaders.entries)
                SelectableText(
                  '${header.key}: ${header.value}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
              if (entry.requestBody.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  context.tr('Body'),
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 4),
                _MonospaceBox(text: entry.requestBody),
              ],
              const SizedBox(height: 8),
              Text(
                context.tr('Nilai rahasia disamarkan di riwayat request.'),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bodySection(
    BuildContext context, {
    required String text,
    required String copyLabel,
  }) {
    final theme = Theme.of(context);
    if (!entry.responseIsText) {
      return Text(
        context.tr(
          'Respons biner tidak ditampilkan ({size})',
          {'size': formatByteSize(entry.bodyBytes)},
        ),
        style: theme.textTheme.bodySmall,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(context.tr('Body'), style: theme.textTheme.titleSmall),
            const Spacer(),
            IconButton(
              tooltip: copyLabel,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.copy, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: text));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(context.tr('Body disalin'))),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 4),
        _MonospaceBox(text: text),
      ],
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.entries,
    required this.selectedId,
    required this.onSelect,
    required this.onClear,
  });

  final List<HttpHistoryEntry> entries;
  final String? selectedId;
  final ValueChanged<HttpHistoryEntry> onSelect;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        leading: const Icon(Icons.history),
        title: Text(
          context.tr('Riwayat request ({count})', {'count': entries.length}),
        ),
        subtitle: entries.isEmpty
            ? Text(context.tr('Belum ada riwayat request.'))
            : null,
        children: <Widget>[
          if (entries.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onClear,
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: Text(context.tr('Hapus riwayat')),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                context.tr('Request yang dikirim akan tersimpan di sini.'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          for (final entry in entries)
            ListTile(
              dense: true,
              selected: entry.id == selectedId,
              leading: _MethodBadge(method: entry.method),
              title: Text(
                entry.name.isEmpty
                    ? '${entry.method} ${entry.url}'
                    : entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${entry.isError ? context.tr('Gagal') : '${entry.statusCode ?? '-'} ${entry.reasonPhrase}'.trim()}'
                ' · ${entry.durationMs} ms'
                '${entry.environmentName == null ? '' : ' · ${entry.environmentName}'}'
                ' · ${_formatHistoryTime(entry.timestamp)}',
              ),
              onTap: () => onSelect(entry),
            ),
        ],
      ),
    );
  }
}

String _formatHistoryTime(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)} '
      '${two(local.hour)}:${two(local.minute)}';
}

class _MonospaceBox extends StatelessWidget {
  const _MonospaceBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SelectableText(
          text.isEmpty ? context.tr('(kosong)') : text,
          style: theme.textTheme.bodySmall?.copyWith(
            fontFamily: 'monospace',
          ),
        ),
      ),
    );
  }
}

class _MethodBadge extends StatelessWidget {
  const _MethodBadge({required this.method});

  final String method;

  @override
  Widget build(BuildContext context) {
    final color = switch (method) {
      'GET' => Colors.blue,
      'POST' => Colors.green,
      'PUT' || 'PATCH' => Colors.orange,
      'DELETE' => Colors.red,
      _ => Colors.purple,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        method,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _EmptyRequests extends StatelessWidget {
  const _EmptyRequests({required this.title, required this.onCreate});

  final String title;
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
            Icon(Icons.http, size: 64, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              context.tr('Belum ada request di {name}', {'name': title}),
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              '@baseUrl = https://contoh.com\n\n'
              '### Ambil data\n'
              'GET {{baseUrl}}/api/data\n'
              'Accept: application/json',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              context.tr(
                'Tulis request seperti contoh di atas, pisahkan antar '
                'request dengan ###.',
              ),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: Text(context.tr('Request baru')),
            ),
          ],
        ),
      ),
    );
  }
}
