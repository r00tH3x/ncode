/// Model riwayat request HTTP yang aman disimpan di preferensi aplikasi.
///
/// Nilai rahasia environment disamarkan sebelum masuk riwayat, dan body
/// respons dibatasi ukurannya supaya daftar riwayat tetap ringan. Modul ini
/// murni (tanpa I/O) sehingga bisa diuji tanpa SharedPreferences.
library;

import 'dart:convert';

import 'http_environment.dart';

/// Jumlah maksimum entri riwayat yang disimpan.
const int kHttpHistoryMaxEntries = 50;

/// Batas ukuran teks yang disimpan per body di riwayat.
const int kHttpHistoryBodyLimit = 64 * 1024;

class HttpHistoryEntry {
  const HttpHistoryEntry({
    required this.id,
    required this.timestamp,
    required this.name,
    required this.method,
    required this.url,
    required this.requestHeaders,
    required this.requestBody,
    required this.environmentName,
    required this.durationMs,
    required this.bodyBytes,
    required this.truncated,
    required this.responseIsText,
    required this.responseBody,
    required this.responseHeaders,
    this.statusCode,
    this.reasonPhrase = '',
    this.contentType,
    this.error,
  });

  final String id;
  final DateTime timestamp;
  final String name;
  final String method;
  final String url;

  /// Header request yang sudah disamarkan dari nilai rahasia.
  final Map<String, String> requestHeaders;

  /// Body request yang sudah disamarkan dari nilai rahasia.
  final String requestBody;
  final String? environmentName;
  final int? statusCode;
  final String reasonPhrase;
  final int durationMs;
  final int bodyBytes;

  /// Body dipotong, baik oleh batas ukuran respons maupun batas riwayat.
  final bool truncated;
  final String? contentType;

  /// `false` kalau respons berupa data biner.
  final bool responseIsText;

  /// Body respons yang sudah disamarkan dan dibatasi ukurannya.
  final String responseBody;

  /// Header respons yang sudah disamarkan.
  final Map<String, String> responseHeaders;

  /// Pesan kesalahan kalau request gagal (tidak ada respons HTTP).
  final String? error;

  bool get isError => error != null;

  bool get isSuccess =>
      statusCode != null && statusCode! >= 200 && statusCode! < 300;

  /// Membuat entri riwayat dari hasil request, menyamarkan semua nilai
  /// [secrets] dan memotong body yang terlalu besar.
  static HttpHistoryEntry create({
    required String id,
    required DateTime timestamp,
    required String name,
    required String method,
    required String url,
    required Map<String, String> requestHeaders,
    required String requestBody,
    required String? environmentName,
    required Duration duration,
    required Iterable<String> secrets,
    int? statusCode,
    String reasonPhrase = '',
    int bodyBytes = 0,
    bool truncated = false,
    String? contentType,
    bool responseIsText = true,
    String responseBody = '',
    Map<String, List<String>> responseHeaders = const <String, List<String>>{},
    Object? error,
  }) {
    String mask(String text) => maskHttpSecrets(text, secrets);
    String maskHeader(String name, String value) {
      final masked = mask(value);
      final lower = name.trim().toLowerCase();
      if (lower == 'authorization' || lower == 'proxy-authorization') {
        // Token literal yang tidak berasal dari environment juga tidak boleh
        // ikut tersimpan mentah di riwayat. Pertahankan nama skemanya saja.
        final space = masked.indexOf(' ');
        if (space > 0) {
          return '${masked.substring(0, space)} ••••••';
        }
        return '••••••';
      }
      return masked;
    }

    final maskedHeaders = <String, String>{
      for (final entry in requestHeaders.entries)
        entry.key: maskHeader(entry.key, entry.value),
    };
    final maskedResponseHeaders = <String, String>{
      for (final entry in responseHeaders.entries)
        entry.key: mask(entry.value.join(', ')),
    };
    final maskedResponseBody = responseIsText ? mask(responseBody) : '';
    final storedBody = _capBody(maskedResponseBody);
    final capped = storedBody.length != maskedResponseBody.length;
    return HttpHistoryEntry(
      id: id,
      timestamp: timestamp,
      name: mask(name),
      method: method,
      url: mask(url),
      requestHeaders: Map<String, String>.unmodifiable(maskedHeaders),
      requestBody: mask(requestBody),
      environmentName: environmentName,
      statusCode: statusCode,
      reasonPhrase: reasonPhrase,
      durationMs: duration.inMilliseconds,
      bodyBytes: bodyBytes,
      truncated: truncated || capped,
      contentType: contentType,
      responseIsText: responseIsText,
      responseBody: storedBody,
      responseHeaders: Map<String, String>.unmodifiable(maskedResponseHeaders),
      error: error == null ? null : mask('$error'),
    );
  }

