import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/dev_server.dart';
import 'package:ncode/core/dev_server_config.dart';
import 'package:ncode/core/node_runtime.dart';

void main() {
  group('konfigurasi runtime Dev Server', () {
    test('JSON lama tetap dianggap server statis', () {
      final config = DevServerConfig.fromJson(<String, dynamic>{
        'port': 8081,
        'root': 'public',
      });
      expect(config.runtime, DevServerRuntime.staticFiles);
      expect(config.runsNode, isFalse);
      expect(config.nodeEntry, 'server.js');
      expect(config.nodeArgs, isEmpty);
    });

    test('runtime Node tersimpan dan terbaca kembali', () {
      const config = DevServerConfig(
        port: 3000,
        root: 'backend',
        runtime: DevServerRuntime.node,
        nodeEntry: 'src/index.js',
        nodeArgs: '--mode dev',
        nodeCompatMode: true,
      );
      final decoded = DevServerConfig.fromJson(config.toJson());
      expect(decoded.runtime, DevServerRuntime.node);
      expect(decoded.runsNode, isTrue);
      expect(decoded.nodeEntry, 'src/index.js');
      expect(decoded.nodeArgs, '--mode dev');
      expect(decoded.nodeCompatMode, isTrue);
      expect(decoded.toJson()['runtime'], 'node');
      expect(decoded.toJson()['nodeCompatMode'], isTrue);
    });

    test('JSON lama tanpa nodeCompatMode tetap kompatibel', () {
      final decoded = DevServerConfig.fromJson(<String, dynamic>{
        'runtime': 'node',
        'nodeEntry': 'server.js',
      });
      expect(decoded.runtime, DevServerRuntime.node);
      expect(decoded.nodeCompatMode, isFalse);
    });

    test('copyWith mengganti runtime tanpa mengubah field lain', () {
      const config = DevServerConfig(port: 4000);
      final node = config.copyWith(runtime: DevServerRuntime.node);
      expect(node.runtime, DevServerRuntime.node);
      expect(node.port, 4000);
      expect(config.runtime, DevServerRuntime.staticFiles);
    });
  });

  group('parseNodeArgs', () {
    test('memisah spasi dan tanda kutip', () {
      expect(parseNodeArgs(''), isEmpty);
      expect(parseNodeArgs('   '), isEmpty);
      expect(parseNodeArgs('--mode dev'), <String>['--mode', 'dev']);
      expect(
        parseNodeArgs('--name "Ncode Dev" --port 3000'),
        <String>['--name', 'Ncode Dev', '--port', '3000'],
      );
      expect(
        parseNodeArgs("--name 'Ncode Dev'"),
        <String>['--name', 'Ncode Dev'],
      );
      expect(
        parseNodeArgs(r'--path C:\proyek\app'),
        <String>['--path', r'C:proyekapp'],
      );
      expect(
        parseNodeArgs(r'--path "C:\proyek\app"'),
        <String>['--path', r'C:proyekapp'],
      );
      expect(parseNodeArgs('""'), <String>['']);
    });

    test('menolak kutip dan escape yang tidak lengkap', () {
      expect(
        () => parseNodeArgs('--name "Ncode'),
        throwsA(
          isA<DevServerException>().having(
            (error) => error.message,
            'message',
            'Argumen Node tidak valid: tanda kutip belum ditutup',
          ),
        ),
      );
      expect(
        () => parseNodeArgs('--path ' r'\'),
        throwsA(
          isA<DevServerException>().having(
            (error) => error.message,
            'message',
            'Argumen Node tidak valid: escape di akhir',
          ),
        ),
      );
    });
  });

  group('normalizeNodeEntryPath', () {
    test('menerima entry JavaScript relatif', () {
      expect(normalizeNodeEntryPath('server.js'), 'server.js');
      expect(normalizeNodeEntryPath(' src/index.js '), 'src/index.js');
      expect(normalizeNodeEntryPath('./server.cjs'), 'server.cjs');
      expect(normalizeNodeEntryPath('server.mjs'), 'server.mjs');
    });

    test('menolak path absolut, traversal, dan ekstensi lain', () {
      expect(
        () => normalizeNodeEntryPath('/etc/passwd.js'),
        throwsA(isA<DevServerException>()),
      );
      expect(
        () => normalizeNodeEntryPath('../server.js'),
        throwsA(isA<DevServerException>()),
      );
      expect(
        () => normalizeNodeEntryPath('server.ts'),
        throwsA(isA<DevServerException>()),
      );
      expect(
        () => normalizeNodeEntryPath('   '),
        throwsA(isA<DevServerException>()),
      );
    });
  });

  group('buildNodeLaunchPlan', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('ncode-node-test-');
    });

    tearDown(() async {
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });

    test('menyiapkan cwd, entry, env, dan host localhost', () async {
      final entry = File('${temp.path}/server.js');
      await entry.writeAsString('console.log("halo");');
      final plan = await buildNodeLaunchPlan(
        projectRoot: temp.path,
        config: const DevServerConfig(
          port: 3100,
          runtime: DevServerRuntime.node,
          nodeArgs: '--mode dev',
        ),
      );
      final resolved = await temp.resolveSymbolicLinks();
      expect(plan.cwd, resolved);
      expect(plan.entryPath, '$resolved/server.js');
      expect(plan.host, '127.0.0.1');
      expect(plan.port, 3100);
      expect(plan.args, <String>['--mode', 'dev']);
      expect(plan.environment['PORT'], '3100');
      expect(plan.environment['HOST'], '127.0.0.1');
      expect(plan.environment['NODE_ENV'], 'development');
      expect(plan.environment['NCODE'], '1');
      expect(plan.localOrigin, 'http://127.0.0.1:3100');
    });

    test('mode kompatibilitas menyisipkan --jitless sebelum argumen lain',
        () async {
      await File('${temp.path}/server.js').writeAsString('');
      final plan = await buildNodeLaunchPlan(
        projectRoot: temp.path,
        config: const DevServerConfig(
          port: 3100,
          runtime: DevServerRuntime.node,
          nodeArgs: '--mode dev',
          nodeCompatMode: true,
        ),
      );
      expect(plan.args, <String>['--jitless', '--mode', 'dev']);
    });

    test('mode kompatibilitas tidak menggandakan --jitless manual', () async {
      await File('${temp.path}/server.js').writeAsString('');
      final plan = await buildNodeLaunchPlan(
        projectRoot: temp.path,
        config: const DevServerConfig(
          port: 3100,
          runtime: DevServerRuntime.node,
          nodeArgs: '--jitless --mode dev',
          nodeCompatMode: true,
        ),
      );
      expect(plan.args, <String>['--jitless', '--mode', 'dev']);
    });

    test('mendukung subfolder kerja dan entry bertingkat', () async {
      final backend = Directory('${temp.path}/backend');
      await backend.create();
      await File('${backend.path}/src/index.js')
          .create(recursive: true)
          .then((file) => file.writeAsString(''));
      final plan = await buildNodeLaunchPlan(
        projectRoot: temp.path,
        config: const DevServerConfig(
          port: 3200,
          root: 'backend',
          runtime: DevServerRuntime.node,
          nodeEntry: 'src/index.js',
          bindMode: DevServerBindMode.lan,
        ),
      );
      final resolvedRoot = await backend.resolveSymbolicLinks();
      expect(plan.cwd, resolvedRoot);
      expect(plan.entryPath, '$resolvedRoot/src/index.js');
      expect(plan.host, '0.0.0.0');
    });

    test('menolak folder kerja di luar proyek', () async {
      await expectLater(
        buildNodeLaunchPlan(
          projectRoot: temp.path,
          config: const DevServerConfig(
            root: '..',
            runtime: DevServerRuntime.node,
          ),
        ),
        throwsA(
          isA<DevServerException>().having(
            (error) => error.message,
            'message',
            'Folder kerja harus berada di dalam proyek',
          ),
        ),
      );
    });

    test('menolak entry yang tidak ada atau keluar folder kerja', () async {
      await expectLater(
        buildNodeLaunchPlan(
          projectRoot: temp.path,
          config: const DevServerConfig(runtime: DevServerRuntime.node),
        ),
        throwsA(
          isA<DevServerException>().having(
            (error) => error.message,
            'message',
            'Entry Node "{entry}" tidak ditemukan',
          ),
        ),
      );
      await expectLater(
        buildNodeLaunchPlan(
          projectRoot: temp.path,
          config: const DevServerConfig(
            runtime: DevServerRuntime.node,
            nodeEntry: '../server.js',
          ),
        ),
        throwsA(isA<DevServerException>()),
      );
    });

    test('menolak alamat bind kustom yang tidak valid', () async {
      await File('${temp.path}/server.js').writeAsString('');
      await expectLater(
        buildNodeLaunchPlan(
          projectRoot: temp.path,
          config: const DevServerConfig(
            runtime: DevServerRuntime.node,
            bindMode: DevServerBindMode.custom,
            customHost: 'bukan ip',
          ),
        ),
        throwsA(
          isA<DevServerException>().having(
            (error) => error.message,
            'message',
            'Alamat bind kustom tidak valid: {host}',
          ),
        ),
      );
    });

    test('menolak profil yang bukan mode Node', () async {
      await expectLater(
        buildNodeLaunchPlan(
          projectRoot: temp.path,
          config: const DevServerConfig(),
        ),
        throwsA(
          isA<DevServerException>().having(
            (error) => error.message,
            'message',
            'Profil bukan mode Node.js',
          ),
        ),
      );
    });
  });
}
