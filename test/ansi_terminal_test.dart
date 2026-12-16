import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/ansi_terminal.dart';

void main() {
  group('AnsiTerminal teks dasar', () {
    test('menulis teks dan baris baru', () {
      final terminal = AnsiTerminal();
      terminal.write('halo\n dunia');
      expect(terminal.lineCount, 2);
      expect(terminal.plainText, 'halo\n dunia');
    });

    test('carriage return menimpa dari awal baris', () {
      final terminal = AnsiTerminal();
      terminal.write('abc\rX');
      expect(terminal.plainText, 'Xbc');
    });

    test('backspace memundurkan kursor', () {
      final terminal = AnsiTerminal();
      terminal.write('abc\bX');
      expect(terminal.plainText, 'abX');
    });

    test('tab melompat ke kelipatan 8', () {
      final terminal = AnsiTerminal();
      terminal.write('a\tb');
      expect(terminal.plainText, 'a       b');
      expect(terminal.column, 9);
    });
  });

  group('AnsiTerminal escape sequence', () {
    test('SGR warna 16 dan reset', () {
      final terminal = AnsiTerminal();
      terminal.write('\x1b[31mmerah\x1b[0m biasa');
      final runs = terminal.runsFor(0);
      expect(runs.length, 2);
      expect(runs.first.text, 'merah');
      expect(runs.first.style.foreground, const AnsiColor.index(1));
      expect(runs.last.text, ' biasa');
      expect(runs.last.style.isPlain, isTrue);
    });

    test('SGR bold, underline, dan warna 256', () {
      final terminal = AnsiTerminal();
      terminal.write('\x1b[1;4;38;5;202mX');
      final style = terminal.runsFor(0).single.style;
      expect(style.bold, isTrue);
      expect(style.underline, isTrue);
      expect(style.foreground, const AnsiColor.index(202));
    });

    test('warna RGB 24-bit', () {
      final terminal = AnsiTerminal();
      terminal.write('\x1b[38;2;10;20;30mX');
      final style = terminal.runsFor(0).single.style;
      expect(style.foreground, const AnsiColor.rgb(0x0A141E));
    });

    test('urutan warna terang dan background', () {
      final terminal = AnsiTerminal();
      terminal.write('\x1b[97;41mX');
      final style = terminal.runsFor(0).single.style;
      expect(style.foreground, const AnsiColor.index(15));
      expect(style.background, const AnsiColor.index(1));
    });

    test('erase line menghapus sampai akhir baris', () {
      final terminal = AnsiTerminal();
      terminal.write('abcdef\r\x1b[2Kxy');
      expect(terminal.plainText, 'xy');
    });

    test('erase display 2J membersihkan layar', () {
      final terminal = AnsiTerminal();
      terminal.write('a\nb\nc\x1b[2J');
      expect(terminal.lineCount, 1);
      expect(terminal.plainText, '');
    });

    test('OSC (judul jendela) tidak ikut tampil', () {
      final terminal = AnsiTerminal();
      terminal.write('\x1b]0;jendela\x07ok');
      expect(terminal.plainText, 'ok');
    });

    test('escape sequence terpotong antar-chunk disatukan', () {
      final terminal = AnsiTerminal();
      terminal.write('\x1b[3');
      terminal.write('1mmerah');
      final runs = terminal.runsFor(0);
      expect(runs.single.text, 'merah');
      expect(runs.single.style.foreground, const AnsiColor.index(1));
    });

    test('urutan mode privat diabaikan', () {
      final terminal = AnsiTerminal();
      terminal.write('\x1b[?25l\x1b[?25hX');
      expect(terminal.plainText, 'X');
    });
  });

  group('AnsiTerminal batas memori', () {
    test('baris dipotong sesuai maxLineLength', () {
      final terminal = AnsiTerminal(maxLineLength: 5);
      terminal.write('abcdefg');
      expect(terminal.lineAt(0).length, 5);
      expect(terminal.plainText, 'abcde');
    });

    test('scrollback dibatasi maxLines', () {
      final terminal = AnsiTerminal(maxLines: 3);
      terminal.write('1\n2\n3\n4');
      expect(terminal.lineCount, 3);
      expect(terminal.plainText, '2\n3\n4');
    });

    test('clear mengosongkan buffer dan pending escape', () {
      final terminal = AnsiTerminal();
      terminal.write('isi\x1b[3');
      terminal.clear();
      terminal.write('1mbaru');
      expect(terminal.plainText, '1mbaru');
      expect(terminal.lineCount, 1);
    });
  });
}
