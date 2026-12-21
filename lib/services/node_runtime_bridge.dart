import 'dart:io';

import 'package:flutter/services.dart';

import '../core/dev_server.dart';
import '../core/node_runtime.dart';

/// Status proses Node.js dari layanan Android `:node`.
class NodeRuntimeStatus {
  const NodeRuntimeStatus({
    required this.state,
    this.pid,
    this.exitCode,
    this.error,
    this.startedAt,
  });

  static const NodeRuntimeStatus idle = NodeRuntimeStatus(state: 'stopped');

  /// `starting`, `running`, `exited`, `error`, atau `stopped`.
  final String state;
  final int? pid;
  final int? exitCode;
  final String? error;
  final DateTime? startedAt;

  bool get isAlive => state == 'starting' || state == 'running';

  factory NodeRuntimeStatus.fromMap(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    String text(String key) {
      final value = map[key];
      return value == null ? '' : '$value'.trim();
    }

    final rawExit = text('exitCode');
    final rawStarted = text('startedAt');
    return NodeRuntimeStatus(
      state: text('state').isEmpty ? 'stopped' : text('state'),
      pid: int.tryParse(text('pid')),
      exitCode: rawExit.isEmpty ? null : int.tryParse(rawExit),
      error: text('error').isEmpty ? null : text('error'),
      startedAt: int.tryParse(rawStarted) == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              int.parse(rawStarted),
            ),
    );
  }
}

/// Jembatan Flutter ke runtime Node.js tertanam di Android.
///
/// Proses Node berjalan di proses Android terpisah (`:node`) lewat
/// [MethodChannel]; log stdout/stderr dibaca dari file privat aplikasi.
class NodeRuntimeBridge {
  NodeRuntimeBridge({MethodChannel? channel})
      : _channel =
            channel ?? const MethodChannel('com.nusacode.ncode/node_runtime');

  static final NodeRuntimeBridge instance = NodeRuntimeBridge();

  final MethodChannel _channel;

  Future<void> start({
    required NodeLaunchPlan plan,
    required String projectName,
    required String profileName,
    required String title,
    required String text,
  }) async {
    if (!Platform.isAndroid) {
      throw const DevServerException(
        'Runtime Node.js hanya tersedia di Android',
      );
    }
    try {
      await _channel.invokeMethod<void>('start', <String, Object?>{
        'cwd': plan.cwd,
        'entry': plan.entryPath,
        'args': plan.args,
        'env': <String>[
          for (final entry in plan.environment.entries)
            '${entry.key}=${entry.value}',
        ],
        'host': plan.host,
        'port': plan.port,
        'project': projectName,
        'profile': profileName,
        'title': title,
        'text': text,
      });
    } on MissingPluginException {
      throw const DevServerException(
        'Runtime Node.js tidak tersedia untuk perangkat ini',
      );
    } on PlatformException catch (error) {
      final detail = (error.message ?? error.code).trim();
      throw DevServerException(
        'Gagal menjalankan Node.js: {error}',
        <String, Object?>{'error': detail},
      );
    }
  }

  Future<NodeRuntimeStatus> status() async {
    if (!Platform.isAndroid) {
      return NodeRuntimeStatus.idle;
    }
    try {
      final raw = await _channel.invokeMethod<Object?>('status');
      return NodeRuntimeStatus.fromMap(raw);
    } on MissingPluginException {
      return NodeRuntimeStatus.idle;
    } on PlatformException {
      return NodeRuntimeStatus.idle;
    }
  }

  Future<void> stop() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Scaffold tanpa jembatan native: tidak ada proses untuk dihentikan.
    } on PlatformException {
      // Abaikan; status akan jatuh ke stopped.
    }
  }

  Future<String> readLogs() async {
    if (!Platform.isAndroid) {
      return '';
    }
    try {
      return await _channel.invokeMethod<String>('readLogs') ?? '';
    } on MissingPluginException {
      return '';
    } on PlatformException {
      return '';
    }
  }

  Future<void> clearLogs() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('clearLogs');
    } on MissingPluginException {
      // Abaikan.
    } on PlatformException {
      // Abaikan.
    }
  }
}
