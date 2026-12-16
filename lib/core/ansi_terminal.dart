/// Terminal ANSI ringan untuk menampilkan output sesi SSH.
///
/// Bukan emulator penuh: cukup untuk perintah shell sehari-hari, warna SGR,
/// carriage return (progress bar), backspace, dan erase line/display. Aplikasi
/// layar penuh seperti `vim`/`htop` belum didukung.
library;

/// Warna ANSI: indeks palet 0–255 atau RGB 24-bit.
class AnsiColor {
  const AnsiColor.index(this.value) : isRgb = false;

  const AnsiColor.rgb(this.value) : isRgb = true;

  final int value;
  final bool isRgb;

  @override
  bool operator ==(Object other) {
    return other is AnsiColor && other.value == value && other.isRgb == isRgb;
  }

  @override
  int get hashCode => Object.hash(value, isRgb);

  @override
  String toString() => isRgb
      ? 'AnsiColor.rgb(0x${value.toRadixString(16).padLeft(6, '0')})'
      : 'AnsiColor.index($value)';
}

/// Gaya teks hasil urutan SGR (`ESC[…m`).
class AnsiStyle {
  const AnsiStyle({
    this.foreground,
    this.background,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.inverse = false,
  });

  static const AnsiStyle plain = AnsiStyle();

  final AnsiColor? foreground;
  final AnsiColor? background;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool inverse;

  bool get isPlain => equals(plain);

  bool equals(AnsiStyle other) {
    return foreground == other.foreground &&
        background == other.background &&
        bold == other.bold &&
        italic == other.italic &&
        underline == other.underline &&
        inverse == other.inverse;
  }

  @override
  bool operator ==(Object other) => other is AnsiStyle && equals(other);

  @override
  int get hashCode => Object.hash(
        foreground,
        background,
        bold,
        italic,
        underline,
        inverse,
      );
}

/// Satu karakter beserta gayanya.
class TerminalCell {
  const TerminalCell(this.char, this.style);

  final String char;
  final AnsiStyle style;
}

/// Potongan teks dengan gaya yang sama, siap dirender jadi `TextSpan`.
class TerminalRun {
  const TerminalRun(this.text, this.style);

  final String text;
  final AnsiStyle style;
}

/// Buffer terminal dengan scrollback terbatas.
class AnsiTerminal {
  AnsiTerminal({
    this.maxLines = 3000,
    this.maxLineLength = 4000,
  })  : _lines = <List<TerminalCell>>[<TerminalCell>[]],
        _row = 0,
        _col = 0;

  /// Jumlah baris maksimal yang disimpan (baris terlama dibuang).
  final int maxLines;

  /// Batas jumlah karakter per baris agar output raksasa tidak menghabiskan
  /// memori. Karakter setelah batas ini diabaikan.
  final int maxLineLength;

  final List<List<TerminalCell>> _lines;
  int _row;
  int _col;
  AnsiStyle _style = AnsiStyle.plain;
  String _pending = '';

  int get row => _row;

  int get column => _col;

  int get lineCount => _lines.length;

  List<TerminalCell> lineAt(int index) => _lines[index];

  /// Menambahkan teks (sudah didekode dari UTF-8) ke buffer.
  void write(String data) {
    final text = _pending + data;
    _pending = '';

    var index = 0;
    while (index < text.length) {
      final code = text.codeUnitAt(index);

      if (code == 0x1b) {
        final next = _handleEscape(text, index);
        if (next < 0) {
          _pending = text.substring(index);
          return;
        }
        index = next;
        continue;
      }

      switch (code) {
        case 0x0a: // line feed
          _newLine();
          index += 1;
          continue;
        case 0x0d: // carriage return
          _col = 0;
          index += 1;
          continue;
        case 0x08: // backspace
          if (_col > 0) {
            _col -= 1;
          }
          index += 1;
          continue;
        case 0x09: // tab
          final target = ((_col ~/ 8) + 1) * 8;
          while (_col < target) {
            _putChar(' ');
          }
          index += 1;
          continue;
        case 0x07: // bell
        case 0x00:
          index += 1;
          continue;
      }

      if (code < 0x20 || code == 0x7f) {
        index += 1;
        continue;
      }

      final unit = text.codeUnitAt(index);
      final isHighSurrogate = unit >= 0xd800 && unit <= 0xdbff;
      final char = isHighSurrogate && index + 1 < text.length
          ? text.substring(index, index + 2)
          : String.fromCharCode(unit);
      _putChar(char);
      index += char.length;
    }
  }

