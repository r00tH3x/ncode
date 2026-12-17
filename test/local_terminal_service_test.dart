import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/services/local_terminal_service.dart';

void main() {
  group('LocalTerminalService', () {
    test('menjalankan perintah dan mengumpulkan stdout', () async {
      final service = LocalTerminalService();
      final output = StringBuffer();
      final result = await service.run(
        command: "printf 'halo terminal\\n'",
        workingDirectory: Directory.current.path,
        onOutput: output.write,
      );

      expect(result.exitCode, 0);
      expect(result.stopped, isFalse);
      expect(output.toString(), contains('halo terminal'));
      expect(service.isRunning, isFalse);
    });

    test('menggabungkan stderr dan mengembalikan kode keluar', () async {
      final service = LocalTerminalService();
      final output = StringBuffer();
      final result = await service.run(
        command: "printf 'pesan error\\n' >&2; exit 3",
        workingDirectory: Directory.current.path,
        onOutput: output.write,
      );

      expect(result.exitCode, 3);
      expect(result.stopped, isFalse);
      expect(output.toString(), contains('pesan error'));
    });

    test('stop menghentikan perintah yang sedang berjalan', () async {
      final service = LocalTerminalService();
      final output = StringBuffer();
      final future = service.run(
        command: 'exec sleep 5',
        workingDirectory: Directory.current.path,
        onOutput: output.write,
      );

      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(service.isRunning, isTrue);
      expect(service.stop(), isTrue);

      final result = await future;
      expect(result.stopped, isTrue);
      expect(result.exitCode, isNot(0));
      expect(service.isRunning, isFalse);
      expect(service.stop(), isFalse);
    });

    test('menolak perintah kedua saat masih berjalan', () async {
      final service = LocalTerminalService();
      final output = StringBuffer();
      final first = service.run(
        command: 'exec sleep 5',
        workingDirectory: Directory.current.path,
        onOutput: output.write,
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));

      await expectLater(
        service.run(
          command: 'echo kedua',
          workingDirectory: Directory.current.path,
          onOutput: output.write,
        ),
        throwsA(isA<StateError>()),
      );
      service.stop();
      await first;
    });
  });
}