  static String _capBody(String text) {
    if (text.length <= kHttpHistoryBodyLimit) {
      return text;
    }
    var end = kHttpHistoryBodyLimit;
    // Jangan memotong di tengah pasangan surrogate UTF-16.
    if (end > 0) {
      final unit = text.codeUnitAt(end - 1);
      if (unit >= 0xD800 && unit <= 0xDBFF) {
        end--;
      }
    }
    return text.substring(0, end);
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'name': name,
        'method': method,
        'url': url,
        'requestHeaders': requestHeaders,
        'requestBody': requestBody,
        'environmentName': environmentName,
        'statusCode': statusCode,
        'reasonPhrase': reasonPhrase,
        'durationMs': durationMs,
        'bodyBytes': bodyBytes,
        'truncated': truncated,
        'contentType': contentType,
        'responseIsText': responseIsText,
        'responseBody': responseBody,
        'responseHeaders': responseHeaders,
        'error': error,
      };

  static HttpHistoryEntry? fromJson(Map<String, Object?> json) {
    final id = '${json['id'] ?? ''}';
    final timestampRaw = '${json['timestamp'] ?? ''}';
    final timestamp = DateTime.tryParse(timestampRaw);
    if (id.isEmpty || timestamp == null) {
      return null;
    }
    Map<String, String> stringMap(Object? value) {
      final result = <String, String>{};
      if (value is Map) {
        for (final entry in value.entries) {
          result['${entry.key}'] = '${entry.value ?? ''}';
        }
      }
      return result;
    }

    return HttpHistoryEntry(
      id: id,
      timestamp: timestamp,
      name: '${json['name'] ?? ''}',
      method: '${json['method'] ?? 'GET'}',
      url: '${json['url'] ?? ''}',
      requestHeaders: Map<String, String>.unmodifiable(
        stringMap(json['requestHeaders']),
      ),
      requestBody: '${json['requestBody'] ?? ''}',
      environmentName: json['environmentName']?.toString(),
      statusCode: json['statusCode'] is num
          ? (json['statusCode'] as num).toInt()
          : null,
      reasonPhrase: '${json['reasonPhrase'] ?? ''}',
      durationMs:
          json['durationMs'] is num ? (json['durationMs'] as num).toInt() : 0,
      bodyBytes:
          json['bodyBytes'] is num ? (json['bodyBytes'] as num).toInt() : 0,
      truncated: json['truncated'] == true,
      contentType: json['contentType']?.toString(),
      responseIsText: json['responseIsText'] != false,
      responseBody: '${json['responseBody'] ?? ''}',
      responseHeaders: Map<String, String>.unmodifiable(
        stringMap(json['responseHeaders']),
      ),
      error: json['error']?.toString(),
    );
  }
}

String encodeHttpHistory(List<HttpHistoryEntry> entries) {
  return jsonEncode(<Object?>[
    for (final entry in entries) entry.toJson(),
  ]);
}

List<HttpHistoryEntry> decodeHttpHistory(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return const <HttpHistoryEntry>[];
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return const <HttpHistoryEntry>[];
    }
    final entries = <HttpHistoryEntry>[];
    for (final item in decoded) {
      if (item is Map) {
        final entry = HttpHistoryEntry.fromJson(
          Map<String, Object?>.from(item),
        );
        if (entry != null) {
          entries.add(entry);
        }
      }
    }
    return entries;
  } catch (_) {
    return const <HttpHistoryEntry>[];
  }
}