  /// Ringkasan satu baris menjadi potongan-potongan bergaya.
  List<TerminalRun> runsFor(int index) {
    if (index < 0 || index >= _lines.length) {
      return const <TerminalRun>[];
    }
    final cells = _lines[index];
    if (cells.isEmpty) {
      return const <TerminalRun>[];
    }

    final runs = <TerminalRun>[];
    final buffer = StringBuffer();
    AnsiStyle? current;

    void flush() {
      if (buffer.isEmpty) {
        return;
      }
      runs.add(TerminalRun(buffer.toString(), current ?? AnsiStyle.plain));
      buffer.clear();
    }

    for (final cell in cells) {
      if (current == null) {
        current = cell.style;
      } else if (cell.style != current) {
        flush();
        current = cell.style;
      }
      buffer.write(cell.char);
    }
    flush();
    return runs;
  }

  /// Seluruh isi terminal sebagai teks biasa (tanpa kode ANSI).
  String get plainText {
    final buffer = StringBuffer();
    for (var i = 0; i < _lines.length; i++) {
      for (final cell in _lines[i]) {
        buffer.write(cell.char);
      }
      if (i != _lines.length - 1) {
        buffer.write('\n');
      }
    }
    return buffer.toString();
  }

  /// Membersihkan layar dan scrollback.
  void clear() {
    _lines
      ..clear()
      ..add(<TerminalCell>[]);
    _row = 0;
    _col = 0;
    _style = AnsiStyle.plain;
    _pending = '';
  }

  void _newLine() {
    _row += 1;
    _col = 0;
    while (_lines.length <= _row) {
      _lines.add(<TerminalCell>[]);
    }
    while (_lines.length > maxLines) {
      _lines.removeAt(0);
      if (_row > 0) {
        _row -= 1;
      }
    }
    if (_row < 0) {
      _row = 0;
    }
  }

  void _putChar(String char) {
    final line = _lines[_row];
    if (_col >= maxLineLength) {
      _col += 1;
      return;
    }
    while (line.length < _col) {
      line.add(const TerminalCell(' ', AnsiStyle.plain));
    }
    final cell = TerminalCell(char, _style);
    if (_col < line.length) {
      line[_col] = cell;
    } else {
      line.add(cell);
    }
    _col += 1;
  }

  /// Mengembalikan indeks setelah escape sequence, atau -1 bila belum lengkap.
  int _handleEscape(String text, int start) {
    final nextIndex = start + 1;
    if (nextIndex >= text.length) {
      return -1;
    }
    final kind = text.codeUnitAt(nextIndex);

    if (kind == 0x5b) {
      // CSI: ESC [ parameter... final
      var index = nextIndex + 1;
      while (index < text.length) {
        final code = text.codeUnitAt(index);
        if (code >= 0x40 && code <= 0x7e) {
          final params = text.substring(nextIndex + 1, index);
          _handleCsi(params, String.fromCharCode(code));
          return index + 1;
        }
        index += 1;
      }
      return -1;
    }

    if (kind == 0x5d ||
        kind == 0x50 ||
        kind == 0x58 ||
        kind == 0x5e ||
        kind == 0x5f) {
      // OSC/DCS/PM/APC/SOS: lewati sampai BEL atau ST (ESC \).
      var index = nextIndex + 1;
      while (index < text.length) {
        final code = text.codeUnitAt(index);
        if (code == 0x07) {
          return index + 1;
        }
        if (code == 0x1b &&
            index + 1 < text.length &&
            text.codeUnitAt(index + 1) == 0x5c) {
          return index + 2;
        }
        index += 1;
      }
      return -1;
    }

    if (kind == 0x28 || kind == 0x29 || kind == 0x2a || kind == 0x2b) {
      // Pemilihan charset: ESC ( B dan sejenisnya.
      return nextIndex + 2 <= text.length ? nextIndex + 2 : -1;
    }

    return nextIndex + 1;
  }

  void _handleCsi(String rawParams, String finalChar) {
    final params = <int>[];
    if (rawParams.isNotEmpty) {
      for (final part in rawParams.split(';')) {
        final cleaned = part.replaceAll(RegExp(r'^[?><!]'), '');
        params.add(int.tryParse(cleaned) ?? 0);
      }
    }

    switch (finalChar) {
      case 'm':
        _applySgr(params);
        return;
      case 'K':
        _eraseLine(params.isEmpty ? 0 : params.first);
        return;
      case 'J':
        _eraseDisplay(params.isEmpty ? 0 : params.first);
        return;
      case 'H':
      case 'f':
        _col = _paramAt(params, 1, 1) - 1;
        if (_col < 0) {
          _col = 0;
        }
        return;
      case 'G':
        _col = _paramAt(params, 0, 1) - 1;
        if (_col < 0) {
          _col = 0;
        }
        return;
      case 'C':
        _col += _paramAt(params, 0, 1);
        return;
      case 'D':
        _col -= _paramAt(params, 0, 1);
        if (_col < 0) {
          _col = 0;
        }
        return;
      case 'P':
        _deleteChars(_paramAt(params, 0, 1));
        return;
      case '@':
        _insertChars(_paramAt(params, 0, 1));
        return;
      case 'X':
        _eraseChars(_paramAt(params, 0, 1));
        return;
      default:
        // Urutan lain (gerak kursor baris, mode privat, dsb.) diabaikan.
        return;
    }
  }

