/// Menjalankan request `.http` memakai `dart:io` (tanpa paket tambahan).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/http_file.dart';

/// Kesalahan yang enak ditampilkan ke pengguna.
class HttpRequestException implements Exception {
  const HttpRequestException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Data respons HTTP untuk ditampilkan di UI.
class HttpResponseData {
  const HttpResponseData({
    required this.statusCode,
    required this.reasonPhrase,
    required this.headers,
    required this.body,
    required this.bodyBytes,
    required this.truncated,
    required this.duration,
    required this.contentType,
  });

  final int statusCode;
  final String reasonPhrase;
  final Map<String, List<String>> headers;
  final String body;
  final int bodyBytes;
  final bool truncated;
  final Duration duration;
  final String? contentType;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;

  bool get isText {
    final mime = contentType?.toLowerCase();
    if (mime == null || mime.isEmpty) {
      return true;
    }
    return mime.startsWith('text/') ||
        mime.contains('json') ||
        mime.contains('xml') ||
        mime.contains('javascript') ||
        mime.contains('x-www-form-urlencoded') ||
        mime.contains('graphql');
  }

  /// Body yang sudah dirapikan kalau JSON.
  String get displayBody => isText ? prettyJsonBody(body) : '';
}

/// Mengirim [request] dan menunggu seluruh respons.
///
/// [maxBodyBytes] membatasi ukuran body yang disimpan untuk ditampilkan;
/// sisa respons dibuang supaya memori tetap aman. Melempar
/// [HttpRequestException] untuk URL tidak valid, koneksi gagal, atau timeout.
Future<HttpResponseData> sendHttpRequest(
  HttpRequestSpec request, {
  Duration timeout = const Duration(seconds: 30),
  int maxBodyBytes = 1024 * 1024,
}) async {
  final uri = Uri.tryParse(request.url);
  if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
    throw HttpRequestException('URL tidak valid: ${request.url}');
  }

  final client = HttpClient()..connectionTimeout = timeout;
  final stopwatch = Stopwatch()..start();
  try {
    final httpRequest =
        await client.openUrl(request.method, uri).timeout(timeout);

    for (final entry in request.headers.entries) {
      try {
        httpRequest.headers.set(entry.key, entry.value);
      } catch (error) {
        throw HttpRequestException(
          'Header "${entry.key}" tidak bisa dipakai: $error',
        );
      }
    }

    if (request.hasBody) {
      httpRequest.write(request.body);
    }

    final response = await httpRequest.close().timeout(timeout);
    final builder = BytesBuilder(copy: false);
    var truncated = false;

    await for (final chunk in response.timeout(timeout)) {
      if (builder.length + chunk.length > maxBodyBytes) {
        final take = maxBodyBytes - builder.length;
        if (take > 0) {
          builder.add(chunk.sublist(0, take));
        }
        truncated = true;
        break;
      }
      builder.add(chunk);
    }

    // Kalau body dipotong, koneksi ditutup paksa lewat `client.close` di
    // finally supaya sisa respons tidak perlu diunduh seluruhnya.

    stopwatch.stop();
    final bytes = builder.takeBytes();
    final contentType = response.headers.contentType?.mimeType;
    final headers = <String, List<String>>{};
    response.headers.forEach((name, values) {
      headers[name] = List<String>.unmodifiable(values);
    });

    return HttpResponseData(
      statusCode: response.statusCode,
      reasonPhrase: response.reasonPhrase,
      headers: headers,
      body: utf8.decode(bytes, allowMalformed: true),
      bodyBytes: bytes.length,
      truncated: truncated,
      duration: stopwatch.elapsed,
      contentType: contentType,
    );
  } on TimeoutException {
    throw HttpRequestException(
      'Waktu habis setelah ${timeout.inSeconds} detik',
    );
  } on SocketException catch (error) {
    throw HttpRequestException('Tidak bisa terhubung: ${error.message}');
  } on HttpException catch (error) {
    throw HttpRequestException('Request gagal: ${error.message}');
  } on HandshakeException catch (error) {
    throw HttpRequestException('TLS gagal: ${error.message}');
  } finally {
    client.close(force: true);
  }
}
