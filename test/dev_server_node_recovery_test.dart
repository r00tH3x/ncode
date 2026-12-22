import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/dev_server_config.dart';
import 'package:ncode/core/node_runtime.dart';
import 'package:ncode/services/dev_server_service.dart';
import 'package:ncode/services/node_runtime_bridge.dart';

class _FakeNodeRuntimeBridge extends NodeRuntimeBridge {
  _FakeNodeRuntimeBridge();

  final List<String> calls = <String>[];
  NodeRuntimeStatus statusValue =
      const NodeRuntimeStatus(state: 'running', pid: 123);
  String logsValue = '';

  @override
  Future<void> start({
    required NodeLaunchPlan plan,
    required String projectName,
    required String profileName,
    required String title,
    required String text,
  }) async {
    calls.add('start');
    statusValue = const NodeRuntimeStatus(state: 'running', pid: 123);
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    statusValue = const NodeRuntimeStatus(state: 'stopped');
  }

  @override
  Future<NodeRuntimeStatus> status() async => statusValue;

  @override
  Future<String> readLogs() async => logsValue;

  @override
  Future<void> clearLogs() async {
    calls.add('clearLogs');
    logsValue = '';
  }
}

void main() {
  late Directory temp;
  late _FakeNodeRuntimeBridge bridge;
  late DevServerService service;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ncode_node_recovery_');
    await File('${temp.path}/server.js').writeAsString('console.log("ok");');
    bridge = _FakeNodeRuntimeBridge();
    service = DevServerService(nodeBridge: bridge);
  });

  tearDown(() async {
    service.dispose();
    try {
      await temp.delete(recursive: true);
    } catch (_) {
      // Abaikan.
    }
  });

  const profile = DevServerProfile(
    id: 'node',
    name: 'Node HTTP',
    config: DevServerConfig(
      port: 18080,
      runtime: DevServerRuntime.node,
      nodeEntry: 'server.js',
    ),
  );

  Future<void> startService() async {
    await service.start(
      workspaceId: 'ws-1',
      projectName: 'Demo',
      projectRoot: temp.path,
      profile: profile,
    );
  }

  test('UI pulih otomatis saat layanan :node mulai terlambat', () async {
    await startService();
    expect(service.isRunning, isTrue);
    expect(service.lastNodeExitMessage, isNull);

    bridge.statusValue = const NodeRuntimeStatus(
      state: 'error',
      error: 'service_unresponsive',
    );
    await Future<void>.delayed(const Duration(milliseconds: 900));
    expect(service.isRunning, isFalse);
    expect(
      service.lastNodeExitMessage,
      contains('Layanan Node.js tidak merespons'),
    );

    // Layanan ternyata hidup setelah batas waktu awal.
    bridge.statusValue = const NodeRuntimeStatus(state: 'starting');
    await Future<void>.delayed(const Duration(milliseconds: 2400));
    expect(service.isRunning, isTrue);
    expect(service.runningRuntime, DevServerRuntime.node);
    expect(service.lastNodeExitMessage, isNull);
  });

  test('stop lalu langsung start mengirim urutan perintah yang benar',
      () async {
    await startService();
    await service.stop();
    expect(service.isRunning, isFalse);

    await startService();
    expect(service.isRunning, isTrue);
    final startStopStart = bridge.calls
        .where((call) => call == 'start' || call == 'stop')
        .toList();
    expect(startStopStart, <String>['start', 'stop', 'start']);
  });
}