  int _paramAt(List<int> params, int index, int fallback) {
    if (index >= params.length) {
      return fallback;
    }
    final value = params[index];
    return value <= 0 ? fallback : value;
  }

  void _applySgr(List<int> params) {
    if (params.isEmpty) {
      _style = AnsiStyle.plain;
      return;
    }

    var foreground = _style.foreground;
    var background = _style.background;
    var bold = _style.bold;
    var italic = _style.italic;
    var underline = _style.underline;
    var inverse = _style.inverse;

    for (var i = 0; i < params.length; i++) {
      final value = params[i];
      if (value == 0) {
        foreground = null;
        background = null;
        bold = false;
        italic = false;
        underline = false;
        inverse = false;
      } else if (value == 1) {
        bold = true;
      } else if (value == 3) {
        italic = true;
      } else if (value == 4) {
        underline = true;
      } else if (value == 7) {
        inverse = true;
      } else if (value == 21 || value == 22) {
        bold = false;
      } else if (value == 23) {
        italic = false;
      } else if (value == 24) {
        underline = false;
      } else if (value == 27) {
        inverse = false;
      } else if (value == 39) {
        foreground = null;
      } else if (value == 49) {
        background = null;
      } else if (value >= 30 && value <= 37) {
        foreground = AnsiColor.index(value - 30);
      } else if (value >= 90 && value <= 97) {
        foreground = AnsiColor.index(value - 90 + 8);
      } else if (value >= 40 && value <= 47) {
        background = AnsiColor.index(value - 40);
      } else if (value >= 100 && value <= 107) {
        background = AnsiColor.index(value - 100 + 8);
      } else if ((value == 38 || value == 48) && i + 1 < params.length) {
        final mode = params[i + 1];
        if (mode == 5 && i + 2 < params.length) {
          final color = AnsiColor.index(params[i + 2]);
          if (value == 38) {
            foreground = color;
          } else {
            background = color;
          }
          i += 2;
        } else if (mode == 2 && i + 4 < params.length) {
          final red = params[i + 2].clamp(0, 255);
          final green = params[i + 3].clamp(0, 255);
          final blue = params[i + 4].clamp(0, 255);
          final color = AnsiColor.rgb((red << 16) | (green << 8) | blue);
          if (value == 38) {
            foreground = color;
          } else {
            background = color;
          }
          i += 4;
        }
      }
    }

    _style = AnsiStyle(
      foreground: foreground,
      background: background,
      bold: bold,
      italic: italic,
      underline: underline,
      inverse: inverse,
    );
  }

  void _eraseLine(int mode) {
    final line = _lines[_row];
    if (mode == 1) {
      final end = _col.clamp(0, line.length);
      for (var i = 0; i < end; i++) {
        line[i] = const TerminalCell(' ', AnsiStyle.plain);
      }
    } else if (mode == 2) {
      line.clear();
    } else {
      if (_col < line.length) {
        line.removeRange(_col, line.length);
      }
    }
  }

  void _eraseDisplay(int mode) {
    if (mode == 2 || mode == 3) {
      _lines
        ..clear()
        ..add(<TerminalCell>[]);
      _row = 0;
      _col = 0;
      return;
    }
    if (mode == 1) {
      _lines.removeRange(0, _row);
      _row = 0;
      _eraseLine(1);
      return;
    }
    _eraseLine(0);
    if (_row + 1 < _lines.length) {
      _lines.removeRange(_row + 1, _lines.length);
    }
  }

  void _deleteChars(int count) {
    final line = _lines[_row];
    if (_col >= line.length) {
      return;
    }
    final end = (_col + count).clamp(0, line.length);
    line.removeRange(_col, end);
  }

  void _insertChars(int count) {
    final line = _lines[_row];
    while (line.length < _col) {
      line.add(const TerminalCell(' ', AnsiStyle.plain));
    }
    final start = _col.clamp(0, line.length);
    line.insertAll(
      start,
      List<TerminalCell>.generate(
        count,
        (_) => const TerminalCell(' ', AnsiStyle.plain),
      ),
    );
  }

  void _eraseChars(int count) {
    final line = _lines[_row];
    final end = (_col + count).clamp(0, line.length);
    for (var i = _col; i < end; i++) {
      line[i] = const TerminalCell(' ', AnsiStyle.plain);
    }
  }
}
