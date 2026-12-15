import 'dart:io';

import 'package:flutter/services.dart';

/// Jembatan ke foreground service Android agar Dev Server tetap hidup saat
/// aplikasi masuk background. Di platform lain/plugin tidak tersedia, server
/// tetap berjalan selama proses aplikasi hidup.
class DevServerForeground {
  DevServerForeground._();

  static final DevServerForeground instance = DevServerForeground._();

  static const MethodChannel _channel = MethodChannel(
    'com.nusacode.ncode/dev_server',
  );

  bool _initialized = false;
  void Function()? _onNativeStop;

  Future<void> initialize({required void Function() onNativeStop}) async {
    _onNativeStop = onNativeStop;
    if (_initialized || !Platform.isAndroid) {
      return;
    }
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onNativeStop') {
        _onNativeStop?.call();
      }
      return null;
    });
  }

  Future<void> start({required String title, required String text}) async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('start', <String, Object?>{
        'title': title,
        'text': text,
      });
    } on MissingPluginException {
      // Scaffold lama/bukan Android: server tetap hidup tanpa notifikasi.
    } on PlatformException {
      // Izin notifikasi ditolak atau foreground service dibatasi sistem.
    }
  }

  Future<void> stop() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Abaikan.
    } on PlatformException {
      // Abaikan.
    }
  }
}
