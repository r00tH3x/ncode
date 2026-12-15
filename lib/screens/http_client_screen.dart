import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/http_file.dart';
import '../core/i18n.dart';
import '../core/large_file.dart' show formatByteSize;
import '../services/http_client_service.dart';

/// Layar untuk memilih dan menjalankan request dari file `.http`.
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
  late HttpFile _file;
  int _selected = 0;
  bool _sending = false;
  HttpResponseData? _response;
  Object? _error;
  final List<_HttpExchange> _history = <_HttpExchange>[];

  @override
  void initState() {
    super.initState();
    _file = HttpFile.parse(widget.content);
  }

  HttpRequestSpec? get _request {
    if (_selected < 0 || _selected >= _file.requests.length) {
      return null;
    }
    return _file.requests[_selected];
  }

  Future<void> _send() async {
    final request = _request;
    if (request == null || _sending) {
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final response = await sendHttpRequest(request);
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _response = response;
        _history.insert(
          0,
          _HttpExchange(request: request, response: response),
        );
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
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
      ),
      body: _file.requests.isEmpty
          ? _EmptyRequests(title: widget.title)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: <Widget>[
                if (_file.variables.isNotEmpty) ...<Widget>[
                  Text(
                    context.tr('Variabel'),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final variable in _file.variables)
                        Chip(
                          label: Text(
                            '${variable.name} = ${variable.value}',
                            style: theme.textTheme.bodySmall,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
                DropdownButtonFormField<int>(
                  value: _selected,
                  decoration: InputDecoration(
                    labelText: context.tr('Request'),
                    border: const OutlineInputBorder(),
                  ),
                  items: <DropdownMenuItem<int>>[
                    for (var i = 0; i < _file.requests.length; i++)
                      DropdownMenuItem<int>(
                        value: i,
                        child: Text(
                          _file.requests[i].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _sending
                      ? null
                      : (value) {
                          if (value == null) {
                            return;
                          }
                          setState(() {
                            _selected = value;
                            _response = null;
                            _error = null;
                          });
                        },
                ),
                const SizedBox(height: 12),
                _RequestSummary(request: _request!),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                  label: Text(
                    context.tr(_sending ? 'Mengirim…' : 'Kirim request'),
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
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 14),
                  _ErrorCard(error: _error!),
                ],
                if (_response != null) ...<Widget>[
                  const SizedBox(height: 16),
                  _ResponseCard(response: _response!),
                ],
                if (_history.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  _HistoryCard(
                    history: _history,
                    onSelect: (response) {
                      setState(() {
                        _response = response;
                        _error = null;
                      });
                    },
                  ),
                ],
              ],
            ),
    );
  }
}

class _HttpExchange {
  const _HttpExchange({required this.request, required this.response});

  final HttpRequestSpec request;
  final HttpResponseData response;
}

class _RequestSummary extends StatelessWidget {
  const _RequestSummary({required this.request});

  final HttpRequestSpec request;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              _MethodBadge(method: request.method),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  request.url,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          if (request.headers.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            for (final entry in request.headers.entries)
              Text(
                '${entry.key}: ${entry.value}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
          ],
          if (request.hasBody) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              context.tr('Body'),
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: 4),
            Text(
              prettyJsonBody(request.body),
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResponseCard extends StatelessWidget {
  const _ResponseCard({required this.response});

  final HttpResponseData response;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = response.isSuccess
        ? Colors.green
        : response.statusCode >= 500
            ? Colors.red
            : Colors.orange;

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
                    '${response.statusCode} ${response.reasonPhrase}',
                    style: theme.textTheme.labelLarge?.copyWith(color: color),
                  ),
                ),
                const Spacer(),
                Text(
                  '${response.duration.inMilliseconds} ms',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(width: 10),
                Text(
                  formatByteSize(response.bodyBytes),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            if (response.truncated) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                context.tr(
                  'Respons dipotong agar aplikasi tetap ringan '
                  '({size} ditampilkan)',
                  {'size': formatByteSize(response.bodyBytes)},
                ),
                style:
                    theme.textTheme.bodySmall?.copyWith(color: Colors.orange),
              ),
            ],
            const SizedBox(height: 10),
            _Section(
              title: context.tr('Body'),
              trailing: response.isText
                  ? IconButton(
                      tooltip: context.tr('Salin body'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: response.displayBody),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(context.tr('Body disalin')),
                          ),
                        );
                      },
                    )
                  : null,
              child: response.isText
                  ? _MonospaceBox(text: response.displayBody)
                  : Text(
                      context.tr(
                        'Respons biner tidak ditampilkan ({size})',
                        {'size': formatByteSize(response.bodyBytes)},
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
            ),
            const SizedBox(height: 8),
            _Section(
              title: '${context.tr('Headers')} (${response.headers.length})',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final entry in response.headers.entries)
                    Text(
                      '${entry.key}: ${entry.value.join(', ')}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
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

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.trailing});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(title, style: theme.textTheme.titleSmall),
            const Spacer(),
            if (trailing != null) trailing!,
          ],
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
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
          text.isEmpty ? '(kosong)' : text,
          style: theme.textTheme.bodySmall?.copyWith(
            fontFamily: 'monospace',
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.history, required this.onSelect});

  final List<_HttpExchange> history;
  final ValueChanged<HttpResponseData> onSelect;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        leading: const Icon(Icons.history),
        title: Text(
          context.tr('Riwayat sesi ({count})', {'count': history.length}),
        ),
        children: <Widget>[
          for (final exchange in history)
            ListTile(
              dense: true,
              leading: _MethodBadge(method: exchange.request.method),
              title: Text(exchange.request.name),
              subtitle: Text(
                '${exchange.response.statusCode} · '
                '${exchange.response.duration.inMilliseconds} ms',
              ),
              onTap: () => onSelect(exchange.response),
            ),
        ],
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

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.error_outline, color: scheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$error',
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyRequests extends StatelessWidget {
  const _EmptyRequests({required this.title});

  final String title;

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
          ],
        ),
      ),
    );
  }
}
