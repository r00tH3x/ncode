/// Interpreter sandbox Ncode Script untuk perintah plugin.
///
/// Bahasa ini sengaja kecil dan deterministik: tidak ada akses jaringan,
/// proses, atau pustaka Dart. Akses ke editor, workspace (baca-saja), UI, dan
/// clipboard hanya lewat namespace host (`editor`, `workspace`, `ui`,
/// `clipboard`) sesuai izin plugin di [PluginScriptEnvironment.permissions].
/// Setiap eksekusi dibatasi jumlah langkah, waktu, kedalaman fungsi, panjang
/// teks, dan ukuran keluaran. Semua kode di sini murni Dart agar bisa diuji
/// tanpa perangkat Android.
library;

const int kPluginScriptMaxCodeBytes = 64 * 1024;
const int kPluginScriptMaxSteps = 200000;
const Duration kPluginScriptTimeout = Duration(milliseconds: 750);
const int kPluginScriptMaxCallDepth = 64;
const int kPluginScriptMaxStringLength = 2000000;
const int kPluginScriptMaxOutputChars = 2000000;
const int kPluginScriptMaxListLength = 50000;
const int kPluginScriptMaxMapEntries = 5000;
const int kPluginScriptMaxMessageLength = 500;
const int kPluginScriptMaxMessages = 20;
const int kPluginScriptMaxWorkspaceFiles = 2000;
const int kPluginScriptMaxWorkspaceReadCalls = 24;
const int kPluginScriptMaxWorkspaceReadChars = 128 * 1024;
const int kPluginScriptMaxClipboardChars = 256 * 1024;

/// Izin yang bisa diminta plugin lewat `permissions` di `plugin.json`.
///
/// Semua izin hanya memberi akses ke API host yang dibatasi; tidak ada izin
/// untuk jaringan, proses, atau file di luar proyek.
const Set<String> kPluginPermissions = <String>{
  'editor:write',
  'workspace:read',
  'clipboard:write',
  'ui:notify',
};

/// Kesalahan script plugin. [message] adalah kunci teks Indonesia yang juga
/// tersedia terjemahannya di `i18n_en.dart`; [detail] berisi info teknis.
class PluginScriptException implements Exception {
  const PluginScriptException(this.message, [this.detail]);

  final String message;
  final String? detail;

  @override
  String toString() => detail == null ? message : '$message ($detail)';
}

/// Permintaan konfirmasi dari `ui.confirm()`.
///
/// Sandbox berjalan sinkron, jadi host menangkap sinyal ini, menampilkan
/// dialog, lalu menjalankan ulang script dengan `confirmAll: true` bila
/// pengguna menyetujui.
class PluginScriptConfirmationRequired implements Exception {
  const PluginScriptConfirmationRequired(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Data yang diberikan host kepada script.
class PluginScriptEnvironment {
  const PluginScriptEnvironment({
    required this.text,
    this.selectionStart = 0,
    this.selectionEnd = 0,
    this.languageId = 'plaintext',
    this.fileName = '',
    this.permissions = const <String>{},
    this.workspaceFiles,
    this.readWorkspaceText,
    this.confirmAll = false,
  });

  final String text;
  final int selectionStart;
  final int selectionEnd;
  final String languageId;
  final String fileName;

  /// Izin yang diberikan plugin (lihat [kPluginPermissions]).
  final Set<String> permissions;

  /// Callback daftar path relatif proyek untuk `workspace.listFiles()`.
  final List<String> Function()? workspaceFiles;

  /// Callback baca teks proyek untuk `workspace.readText(path)`.
  ///
  /// Mengembalikan `null` bila file tidak ada, terlalu besar, atau biner.
  final String? Function(String path)? readWorkspaceText;

  /// `true` saat script dijalankan ulang setelah pengguna menyetujui
  /// `ui.confirm()`.
  final bool confirmAll;

  String get selection {
    final length = text.length;
    var start = selectionStart.clamp(0, length).toInt();
    var end = selectionEnd.clamp(0, length).toInt();
    if (end < start) {
      final temp = start;
      start = end;
      end = temp;
    }
    return text.substring(start, end);
  }
}

/// Hasil eksekusi script. [text] null berarti dokumen tidak diubah.
class PluginScriptOutcome {
  const PluginScriptOutcome({
    this.text,
    this.message,
    this.messages = const <String>[],
    this.clipboardText,
    this.selectionStart,
    this.selectionEnd,
  });

  final String? text;
  final String? message;

  /// Pesan dari `ui.notify()`.
  final List<String> messages;

  /// Teks yang diminta ditulis ke clipboard lewat `clipboard.write()`.
  final String? clipboardText;

  /// Posisi kursor baru bila script memakai API `editor`.
  final int? selectionStart;
  final int? selectionEnd;
}

void _checkScriptSource(String source) {
  if (source.trim().isEmpty) {
    throw const PluginScriptException(
      'Script plugin tidak valid.',
      'script kosong',
    );
  }
  if (source.length > kPluginScriptMaxCodeBytes) {
    throw const PluginScriptException(
      'Script plugin tidak valid.',
      'script terlalu panjang',
    );
  }
}

/// Memvalidasi sintaks script tanpa menjalankannya.
void validatePluginScript(String source) {
  _checkScriptSource(source);
  final tokens = _Lexer(source).tokenize();
  _Parser(tokens).parseProgram();
}

/// Menjalankan script sandbox dengan batas langkah dan waktu.
PluginScriptOutcome runPluginScript(
  String source, {
  required PluginScriptEnvironment environment,
  int maxSteps = kPluginScriptMaxSteps,
  Duration timeout = kPluginScriptTimeout,
  int maxOutputChars = kPluginScriptMaxOutputChars,
}) {
  _checkScriptSource(source);
  final tokens = _Lexer(source).tokenize();
  final program = _Parser(tokens).parseProgram();
  final globals = _Env();
  globals.define('text', environment.text);
  globals.define('selection', environment.selection);
  globals.define('selectionStart', environment.selectionStart);
  globals.define('selectionEnd', environment.selectionEnd);
  globals.define('language', environment.languageId);
  globals.define('fileName', environment.fileName);
  globals.define('editor', const _HostObject('editor'));
  globals.define('ui', const _HostObject('ui'));
  globals.define('workspace', const _HostObject('workspace'));
  globals.define('clipboard', const _HostObject('clipboard'));

  final interpreter = _Interpreter(
    environment: environment,
    maxSteps: maxSteps,
    timeout: timeout,
    maxOutputChars: maxOutputChars,
  );
  Object? returned;
  try {
    interpreter.executeProgram(program, globals);
  } on _ReturnSignal catch (signal) {
    returned = signal.value;
  } on _BreakSignal {
    throw const PluginScriptException(
      'Script plugin gagal dijalankan.',
      'break di luar loop',
    );
  } on _ContinueSignal {
    throw const PluginScriptException(
      'Script plugin gagal dijalankan.',
      'continue di luar loop',
    );
  }
  return interpreter.toOutcome(returned);
}

// ---------------------------------------------------------------------------
// Lexer
// ---------------------------------------------------------------------------

enum _TokKind {
  eof,
  identifier,
  number,
  string,
  let,
  constant,
  function,
  ifKeyword,
  elseKeyword,
  whileKeyword,
  forKeyword,
  ofKeyword,
  returnKeyword,
  breakKeyword,
  continueKeyword,
  trueKeyword,
  falseKeyword,
  nullKeyword,
  lparen,
  rparen,
  lbrace,
  rbrace,
  lbracket,
  rbracket,
  comma,
  semicolon,
  colon,
  dot,
  plus,
  minus,
  star,
  slash,
  percent,
  assign,
  plusAssign,
  minusAssign,
  equal,
  notEqual,
  strictEqual,
  strictNotEqual,
  less,
  lessEqual,
  greater,
  greaterEqual,
  andAnd,
  orOr,
  bang,
}

class _Token {
  const _Token(this.kind, this.lexeme, this.line, this.column, {this.value});

  final _TokKind kind;
  final String lexeme;
  final int line;
  final int column;
  final Object? value;

  @override
  String toString() => '${kind.name}($lexeme)';
}

const Map<String, _TokKind> _keywords = <String, _TokKind>{
  'let': _TokKind.let,
  'const': _TokKind.constant,
  'function': _TokKind.function,
  'if': _TokKind.ifKeyword,
  'else': _TokKind.elseKeyword,
  'while': _TokKind.whileKeyword,
  'for': _TokKind.forKeyword,
  'of': _TokKind.ofKeyword,
  'return': _TokKind.returnKeyword,
  'break': _TokKind.breakKeyword,
  'continue': _TokKind.continueKeyword,
  'true': _TokKind.trueKeyword,
  'false': _TokKind.falseKeyword,
  'null': _TokKind.nullKeyword,
};

class _Lexer {
  _Lexer(this.source) : length = source.length;

  final String source;
  final int length;
  int _index = 0;
  int _line = 1;
  int _column = 1;

  List<_Token> tokenize() {
    final tokens = <_Token>[];
    while (true) {
      _skipWhitespaceAndComments();
      if (_index >= length) {
        tokens.add(_Token(_TokKind.eof, '', _line, _column));
        return tokens;
      }
      final char = source[_index];
      final line = _line;
      final column = _column;
      if (_isDigit(char)) {
        tokens.add(_readNumber(line, column));
      } else if (char == '"' || char == "'") {
        tokens.add(_readString(line, column, char));
      } else if (_isIdentifierStart(char)) {
        tokens.add(_readIdentifier(line, column));
      } else {
        tokens.add(_readOperator(line, column));
      }
    }
  }

  void _advance() {
    if (_index >= length) {
      return;
    }
    if (source[_index] == '\n') {
      _line++;
      _column = 1;
    } else {
      _column++;
    }
    _index++;
  }

  bool _skipWhitespaceAndComments() {
    var skipped = false;
    while (_index < length) {
      final char = source[_index];
      if (char == ' ' ||
          char == '\t' ||
          char == '\r' ||
          char == '\n' ||
          char == '\uFEFF') {
        skipped = true;
        _advance();
        continue;
      }
      if (char == '/' && _index + 1 < length) {
        final next = source[_index + 1];
        if (next == '/') {
          skipped = true;
          _advance();
          _advance();
          while (_index < length && source[_index] != '\n') {
            _advance();
          }
          continue;
        }
        if (next == '*') {
          skipped = true;
          final startLine = _line;
          final startColumn = _column;
          _advance();
          _advance();
          var closed = false;
          while (_index < length) {
            if (source[_index] == '*' &&
                _index + 1 < length &&
                source[_index + 1] == '/') {
              _advance();
              _advance();
              closed = true;
              break;
            }
            _advance();
          }
          if (!closed) {
            throw PluginScriptException(
              'Script plugin tidak valid.',
              'baris $startLine kolom $startColumn: komentar tidak ditutup',
            );
          }
          continue;
        }
      }
      break;
    }
    return skipped;
  }

  _Token _readNumber(int line, int column) {
    final start = _index;
    while (_index < length && _isDigit(source[_index])) {
      _advance();
    }
    var isFloat = false;
    if (_index < length &&
        source[_index] == '.' &&
        _index + 1 < length &&
        _isDigit(source[_index + 1])) {
      isFloat = true;
      _advance();
      while (_index < length && _isDigit(source[_index])) {
        _advance();
      }
    }
    if (_index < length && (source[_index] == 'e' || source[_index] == 'E')) {
      var probe = _index + 1;
      if (probe < length && (source[probe] == '+' || source[probe] == '-')) {
        probe++;
      }
      if (probe < length && _isDigit(source[probe])) {
        isFloat = true;
        _advance();
        if (_index < length &&
            (source[_index] == '+' || source[_index] == '-')) {
          _advance();
        }
        while (_index < length && _isDigit(source[_index])) {
          _advance();
        }
      }
    }
    final lexeme = source.substring(start, _index);
    final value = isFloat ? double.tryParse(lexeme) : int.tryParse(lexeme);
    if (value == null) {
      throw PluginScriptException(
        'Script plugin tidak valid.',
        'baris $line kolom $column: angka tidak valid',
      );
    }
    return _Token(_TokKind.number, lexeme, line, column, value: value);
  }

  _Token _readString(int line, int column, String quote) {
    final start = _index;
    _advance();
    final buffer = StringBuffer();
    var closed = false;
    while (_index < length) {
      final char = source[_index];
      if (char == quote) {
        _advance();
        closed = true;
        break;
      }
      if (char == '\n' || char == '\r') {
        break;
      }
      if (char == '\\') {
        _advance();
        if (_index >= length) {
          break;
        }
        final escaped = source[_index];
        _advance();
        switch (escaped) {
          case 'n':
            buffer.write('\n');
            break;
          case 'r':
            buffer.write('\r');
            break;
          case 't':
            buffer.write('\t');
            break;
          case 'b':
            buffer.write('\b');
            break;
          case 'f':
            buffer.write('\f');
            break;
          case '\\':
            buffer.write('\\');
            break;
          case '"':
            buffer.write('"');
            break;
          case "'":
            buffer.write("'");
            break;
          case '0':
            buffer.write('\u0000');
            break;
          case 'u':
            if (_index + 4 <= length) {
              final hex = source.substring(_index, _index + 4);
              final code = int.tryParse(hex, radix: 16);
              if (code == null) {
                throw PluginScriptException(
                  'Script plugin tidak valid.',
                  'baris $line kolom $column: escape \\u tidak valid',
                );
              }
              buffer.writeCharCode(code);
              for (var i = 0; i < 4; i++) {
                _advance();
              }
            } else {
              throw PluginScriptException(
                'Script plugin tidak valid.',
                'baris $line kolom $column: escape \\u tidak valid',
              );
            }
            break;
          case 'x':
            if (_index + 2 <= length) {
              final hex = source.substring(_index, _index + 2);
              final code = int.tryParse(hex, radix: 16);
              if (code == null) {
                throw PluginScriptException(
                  'Script plugin tidak valid.',
                  'baris $line kolom $column: escape \\x tidak valid',
                );
              }
              buffer.writeCharCode(code);
              for (var i = 0; i < 2; i++) {
                _advance();
              }
            } else {
              throw PluginScriptException(
                'Script plugin tidak valid.',
                'baris $line kolom $column: escape \\x tidak valid',
              );
            }
            break;
          default:
            // Escape tak dikenal dipertahankan seperti JS longgar.
            buffer.write(escaped);
        }
        continue;
      }
      buffer.write(char);
      _advance();
    }
    if (!closed) {
      throw PluginScriptException(
        'Script plugin tidak valid.',
        'baris $line kolom $column: string tidak ditutup',
      );
    }
    return _Token(
      _TokKind.string,
      source.substring(start, _index),
      line,
      column,
      value: buffer.toString(),
    );
  }

  _Token _readIdentifier(int line, int column) {
    final start = _index;
    while (_index < length && _isIdentifierPart(source[_index])) {
      _advance();
    }
    final lexeme = source.substring(start, _index);
    final keyword = _keywords[lexeme];
    return _Token(keyword ?? _TokKind.identifier, lexeme, line, column);
  }

  _Token _readOperator(int line, int column) {
    final start = _index;
    final char = source[_index];
    String? pair;
    String? triple;
    if (_index + 2 < length) {
      triple = source.substring(_index, _index + 3);
    }
    if (_index + 1 < length) {
      pair = source.substring(_index, _index + 2);
    }

    _TokKind kind;
    var consume = 1;
    if (triple == '===') {
      kind = _TokKind.strictEqual;
      consume = 3;
    } else if (triple == '!==') {
      kind = _TokKind.strictNotEqual;
      consume = 3;
    } else if (pair == '==') {
      kind = _TokKind.equal;
      consume = 2;
    } else if (pair == '!=') {
      kind = _TokKind.notEqual;
      consume = 2;
    } else if (pair == '<=') {
      kind = _TokKind.lessEqual;
      consume = 2;
    } else if (pair == '>=') {
      kind = _TokKind.greaterEqual;
      consume = 2;
    } else if (pair == '&&') {
      kind = _TokKind.andAnd;
      consume = 2;
    } else if (pair == '||') {
      kind = _TokKind.orOr;
      consume = 2;
    } else if (pair == '+=') {
      kind = _TokKind.plusAssign;
      consume = 2;
    } else if (pair == '-=') {
      kind = _TokKind.minusAssign;
      consume = 2;
    } else {
      switch (char) {
        case '(':
          kind = _TokKind.lparen;
          break;
        case ')':
          kind = _TokKind.rparen;
          break;
        case '{':
          kind = _TokKind.lbrace;
          break;
        case '}':
          kind = _TokKind.rbrace;
          break;
        case '[':
          kind = _TokKind.lbracket;
          break;
        case ']':
          kind = _TokKind.rbracket;
          break;
        case ',':
          kind = _TokKind.comma;
          break;
        case ';':
          kind = _TokKind.semicolon;
          break;
        case ':':
          kind = _TokKind.colon;
          break;
        case '.':
          kind = _TokKind.dot;
          break;
        case '+':
          kind = _TokKind.plus;
          break;
        case '-':
          kind = _TokKind.minus;
          break;
        case '*':
          kind = _TokKind.star;
          break;
        case '/':
          kind = _TokKind.slash;
          break;
        case '%':
          kind = _TokKind.percent;
          break;
        case '=':
          kind = _TokKind.assign;
          break;
        case '<':
          kind = _TokKind.less;
          break;
        case '>':
          kind = _TokKind.greater;
          break;
        case '!':
          kind = _TokKind.bang;
          break;
        default:
          throw PluginScriptException(
            'Script plugin tidak valid.',
            'baris $line kolom $column: karakter tidak dikenal "$char"',
          );
      }
    }
    for (var i = 0; i < consume; i++) {
      _advance();
    }
    return _Token(
      kind,
      source.substring(start, _index),
      line,
      column,
    );
  }

  bool _isDigit(String char) {
    final code = char.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39;
  }

  bool _isIdentifierStart(String char) {
    final code = char.codeUnitAt(0);
    return (code >= 0x41 && code <= 0x5A) ||
        (code >= 0x61 && code <= 0x7A) ||
        char == '_';
  }

  bool _isIdentifierPart(String char) {
    return _isIdentifierStart(char) || _isDigit(char);
  }
}

// ---------------------------------------------------------------------------
// AST
// ---------------------------------------------------------------------------

abstract class _Expr {}

class _LiteralExpr extends _Expr {
  _LiteralExpr(this.value);
  final Object? value;
}

class _VarExpr extends _Expr {
  _VarExpr(this.name);
  final String name;
}

class _ArrayExpr extends _Expr {
  _ArrayExpr(this.items);
  final List<_Expr> items;
}

class _ObjectEntry {
  _ObjectEntry(this.key, this.value);
  final String key;
  final _Expr value;
}

class _ObjectExpr extends _Expr {
  _ObjectExpr(this.entries);
  final List<_ObjectEntry> entries;
}

class _UnaryExpr extends _Expr {
  _UnaryExpr(this.op, this.operand);
  final String op;
  final _Expr operand;
}

class _BinaryExpr extends _Expr {
  _BinaryExpr(this.op, this.left, this.right);
  final String op;
  final _Expr left;
  final _Expr right;
}

class _LogicalExpr extends _Expr {
  _LogicalExpr(this.op, this.left, this.right);
  final String op;
  final _Expr left;
  final _Expr right;
}

class _MemberExpr extends _Expr {
  _MemberExpr(this.object, this.name);
  final _Expr object;
  final String name;
}

class _IndexExpr extends _Expr {
  _IndexExpr(this.object, this.index);
  final _Expr object;
  final _Expr index;
}

class _CallExpr extends _Expr {
  _CallExpr(this.callee, this.arguments);
  final _Expr callee;
  final List<_Expr> arguments;
}

abstract class _Stmt {}

class _EmptyStmt extends _Stmt {}

class _VarDecl extends _Stmt {
  _VarDecl(this.name, this.initializer);
  final String name;
  final _Expr initializer;
}

class _AssignStmt extends _Stmt {
  _AssignStmt(this.name, this.op, this.value);
  final String name;
  final String op;
  final _Expr value;
}

class _ExprStmt extends _Stmt {
  _ExprStmt(this.expr);
  final _Expr expr;
}

class _BlockStmt extends _Stmt {
  _BlockStmt(this.statements);
  final List<_Stmt> statements;
}

class _IfStmt extends _Stmt {
  _IfStmt(this.condition, this.thenBranch, this.elseBranch);
  final _Expr condition;
  final _Stmt thenBranch;
  final _Stmt? elseBranch;
}

class _WhileStmt extends _Stmt {
  _WhileStmt(this.condition, this.body);
  final _Expr condition;
  final _Stmt body;
}

class _ForStmt extends _Stmt {
  _ForStmt(this.init, this.condition, this.update, this.body);
  final _Stmt? init;
  final _Expr? condition;
  final _Stmt? update;
  final _Stmt body;
}

class _ForOfStmt extends _Stmt {
  _ForOfStmt(this.variable, this.iterable, this.body);
  final String variable;
  final _Expr iterable;
  final _Stmt body;
}

class _FunctionDecl extends _Stmt {
  _FunctionDecl(this.name, this.params, this.body, this.line, this.column);
  final String name;
  final List<String> params;
  final List<_Stmt> body;
  final int line;
  final int column;
}

class _ReturnStmt extends _Stmt {
  _ReturnStmt(this.value);
  final _Expr? value;
}

class _BreakStmt extends _Stmt {}

class _ContinueStmt extends _Stmt {}

// ---------------------------------------------------------------------------
// Parser
// ---------------------------------------------------------------------------

class _Parser {
  _Parser(this.tokens);

  final List<_Token> tokens;
  int _index = 0;
  int _loopDepth = 0;

  _Token get _current => tokens[_index];

  _Token _peek([int offset = 1]) {
    final i = _index + offset;
    return i < tokens.length ? tokens[i] : tokens.last;
  }

  bool _check(_TokKind kind) => _current.kind == kind;

  bool _match(_TokKind kind) {
    if (_check(kind)) {
      _index++;
      return true;
    }
    return false;
  }

  _Token _advance() {
    final token = _current;
    if (_index < tokens.length - 1) {
      _index++;
    }
    return token;
  }

  PluginScriptException _error(String message, [_Token? token]) {
    final at = token ?? _current;
    return PluginScriptException(
      'Script plugin tidak valid.',
      'baris ${at.line} kolom ${at.column}: $message',
    );
  }

  _Token _expect(_TokKind kind, String message) {
    if (_check(kind)) {
      return _advance();
    }
    throw _error(
        '$message (dapat ${_current.lexeme.isEmpty ? 'akhir' : _current.lexeme})');
  }

  List<_Stmt> parseProgram() {
    final statements = <_Stmt>[];
    while (!_check(_TokKind.eof)) {
      statements.add(_parseStatement());
    }
    return statements;
  }

  _Stmt _parseStatement() {
    switch (_current.kind) {
      case _TokKind.semicolon:
        _advance();
        return _EmptyStmt();
      case _TokKind.let:
      case _TokKind.constant:
        _advance();
        final name = _expect(_TokKind.identifier, 'nama variabel diharapkan');
        _expect(_TokKind.assign, '"=" diharapkan setelah nama variabel');
        final value = _parseExpression();
        _statementEnd();
        return _VarDecl(name.lexeme, value);
      case _TokKind.function:
        return _parseFunction();
      case _TokKind.ifKeyword:
        return _parseIf();
      case _TokKind.whileKeyword:
        _advance();
        _expect(_TokKind.lparen, '"(" diharapkan');
        final condition = _parseExpression();
        _expect(_TokKind.rparen, '")" diharapkan');
        final body = _parseLoopBody();
        return _WhileStmt(condition, body);
      case _TokKind.forKeyword:
        return _parseFor();
      case _TokKind.returnKeyword:
        _advance();
        _Expr? value;
        if (!_check(_TokKind.semicolon) &&
            !_check(_TokKind.rbrace) &&
            !_check(_TokKind.eof)) {
          value = _parseExpression();
        }
        _statementEnd();
        return _ReturnStmt(value);
      case _TokKind.breakKeyword:
        if (_loopDepth == 0) {
          throw _error('break hanya boleh di dalam loop');
        }
        _advance();
        _statementEnd();
        return _BreakStmt();
      case _TokKind.continueKeyword:
        if (_loopDepth == 0) {
          throw _error('continue hanya boleh di dalam loop');
        }
        _advance();
        _statementEnd();
        return _ContinueStmt();
      case _TokKind.lbrace:
        return _BlockStmt(_parseBlock());
      default:
        if (_check(_TokKind.identifier) && _isAssignmentOp(_peek().kind)) {
          final name = _advance();
          final op = _advance().kind;
          final value = _parseExpression();
          _statementEnd();
          return _AssignStmt(
            name.lexeme,
            op == _TokKind.plusAssign
                ? '+='
                : (op == _TokKind.minusAssign ? '-=' : '='),
            value,
          );
        }
        final expr = _parseExpression();
        _statementEnd();
        return _ExprStmt(expr);
    }
  }

  bool _isAssignmentOp(_TokKind kind) {
    return kind == _TokKind.assign ||
        kind == _TokKind.plusAssign ||
        kind == _TokKind.minusAssign;
  }

  void _statementEnd() {
    if (_match(_TokKind.semicolon)) {
      return;
    }
    if (_check(_TokKind.rbrace) || _check(_TokKind.eof)) {
      return;
    }
    throw _error('";" diharapkan setelah pernyataan');
  }

  _FunctionDecl _parseFunction() {
    final start = _expect(_TokKind.function, '"function" diharapkan');
    final name = _expect(_TokKind.identifier, 'nama fungsi diharapkan');
    _expect(_TokKind.lparen, '"(" diharapkan');
    final params = <String>[];
    if (!_check(_TokKind.rparen)) {
      while (true) {
        final param = _expect(_TokKind.identifier, 'nama parameter diharapkan');
        params.add(param.lexeme);
        if (!_match(_TokKind.comma)) {
          break;
        }
      }
    }
    _expect(_TokKind.rparen, '")" diharapkan');
    final savedLoopDepth = _loopDepth;
    _loopDepth = 0;
    final List<_Stmt> body;
    try {
      body = _parseBlock();
    } finally {
      _loopDepth = savedLoopDepth;
    }
    return _FunctionDecl(
      name.lexeme,
      params,
      body,
      start.line,
      start.column,
    );
  }

  _IfStmt _parseIf() {
    _expect(_TokKind.ifKeyword, '"if" diharapkan');
    _expect(_TokKind.lparen, '"(" diharapkan');
    final condition = _parseExpression();
    _expect(_TokKind.rparen, '")" diharapkan');
    final thenBranch = _parseBody();
    _Stmt? elseBranch;
    if (_match(_TokKind.elseKeyword)) {
      if (_check(_TokKind.ifKeyword)) {
        elseBranch = _parseIf();
      } else {
        elseBranch = _parseBody();
      }
    }
    return _IfStmt(condition, thenBranch, elseBranch);
  }

  _Stmt _parseFor() {
    _expect(_TokKind.forKeyword, '"for" diharapkan');
    _expect(_TokKind.lparen, '"(" diharapkan');

    // for (let x of arr) atau for (x of arr)
    var probe = _index;
    if ((_check(_TokKind.let) || _check(_TokKind.constant)) &&
        probe + 1 < tokens.length &&
        tokens[probe + 1].kind == _TokKind.identifier &&
        probe + 2 < tokens.length &&
        tokens[probe + 2].kind == _TokKind.ofKeyword) {
      _advance();
      final variable = _expect(_TokKind.identifier, 'nama variabel diharapkan');
      _expect(_TokKind.ofKeyword, '"of" diharapkan');
      final iterable = _parseExpression();
      _expect(_TokKind.rparen, '")" diharapkan');
      return _ForOfStmt(variable.lexeme, iterable, _parseLoopBody());
    }
    if (_check(_TokKind.identifier) && _peek().kind == _TokKind.ofKeyword) {
      final variable = _advance();
      _expect(_TokKind.ofKeyword, '"of" diharapkan');
      final iterable = _parseExpression();
      _expect(_TokKind.rparen, '")" diharapkan');
      return _ForOfStmt(variable.lexeme, iterable, _parseLoopBody());
    }

    _Stmt? init;
    if (!_check(_TokKind.semicolon)) {
      if (_check(_TokKind.let) || _check(_TokKind.constant)) {
        _advance();
        final name = _expect(_TokKind.identifier, 'nama variabel diharapkan');
        _expect(_TokKind.assign, '"=" diharapkan');
        init = _VarDecl(name.lexeme, _parseExpression());
      } else if (_check(_TokKind.identifier) && _isAssignmentOp(_peek().kind)) {
        final name = _advance();
        final op = _advance().kind;
        init = _AssignStmt(
          name.lexeme,
          op == _TokKind.plusAssign
              ? '+='
              : (op == _TokKind.minusAssign ? '-=' : '='),
          _parseExpression(),
        );
      } else {
        throw _error('inisialisasi for tidak valid');
      }
    }
    _expect(_TokKind.semicolon, '";" diharapkan');
    _Expr? condition;
    if (!_check(_TokKind.semicolon)) {
      condition = _parseExpression();
    }
    _expect(_TokKind.semicolon, '";" diharapkan');
    _Stmt? update;
    if (!_check(_TokKind.rparen)) {
      if (_check(_TokKind.identifier) && _isAssignmentOp(_peek().kind)) {
        final name = _advance();
        final op = _advance().kind;
        update = _AssignStmt(
          name.lexeme,
          op == _TokKind.plusAssign
              ? '+='
              : (op == _TokKind.minusAssign ? '-=' : '='),
          _parseExpression(),
        );
      } else {
        throw _error('pembaruan for tidak valid');
      }
    }
    _expect(_TokKind.rparen, '")" diharapkan');
    return _ForStmt(init, condition, update, _parseLoopBody());
  }

  _Stmt _parseBody() {
    if (_check(_TokKind.lbrace)) {
      return _BlockStmt(_parseBlock());
    }
    return _parseStatement();
  }

  _Stmt _parseLoopBody() {
    _loopDepth++;
    try {
      return _parseBody();
    } finally {
      _loopDepth--;
    }
  }

  List<_Stmt> _parseBlock() {
    final start = _expect(_TokKind.lbrace, '"{" diharapkan');
    final statements = <_Stmt>[];
    while (!_check(_TokKind.rbrace)) {
      if (_check(_TokKind.eof)) {
        throw _error('"}" tidak ditutup', start);
      }
      statements.add(_parseStatement());
    }
    _expect(_TokKind.rbrace, '"}" diharapkan');
    return statements;
  }

  _Expr _parseExpression() => _parseOr();

  _Expr _parseOr() {
    var left = _parseAnd();
    while (_match(_TokKind.orOr)) {
      left = _LogicalExpr('||', left, _parseAnd());
    }
    return left;
  }

  _Expr _parseAnd() {
    var left = _parseEquality();
    while (_match(_TokKind.andAnd)) {
      left = _LogicalExpr('&&', left, _parseEquality());
    }
    return left;
  }

  _Expr _parseEquality() {
    var left = _parseComparison();
    while (true) {
      if (_match(_TokKind.equal)) {
        left = _BinaryExpr('==', left, _parseComparison());
      } else if (_match(_TokKind.notEqual)) {
        left = _BinaryExpr('!=', left, _parseComparison());
      } else if (_match(_TokKind.strictEqual)) {
        left = _BinaryExpr('===', left, _parseComparison());
      } else if (_match(_TokKind.strictNotEqual)) {
        left = _BinaryExpr('!==', left, _parseComparison());
      } else {
        return left;
      }
    }
  }

  _Expr _parseComparison() {
    var left = _parseAdditive();
    while (true) {
      if (_match(_TokKind.less)) {
        left = _BinaryExpr('<', left, _parseAdditive());
      } else if (_match(_TokKind.lessEqual)) {
        left = _BinaryExpr('<=', left, _parseAdditive());
      } else if (_match(_TokKind.greater)) {
        left = _BinaryExpr('>', left, _parseAdditive());
      } else if (_match(_TokKind.greaterEqual)) {
        left = _BinaryExpr('>=', left, _parseAdditive());
      } else {
        return left;
      }
    }
  }

  _Expr _parseAdditive() {
    var left = _parseMultiplicative();
    while (true) {
      if (_match(_TokKind.plus)) {
        left = _BinaryExpr('+', left, _parseMultiplicative());
      } else if (_match(_TokKind.minus)) {
        left = _BinaryExpr('-', left, _parseMultiplicative());
      } else {
        return left;
      }
    }
  }

  _Expr _parseMultiplicative() {
    var left = _parseUnary();
    while (true) {
      if (_match(_TokKind.star)) {
        left = _BinaryExpr('*', left, _parseUnary());
      } else if (_match(_TokKind.slash)) {
        left = _BinaryExpr('/', left, _parseUnary());
      } else if (_match(_TokKind.percent)) {
        left = _BinaryExpr('%', left, _parseUnary());
      } else {
        return left;
      }
    }
  }

  _Expr _parseUnary() {
    if (_match(_TokKind.bang)) {
      return _UnaryExpr('!', _parseUnary());
    }
    if (_match(_TokKind.minus)) {
      return _UnaryExpr('-', _parseUnary());
    }
    return _parsePostfix();
  }

  _Expr _parsePostfix() {
    var expr = _parsePrimary();
    while (true) {
      if (_match(_TokKind.dot)) {
        final name = _expect(_TokKind.identifier, 'nama properti diharapkan');
        expr = _MemberExpr(expr, name.lexeme);
      } else if (_match(_TokKind.lbracket)) {
        final index = _parseExpression();
        _expect(_TokKind.rbracket, '"]" diharapkan');
        expr = _IndexExpr(expr, index);
      } else if (_match(_TokKind.lparen)) {
        final args = <_Expr>[];
        if (!_check(_TokKind.rparen)) {
          while (true) {
            args.add(_parseExpression());
            if (!_match(_TokKind.comma)) {
              break;
            }
            if (_check(_TokKind.rparen)) {
              break;
            }
          }
        }
        _expect(_TokKind.rparen, '")" diharapkan');
        expr = _CallExpr(expr, args);
      } else {
        return expr;
      }
    }
  }

  _Expr _parsePrimary() {
    final token = _current;
    switch (token.kind) {
      case _TokKind.number:
        _advance();
        return _LiteralExpr(token.value);
      case _TokKind.string:
        _advance();
        return _LiteralExpr(token.value);
      case _TokKind.trueKeyword:
        _advance();
        return _LiteralExpr(true);
      case _TokKind.falseKeyword:
        _advance();
        return _LiteralExpr(false);
      case _TokKind.nullKeyword:
        _advance();
        return _LiteralExpr(null);
      case _TokKind.identifier:
        _advance();
        return _VarExpr(token.lexeme);
      case _TokKind.lparen:
        _advance();
        final expr = _parseExpression();
        _expect(_TokKind.rparen, '")" diharapkan');
        return expr;
      case _TokKind.lbracket:
        _advance();
        final items = <_Expr>[];
        if (!_check(_TokKind.rbracket)) {
          while (true) {
            items.add(_parseExpression());
            if (!_match(_TokKind.comma)) {
              break;
            }
            if (_check(_TokKind.rbracket)) {
              break;
            }
          }
        }
        _expect(_TokKind.rbracket, '"]" diharapkan');
        return _ArrayExpr(items);
      case _TokKind.lbrace:
        _advance();
        final entries = <_ObjectEntry>[];
        if (!_check(_TokKind.rbrace)) {
          while (true) {
            final keyToken = _current;
            if (keyToken.kind == _TokKind.identifier ||
                keyToken.kind == _TokKind.string) {
              _advance();
              final key = keyToken.kind == _TokKind.string
                  ? keyToken.value as String
                  : keyToken.lexeme;
              _expect(_TokKind.colon, '":" diharapkan');
              entries.add(_ObjectEntry(key, _parseExpression()));
            } else {
              throw _error('nama properti objek diharapkan');
            }
            if (!_match(_TokKind.comma)) {
              break;
            }
            if (_check(_TokKind.rbrace)) {
              break;
            }
          }
        }
        _expect(_TokKind.rbrace, '"}" diharapkan');
        return _ObjectExpr(entries);
      default:
        throw _error('ekspresi diharapkan');
    }
  }
}

// ---------------------------------------------------------------------------
// Interpreter
// ---------------------------------------------------------------------------

class _Env {
  _Env([this.parent]);

  final _Env? parent;
  final Map<String, Object?> values = <String, Object?>{};

  void define(String name, Object? value) {
    values[name] = value;
  }

  bool contains(String name) {
    if (values.containsKey(name)) {
      return true;
    }
    return parent?.contains(name) ?? false;
  }

  Object? lookup(String name) {
    if (values.containsKey(name)) {
      return values[name];
    }
    if (parent != null) {
      return parent!.lookup(name);
    }
    return _notFound;
  }

  void assign(String name, Object? value) {
    if (values.containsKey(name)) {
      values[name] = value;
      return;
    }
    if (parent != null && parent!.contains(name)) {
      parent!.assign(name, value);
      return;
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      'variabel "$name" belum didefinisikan',
    );
  }
}

const Object _notFound = Object();

class _ScriptFunction {
  _ScriptFunction(this.decl, this.closure);

  final _FunctionDecl decl;
  final _Env closure;
}

class _ReturnSignal {
  _ReturnSignal(this.value);
  final Object? value;
}

class _BreakSignal {}

class _ContinueSignal {}

/// Namespace API host yang aman untuk plugin (`editor`, `ui`, dst.).
class _HostObject {
  const _HostObject(this.namespace);

  final String namespace;
}

class _Interpreter {
  _Interpreter({
    required this.environment,
    required this.maxSteps,
    required Duration timeout,
    required this.maxOutputChars,
  })  : _deadline = DateTime.now().add(timeout),
        _buffer = environment.text,
        _selectionStart = environment.selectionStart
            .clamp(0, environment.text.length)
            .toInt(),
        _selectionEnd =
            environment.selectionEnd.clamp(0, environment.text.length).toInt() {
    if (_selectionEnd < _selectionStart) {
      final temp = _selectionStart;
      _selectionStart = _selectionEnd;
      _selectionEnd = temp;
    }
  }

  final PluginScriptEnvironment environment;
  final int maxSteps;
  final DateTime _deadline;
  final int maxOutputChars;
  int _steps = 0;
  int _depth = 0;

  String _buffer;
  int _selectionStart;
  int _selectionEnd;
  bool _editorDirty = false;
  final List<String> _messages = <String>[];
  String? _clipboardText;
  int _workspaceReads = 0;

  void executeProgram(List<_Stmt> program, _Env env) {
    _execStatements(program, env);
  }

  void _tick() {
    _steps++;
    if (_steps > maxSteps) {
      throw const PluginScriptException(
        'Batas eksekusi script terlampaui.',
      );
    }
    if ((_steps & 0x3F) == 0 && DateTime.now().isAfter(_deadline)) {
      throw const PluginScriptException('Waktu eksekusi script habis.');
    }
  }

  void _execStatements(List<_Stmt> statements, _Env env) {
    // Deklarasi fungsi di-hoist dalam blok yang sama agar bisa saling memanggil.
    for (final statement in statements) {
      if (statement is _FunctionDecl) {
        env.define(
          statement.name,
          _ScriptFunction(statement, env),
        );
      }
    }
    for (final statement in statements) {
      _tick();
      _execStmt(statement, env);
    }
  }

  void _execStmt(_Stmt statement, _Env env) {
    if (statement is _EmptyStmt || statement is _FunctionDecl) {
      return;
    }
    if (statement is _VarDecl) {
      env.define(statement.name, _eval(statement.initializer, env));
      return;
    }
    if (statement is _AssignStmt) {
      final value = _eval(statement.value, env);
      if (statement.op == '=') {
        env.assign(statement.name, value);
      } else {
        final old = env.lookup(statement.name);
        if (old == _notFound) {
          throw PluginScriptException(
            'Script plugin gagal dijalankan.',
            'variabel "${statement.name}" belum didefinisikan',
          );
        }
        final next =
            statement.op == '+=' ? _add(old, value) : _subtract(old, value);
        env.assign(statement.name, next);
      }
      return;
    }
    if (statement is _ExprStmt) {
      _eval(statement.expr, env);
      return;
    }
    if (statement is _BlockStmt) {
      _execStatements(statement.statements, _Env(env));
      return;
    }
    if (statement is _IfStmt) {
      if (_truthy(_eval(statement.condition, env))) {
        _execStmt(statement.thenBranch, env);
      } else if (statement.elseBranch != null) {
        _execStmt(statement.elseBranch!, env);
      }
      return;
    }
    if (statement is _WhileStmt) {
      while (_truthy(_eval(statement.condition, env))) {
        _tick();
        try {
          _execStmt(statement.body, env);
        } on _BreakSignal {
          break;
        } on _ContinueSignal {
          continue;
        }
      }
      return;
    }
    if (statement is _ForStmt) {
      final loopEnv = _Env(env);
      if (statement.init != null) {
        _execStmt(statement.init!, loopEnv);
      }
      while (true) {
        if (statement.condition != null &&
            !_truthy(_eval(statement.condition!, loopEnv))) {
          break;
        }
        _tick();
        try {
          _execStmt(statement.body, loopEnv);
        } on _BreakSignal {
          break;
        } on _ContinueSignal {
          // lanjut ke pembaruan
        }
        if (statement.update != null) {
          _execStmt(statement.update!, loopEnv);
        }
      }
      return;
    }
    if (statement is _ForOfStmt) {
      final iterable = _eval(statement.iterable, env);
      if (iterable is! List) {
        throw const PluginScriptException(
          'Script plugin gagal dijalankan.',
          'for-of membutuhkan daftar',
        );
      }
      final snapshot = List<Object?>.from(iterable);
      for (final item in snapshot) {
        _tick();
        final itemEnv = _Env(env);
        itemEnv.define(statement.variable, item);
        try {
          _execStmt(statement.body, itemEnv);
        } on _BreakSignal {
          break;
        } on _ContinueSignal {
          continue;
        }
      }
      return;
    }
    if (statement is _ReturnStmt) {
      throw _ReturnSignal(
        statement.value == null ? null : _eval(statement.value!, env),
      );
    }
    if (statement is _BreakStmt) {
      throw _BreakSignal();
    }
    if (statement is _ContinueStmt) {
      throw _ContinueSignal();
    }
  }

  Object? _eval(_Expr expr, _Env env) {
    if (expr is _LiteralExpr) {
      return expr.value;
    }
    if (expr is _VarExpr) {
      final value = env.lookup(expr.name);
      if (value == _notFound) {
        throw PluginScriptException(
          'Script plugin gagal dijalankan.',
          'variabel "${expr.name}" belum didefinisikan',
        );
      }
      return value;
    }
    if (expr is _ArrayExpr) {
      final items = <Object?>[];
      for (final item in expr.items) {
        if (items.length >= kPluginScriptMaxListLength) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'daftar terlalu panjang',
          );
        }
        items.add(_eval(item, env));
      }
      return items;
    }
    if (expr is _ObjectExpr) {
      if (expr.entries.length > kPluginScriptMaxMapEntries) {
        throw const PluginScriptException(
          'Script plugin gagal dijalankan.',
          'objek terlalu besar',
        );
      }
      final map = <String, Object?>{};
      for (final entry in expr.entries) {
        map[entry.key] = _eval(entry.value, env);
      }
      return map;
    }
    if (expr is _UnaryExpr) {
      final value = _eval(expr.operand, env);
      if (expr.op == '!') {
        return !_truthy(value);
      }
      if (value is! num) {
        throw const PluginScriptException(
          'Script plugin gagal dijalankan.',
          'operator minus membutuhkan angka',
        );
      }
      return -value;
    }
    if (expr is _LogicalExpr) {
      final left = _eval(expr.left, env);
      if (expr.op == '&&') {
        return _truthy(left) ? _eval(expr.right, env) : left;
      }
      return _truthy(left) ? left : _eval(expr.right, env);
    }
    if (expr is _BinaryExpr) {
      final left = _eval(expr.left, env);
      final right = _eval(expr.right, env);
      return _binary(expr.op, left, right);
    }
    if (expr is _MemberExpr) {
      final object = _eval(expr.object, env);
      return _getProperty(object, expr.name);
    }
    if (expr is _IndexExpr) {
      final object = _eval(expr.object, env);
      final index = _eval(expr.index, env);
      return _getIndex(object, index);
    }
    if (expr is _CallExpr) {
      _tick();
      final callee = expr.callee;
      if (callee is _MemberExpr) {
        final receiver = _eval(callee.object, env);
        final args = expr.arguments
            .map((argument) => _eval(argument, env))
            .toList(growable: false);
        return _callMethod(receiver, callee.name, args);
      }
      final args = expr.arguments
          .map((argument) => _eval(argument, env))
          .toList(growable: false);
      if (callee is _VarExpr) {
        final value = env.lookup(callee.name);
        if (value == _notFound) {
          if (_builtinNames.contains(callee.name)) {
            return _callBuiltin(callee.name, args);
          }
          throw PluginScriptException(
            'Script plugin gagal dijalankan.',
            'fungsi "${callee.name}" tidak dikenal',
          );
        }
        if (value is! _ScriptFunction) {
          throw PluginScriptException(
            'Script plugin gagal dijalankan.',
            '"${callee.name}" bukan fungsi',
          );
        }
        return _callFunction(value, args);
      }
      final value = _eval(callee, env);
      if (value is! _ScriptFunction) {
        throw const PluginScriptException(
          'Script plugin gagal dijalankan.',
          'nilai yang dipanggil bukan fungsi',
        );
      }
      return _callFunction(value, args);
    }
    throw const PluginScriptException(
      'Script plugin gagal dijalankan.',
      'ekspresi tidak dikenal',
    );
  }

  Object? _callFunction(_ScriptFunction function, List<Object?> args) {
    if (_depth >= kPluginScriptMaxCallDepth) {
      throw const PluginScriptException(
        'Pemanggilan fungsi script terlalu dalam.',
      );
    }
    final params = function.decl.params;
    if (args.length != params.length) {
      throw PluginScriptException(
        'Script plugin gagal dijalankan.',
        'fungsi "${function.decl.name}" membutuhkan ${params.length} argumen',
      );
    }
    _depth++;
    final callEnv = _Env(function.closure);
    for (var i = 0; i < params.length; i++) {
      callEnv.define(params[i], args[i]);
    }
    try {
      _execStatements(function.decl.body, callEnv);
      return null;
    } on _ReturnSignal catch (signal) {
      return signal.value;
    } finally {
      _depth--;
    }
  }

  Object? _callBuiltin(String name, List<Object?> args) {
    switch (name) {
      case 'fail':
        if (args.length != 1) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'fail() membutuhkan satu argumen',
          );
        }
        throw PluginScriptException(
          'Script plugin gagal dijalankan.',
          _stringify(args[0]),
        );
      case 'len':
        if (args.length != 1) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'len() membutuhkan satu argumen',
          );
        }
        final value = args[0];
        if (value is String) {
          return value.length;
        }
        if (value is List) {
          return value.length;
        }
        if (value is Map) {
          return value.length;
        }
        throw const PluginScriptException(
          'Script plugin gagal dijalankan.',
          'len() hanya untuk teks, daftar, atau objek',
        );
      case 'lines':
        if (args.length != 1 || args[0] is! String) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'lines() membutuhkan teks',
          );
        }
        final text = args[0] as String;
        final result = text.split(RegExp(r'\r\n|\r|\n'));
        _checkListLength(result.length);
        return result;
      case 'range':
        return _range(args);
      case 'str':
        if (args.length != 1) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'str() membutuhkan satu argumen',
          );
        }
        return _stringify(args[0]);
      default:
        throw PluginScriptException(
          'Script plugin gagal dijalankan.',
          'fungsi "$name" tidak dikenal',
        );
    }
  }

  List<Object?> _range(List<Object?> args) {
    if (args.isEmpty || args.length > 3) {
      throw const PluginScriptException(
        'Script plugin gagal dijalankan.',
        'range() membutuhkan 1-3 argumen',
      );
    }
    final numbers = <int>[];
    for (final arg in args) {
      if (arg is! num || arg != arg.truncate()) {
        throw const PluginScriptException(
          'Script plugin gagal dijalankan.',
          'range() hanya menerima bilangan bulat',
        );
      }
      numbers.add(arg.toInt());
    }
    int start;
    int end;
    int step;
    if (numbers.length == 1) {
      start = 0;
      end = numbers[0];
      step = 1;
    } else {
      start = numbers[0];
      end = numbers[1];
      step = numbers.length == 3 ? numbers[2] : 1;
    }
    if (step == 0) {
      throw const PluginScriptException(
        'Script plugin gagal dijalankan.',
        'langkah range() tidak boleh nol',
      );
    }
    final count = end <= start
        ? (step > 0 ? 0 : ((start - end + (-step) - 1) ~/ (-step)))
        : (step < 0 ? 0 : ((end - start + step - 1) ~/ step));
    if (count > kPluginScriptMaxListLength) {
      throw const PluginScriptException(
        'Script plugin gagal dijalankan.',
        'range() terlalu panjang',
      );
    }
    final result = <Object?>[];
    if (step > 0) {
      for (var i = start; i < end; i += step) {
        result.add(i);
      }
    } else {
      for (var i = start; i > end; i += step) {
        result.add(i);
      }
    }
    return result;
  }

  Object? _getProperty(Object? object, String name) {
    if (object is _HostObject) {
      return _getHostProperty(object.namespace, name);
    }
    if (object is String) {
      if (name == 'length') {
        return object.length;
      }
      throw PluginScriptException(
        'Script plugin gagal dijalankan.',
        'properti "$name" tidak ada pada teks',
      );
    }
    if (object is List) {
      if (name == 'length') {
        return object.length;
      }
      throw PluginScriptException(
        'Script plugin gagal dijalankan.',
        'properti "$name" tidak ada pada daftar',
      );
    }
    if (object is Map) {
      if (object.containsKey(name)) {
        return object[name];
      }
      if (name == 'length') {
        return object.length;
      }
      return null;
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      'properti "$name" tidak bisa dibaca',
    );
  }

  Object? _getIndex(Object? object, Object? index) {
    if (object is String) {
      final i = _requireInt(index, 'indeks teks');
      if (i < 0 || i >= object.length) {
        return null;
      }
      return object.substring(i, i + 1);
    }
    if (object is List) {
      final i = _requireInt(index, 'indeks daftar');
      if (i < 0 || i >= object.length) {
        return null;
      }
      return object[i];
    }
    if (object is Map) {
      return object[_stringify(index)];
    }
    throw const PluginScriptException(
      'Script plugin gagal dijalankan.',
      'nilai tidak bisa diindeks',
    );
  }

  int _requireInt(Object? value, String label) {
    if (value is int) {
      return value;
    }
    if (value is num && value == value.truncate()) {
      return value.toInt();
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      '$label harus bilangan bulat',
    );
  }

  num _requireNumber(Object? value, String label) {
    if (value is num) {
      return value;
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      '$label harus angka',
    );
  }

  String _requireString(Object? value, String label) {
    if (value is String) {
      return value;
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      '$label harus teks',
    );
  }

  Object? _getHostProperty(String namespace, String name) {
    switch (namespace) {
      case 'editor':
        switch (name) {
          case 'text':
            return _buffer;
          case 'selectionStart':
            return _selectionStart;
          case 'selectionEnd':
            return _selectionEnd;
          case 'selection':
            return _buffer.substring(_selectionStart, _selectionEnd);
          case 'length':
            return _buffer.length;
        }
        throw PluginScriptException(
          'Script plugin gagal dijalankan.',
          'properti editor.$name tidak ada',
        );
      default:
        throw PluginScriptException(
          'Script plugin gagal dijalankan.',
          'properti $namespace.$name tidak ada',
        );
    }
  }

  Object? _callMethod(Object? target, String name, List<Object?> args) {
    if (target is _HostObject) {
      return _callHostMethod(target.namespace, name, args);
    }
    if (target is String) {
      return _callStringMethod(target, name, args);
    }
    if (target is List) {
      return _callListMethod(target, name, args);
    }
    if (target is Map) {
      return _callMapMethod(target, name, args);
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      'metode "$name" tidak tersedia untuk nilai ini',
    );
  }

  Object? _callStringMethod(
    String text,
    String name,
    List<Object?> args,
  ) {
    switch (name) {
      case 'trim':
        _expectArgs(args, 0, name);
        return text.trim();
      case 'trimStart':
        _expectArgs(args, 0, name);
        return text.trimLeft();
      case 'trimEnd':
        _expectArgs(args, 0, name);
        return text.trimRight();
      case 'toUpperCase':
        _expectArgs(args, 0, name);
        return text.toUpperCase();
      case 'toLowerCase':
        _expectArgs(args, 0, name);
        return text.toLowerCase();
      case 'split':
        if (args.isEmpty || args.length > 2) {
          _argError(name, '1-2 argumen');
        }
        final separator = _requireString(args[0], '$name()');
        List<String> parts;
        if (separator.isEmpty) {
          parts = text.split('');
        } else {
          parts = text.split(separator);
        }
        if (args.length == 2) {
          final limit = _requireInt(args[1], '$name()');
          if (limit < 0) {
            _argError(name, 'batas tidak boleh negatif');
          }
          if (parts.length > limit) {
            parts = parts.sublist(0, limit);
          }
        }
        _checkListLength(parts.length);
        return <Object?>[...parts];
      case 'substring':
        if (args.isEmpty || args.length > 2) {
          _argError(name, '1-2 argumen');
        }
        final length = text.length;
        final start = _requireInt(args[0], '$name()').clamp(0, length).toInt();
        final end = args.length == 2
            ? _requireInt(args[1], '$name()').clamp(0, length).toInt()
            : length;
        if (start > end) {
          return text.substring(end, start);
        }
        return text.substring(start, end);
      case 'slice':
        if (args.isEmpty || args.length > 2) {
          _argError(name, '1-2 argumen');
        }
        final length = text.length;
        var start = _requireInt(args[0], '$name()');
        var end = args.length == 2 ? _requireInt(args[1], '$name()') : length;
        if (start < 0) {
          start = length + start;
        }
        if (end < 0) {
          end = length + end;
        }
        start = start.clamp(0, length).toInt();
        end = end.clamp(0, length).toInt();
        if (end < start) {
          end = start;
        }
        return text.substring(start, end);
      case 'startsWith':
        if (args.length != 1) {
          _argError(name, '1 argumen');
        }
        return text.startsWith(_requireString(args[0], '$name()'));
      case 'endsWith':
        if (args.length != 1) {
          _argError(name, '1 argumen');
        }
        return text.endsWith(_requireString(args[0], '$name()'));
      case 'includes':
        if (args.length != 1) {
          _argError(name, '1 argumen');
        }
        return text.contains(_requireString(args[0], '$name()'));
      case 'indexOf':
        if (args.isEmpty || args.length > 2) {
          _argError(name, '1-2 argumen');
        }
        final needle = _requireString(args[0], '$name()');
        final from = args.length == 2
            ? _requireInt(args[1], '$name()').clamp(0, text.length).toInt()
            : 0;
        return text.indexOf(needle, from);
      case 'replace':
        if (args.length != 2) {
          _argError(name, '2 argumen');
        }
        final from = _requireString(args[0], '$name()');
        final to = _requireString(args[1], '$name()');
        final result = text.replaceFirst(from, to);
        _checkString(result: result);
        return result;
      case 'replaceAll':
        if (args.length != 2) {
          _argError(name, '2 argumen');
        }
        final from = _requireString(args[0], '$name()');
        final to = _requireString(args[1], '$name()');
        final result = text.replaceAll(from, to);
        _checkString(result: result);
        return result;
      case 'charAt':
        if (args.length != 1) {
          _argError(name, '1 argumen');
        }
        final i = _requireInt(args[0], '$name()');
        if (i < 0 || i >= text.length) {
          return '';
        }
        return text.substring(i, i + 1);
      case 'repeat':
        if (args.length != 1) {
          _argError(name, '1 argumen');
        }
        final count = _requireInt(args[0], '$name()');
        if (count < 0) {
          _argError(name, 'jumlah tidak boleh negatif');
        }
        if (text.isEmpty || count == 0) {
          return '';
        }
        if (count > kPluginScriptMaxStringLength ||
            text.length * count > kPluginScriptMaxStringLength) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'teks terlalu panjang',
          );
        }
        return text * count;
      case 'padStart':
      case 'padEnd':
        if (args.isEmpty || args.length > 2) {
          _argError(name, '1-2 argumen');
        }
        final width = _requireInt(args[0], '$name()');
        if (width > kPluginScriptMaxStringLength) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'teks terlalu panjang',
          );
        }
        final pad = args.length == 2 ? _requireString(args[1], '$name()') : ' ';
        if (pad.isEmpty) {
          return text;
        }
        return name == 'padStart'
            ? text.padLeft(width, pad)
            : text.padRight(width, pad);
      case 'lines':
        _expectArgs(args, 0, name);
        final parts = text.split(RegExp(r'\r\n|\r|\n'));
        _checkListLength(parts.length);
        return <Object?>[...parts];
      default:
        throw PluginScriptException(
          'Script plugin gagal dijalankan.',
          'metode teks "$name" tidak dikenal',
        );
    }
  }

  Object? _callListMethod(List<Object?> list, String name, List<Object?> args) {
    switch (name) {
      case 'push':
        if (args.isEmpty) {
          _argError(name, 'minimal 1 argumen');
        }
        if (list.length + args.length > kPluginScriptMaxListLength) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'daftar terlalu panjang',
          );
        }
        list.addAll(args);
        return list.length;
      case 'pop':
        _expectArgs(args, 0, name);
        return list.isEmpty ? null : list.removeLast();
      case 'join':
        if (args.length > 1) {
          _argError(name, '0-1 argumen');
        }
        final separator =
            args.isEmpty ? '' : _requireString(args[0], '$name()');
        final joined = list.map(_stringify).join(separator);
        _checkString(result: joined);
        return joined;
      case 'slice':
        if (args.isEmpty || args.length > 2) {
          _argError(name, '1-2 argumen');
        }
        final length = list.length;
        var start = _requireInt(args[0], '$name()');
        var end = args.length == 2 ? _requireInt(args[1], '$name()') : length;
        if (start < 0) {
          start = length + start;
        }
        if (end < 0) {
          end = length + end;
        }
        start = start.clamp(0, length).toInt();
        end = end.clamp(0, length).toInt();
        if (end < start) {
          end = start;
        }
        return <Object?>[...list.sublist(start, end)];
      case 'includes':
        if (args.length != 1) {
          _argError(name, '1 argumen');
        }
        return list.any((item) => _valuesEqual(item, args[0]));
      case 'indexOf':
        if (args.length != 1) {
          _argError(name, '1 argumen');
        }
        for (var i = 0; i < list.length; i++) {
          if (_valuesEqual(list[i], args[0])) {
            return i;
          }
        }
        return -1;
      case 'reverse':
        _expectArgs(args, 0, name);
        final reversed = list.reversed.toList();
        list
          ..clear()
          ..addAll(reversed);
        return list;
      case 'sort':
        if (args.length > 1) {
          _argError(name, '0-1 argumen');
        }
        if (args.isNotEmpty && args[0] is! _ScriptFunction) {
          _argError(name, 'pembanding harus fungsi');
        }
        final comparator = args.isEmpty ? null : args[0] as _ScriptFunction;
        final indexed = <MapEntry<int, Object?>>[];
        for (var i = 0; i < list.length; i++) {
          indexed.add(MapEntry(i, list[i]));
        }
        indexed.sort((a, b) {
          _tick();
          if (comparator != null) {
            final result =
                _callFunction(comparator, <Object?>[a.value, b.value]);
            if (result is! num) {
              throw const PluginScriptException(
                'Script plugin gagal dijalankan.',
                'pembanding sort harus mengembalikan angka',
              );
            }
            if (result != 0) {
              return result > 0 ? 1 : -1;
            }
            return a.key.compareTo(b.key);
          }
          final comparison = _stringify(a.value).compareTo(_stringify(b.value));
          if (comparison != 0) {
            return comparison;
          }
          return a.key.compareTo(b.key);
        });
        list
          ..clear()
          ..addAll(indexed.map((entry) => entry.value));
        return list;
      case 'concat':
        if (args.length != 1) {
          _argError(name, '1 argumen');
        }
        final other = args[0];
        if (other is! List) {
          _argError(name, 'argumen harus daftar');
        }
        if (list.length + other.length > kPluginScriptMaxListLength) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'daftar terlalu panjang',
          );
        }
        return <Object?>[...list, ...other];
      case 'map':
        if (args.length != 1 || args[0] is! _ScriptFunction) {
          _argError(name, '1 fungsi');
        }
        final fn = args[0] as _ScriptFunction;
        final result = <Object?>[];
        for (final item in List<Object?>.from(list)) {
          _tick();
          result.add(_callFunction(fn, <Object?>[item]));
          _checkListLength(result.length);
        }
        return result;
      case 'filter':
        if (args.length != 1 || args[0] is! _ScriptFunction) {
          _argError(name, '1 fungsi');
        }
        final fn = args[0] as _ScriptFunction;
        final result = <Object?>[];
        for (final item in List<Object?>.from(list)) {
          _tick();
          if (_truthy(_callFunction(fn, <Object?>[item]))) {
            result.add(item);
          }
        }
        _checkListLength(result.length);
        return result;
      case 'forEach':
        if (args.length != 1 || args[0] is! _ScriptFunction) {
          _argError(name, '1 fungsi');
        }
        final fn = args[0] as _ScriptFunction;
        for (final item in List<Object?>.from(list)) {
          _tick();
          _callFunction(fn, <Object?>[item]);
        }
        return null;
      case 'clear':
        _expectArgs(args, 0, name);
        list.clear();
        return null;
      default:
        throw PluginScriptException(
          'Script plugin gagal dijalankan.',
          'metode daftar "$name" tidak dikenal',
        );
    }
  }

  Object? _callMapMethod(
      Map<Object?, Object?> map, String name, List<Object?> args) {
    switch (name) {
      case 'has':
        if (args.length != 1) {
          _argError(name, '1 argumen');
        }
        return map.containsKey(args[0]);
      case 'get':
        if (args.length != 1) {
          _argError(name, '1 argumen');
        }
        return map[args[0]];
      case 'keys':
        _expectArgs(args, 0, name);
        final keys = map.keys.map(_stringify).toList();
        _checkListLength(keys.length);
        return <Object?>[...keys];
      case 'values':
        _expectArgs(args, 0, name);
        final values = map.values.toList();
        _checkListLength(values.length);
        return <Object?>[...values];
      default:
        throw PluginScriptException(
          'Script plugin gagal dijalankan.',
          'metode objek "$name" tidak dikenal',
        );
    }
  }

  Object? _callHostMethod(String namespace, String name, List<Object?> args) {
    switch (namespace) {
      case 'editor':
        return _callEditorMethod(name, args);
      case 'ui':
        return _callUiMethod(name, args);
      case 'workspace':
        return _callWorkspaceMethod(name, args);
      case 'clipboard':
        return _callClipboardMethod(name, args);
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      'namespace "$namespace" tidak dikenal',
    );
  }

  Object? _callEditorMethod(String name, List<Object?> args) {
    _requirePermission('editor:write');
    switch (name) {
      case 'insert':
        _expectArgs(args, 1, 'editor.insert');
        return _editInsert(_requireString(args[0], 'editor.insert()'));
      case 'replaceSelection':
        _expectArgs(args, 1, 'editor.replaceSelection');
        return _editInsert(
          _requireString(args[0], 'editor.replaceSelection()'),
        );
      case 'deleteSelection':
        _expectArgs(args, 0, 'editor.deleteSelection');
        return _editInsert('');
      case 'setSelection':
        if (args.length != 2) {
          _argError('editor.setSelection', '2 argumen');
        }
        final first = _requireInt(args[0], 'editor.setSelection()');
        final second = _requireInt(args[1], 'editor.setSelection()');
        final a = first.clamp(0, _buffer.length).toInt();
        final b = second.clamp(0, _buffer.length).toInt();
        _selectionStart = a < b ? a : b;
        _selectionEnd = a < b ? b : a;
        return null;
      case 'selectAll':
        _expectArgs(args, 0, 'editor.selectAll');
        _selectionStart = 0;
        _selectionEnd = _buffer.length;
        return null;
      case 'lineAt':
        _expectArgs(args, 1, 'editor.lineAt');
        final index = _requireInt(args[0], 'editor.lineAt()');
        final lines = _buffer.split('\n');
        if (index < 0 || index >= lines.length) {
          return null;
        }
        return lines[index];
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      'metode editor.$name tidak dikenal',
    );
  }

  Object? _editInsert(String inserted) {
    final next = _buffer.substring(0, _selectionStart) +
        inserted +
        _buffer.substring(_selectionEnd);
    if (next.length > kPluginScriptMaxStringLength) {
      throw const PluginScriptException(
        'Script plugin gagal dijalankan.',
        'teks hasil edit terlalu panjang',
      );
    }
    final caret = _selectionStart + inserted.length;
    _buffer = next;
    _selectionStart = caret;
    _selectionEnd = caret;
    _editorDirty = true;
    return _buffer;
  }

  Object? _callUiMethod(String name, List<Object?> args) {
    switch (name) {
      case 'notify':
        _requirePermission('ui:notify');
        _expectArgs(args, 1, 'ui.notify');
        final message = _requireString(args[0], 'ui.notify()').trim();
        if (message.isEmpty) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'pesan ui.notify() kosong',
          );
        }
        if (message.length > kPluginScriptMaxMessageLength) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'pesan ui.notify() terlalu panjang',
          );
        }
        if (_messages.length >= kPluginScriptMaxMessages) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'terlalu banyak pesan ui.notify()',
          );
        }
        _messages.add(message);
        return null;
      case 'confirm':
        _expectArgs(args, 1, 'ui.confirm');
        final message = _requireString(args[0], 'ui.confirm()').trim();
        if (message.isEmpty || message.length > kPluginScriptMaxMessageLength) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'pesan ui.confirm() tidak valid',
          );
        }
        if (environment.confirmAll) {
          return true;
        }
        throw PluginScriptConfirmationRequired(message);
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      'metode ui.$name tidak dikenal',
    );
  }

  Object? _callWorkspaceMethod(String name, List<Object?> args) {
    _requirePermission('workspace:read');
    switch (name) {
      case 'listFiles':
        _expectArgs(args, 0, 'workspace.listFiles');
        final lister = environment.workspaceFiles;
        if (lister == null) {
          throw const PluginScriptException(
            'Akses workspace tidak tersedia.',
          );
        }
        final files = lister().take(kPluginScriptMaxWorkspaceFiles).toList();
        _checkListLength(files.length);
        return <Object?>[...files];
      case 'readText':
        _expectArgs(args, 1, 'workspace.readText');
        final path = _requireString(args[0], 'workspace.readText()');
        if (_workspaceReads >= kPluginScriptMaxWorkspaceReadCalls) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'terlalu banyak baca workspace',
          );
        }
        _workspaceReads++;
        final reader = environment.readWorkspaceText;
        if (reader == null) {
          throw const PluginScriptException(
            'Akses workspace tidak tersedia.',
          );
        }
        final text = reader(path);
        if (text != null && text.length > kPluginScriptMaxWorkspaceReadChars) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'file terlalu besar untuk dibaca plugin',
          );
        }
        return text;
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      'metode workspace.$name tidak dikenal',
    );
  }

  Object? _callClipboardMethod(String name, List<Object?> args) {
    _requirePermission('clipboard:write');
    switch (name) {
      case 'write':
        _expectArgs(args, 1, 'clipboard.write');
        final value = _requireString(args[0], 'clipboard.write()');
        if (value.length > kPluginScriptMaxClipboardChars) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'teks clipboard terlalu panjang',
          );
        }
        _clipboardText = value;
        return null;
    }
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      'metode clipboard.$name tidak dikenal',
    );
  }

  void _requirePermission(String permission) {
    if (!environment.permissions.contains(permission)) {
      throw PluginScriptException(
        'Izin plugin tidak mencukupi.',
        permission,
      );
    }
  }

  void _expectArgs(List<Object?> args, int count, String name) {
    if (args.length != count) {
      _argError(name, '$count argumen');
    }
  }

  Never _argError(String name, String expected) {
    throw PluginScriptException(
      'Script plugin gagal dijalankan.',
      '$name() membutuhkan $expected',
    );
  }

  void _checkString({String? result}) {
    if (result != null && result.length > kPluginScriptMaxStringLength) {
      throw const PluginScriptException(
        'Script plugin gagal dijalankan.',
        'teks terlalu panjang',
      );
    }
  }

  void _checkListLength(int length) {
    if (length > kPluginScriptMaxListLength) {
      throw const PluginScriptException(
        'Script plugin gagal dijalankan.',
        'daftar terlalu panjang',
      );
    }
  }

  Object? _binary(String op, Object? left, Object? right) {
    switch (op) {
      case '+':
        return _add(left, right);
      case '-':
        return _subtract(left, right);
      case '*':
        final a = _requireNumber(left, 'operasi *');
        final b = _requireNumber(right, 'operasi *');
        return a * b;
      case '/':
        final a = _requireNumber(left, 'operasi /');
        final b = _requireNumber(right, 'operasi /');
        if (b == 0) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'pembagian dengan nol',
          );
        }
        return a / b;
      case '%':
        final a = _requireNumber(left, 'operasi %');
        final b = _requireNumber(right, 'operasi %');
        if (b == 0) {
          throw const PluginScriptException(
            'Script plugin gagal dijalankan.',
            'pembagian dengan nol',
          );
        }
        return a % b;
      case '<':
      case '<=':
      case '>':
      case '>=':
        return _compare(op, left, right);
      case '==':
      case '===':
        return _valuesEqual(left, right);
      case '!=':
      case '!==':
        return !_valuesEqual(left, right);
      default:
        throw PluginScriptException(
          'Script plugin gagal dijalankan.',
          'operator "$op" tidak dikenal',
        );
    }
  }

  Object? _add(Object? left, Object? right) {
    if (left is String || right is String) {
      if ((left is List || left is Map) && left is! String) {
        // Biarkan daftar/objek gagal diubah menjadi teks agar bug cepat ketahuan.
        throw const PluginScriptException(
          'Script plugin gagal dijalankan.',
          'daftar atau objek tidak bisa digabung dengan teks',
        );
      }
      if ((right is List || right is Map) && right is! String) {
        throw const PluginScriptException(
          'Script plugin gagal dijalankan.',
          'daftar atau objek tidak bisa digabung dengan teks',
        );
      }
      final result = '${_stringify(left)}${_stringify(right)}';
      _checkString(result: result);
      return result;
    }
    if (left is num && right is num) {
      return left + right;
    }
    throw const PluginScriptException(
      'Script plugin gagal dijalankan.',
      'operator + membutuhkan angka atau teks',
    );
  }

  Object? _subtract(Object? left, Object? right) {
    final a = _requireNumber(left, 'operasi -');
    final b = _requireNumber(right, 'operasi -');
    return a - b;
  }

  bool _compare(String op, Object? left, Object? right) {
    int comparison;
    if (left is num && right is num) {
      comparison = left.compareTo(right);
    } else if (left is String && right is String) {
      comparison = left.compareTo(right);
    } else {
      throw PluginScriptException(
        'Script plugin gagal dijalankan.',
        'operator $op tidak bisa membandingkan nilai ini',
      );
    }
    switch (op) {
      case '<':
        return comparison < 0;
      case '<=':
        return comparison <= 0;
      case '>':
        return comparison > 0;
      case '>=':
        return comparison >= 0;
      default:
        return false;
    }
  }

  bool _valuesEqual(Object? left, Object? right) {
    if (left == null || right == null) {
      return left == null && right == null;
    }
    if (left is num && right is num) {
      return left == right;
    }
    if (left is String && right is String) {
      return left == right;
    }
    if (left is bool && right is bool) {
      return left == right;
    }
    return identical(left, right);
  }

  bool _truthy(Object? value) {
    if (value == null) {
      return false;
    }
    if (value is bool) {
      return value;
    }
    if (value is num) {
      return value != 0 && !value.isNaN;
    }
    if (value is String) {
      return value.isNotEmpty;
    }
    return true;
  }

  String _stringify(Object? value) {
    if (value == null) {
      return 'null';
    }
    if (value is String) {
      return value;
    }
    if (value is num) {
      if (value is double &&
          value.isFinite &&
          value == value.truncateToDouble()) {
        return value.toInt().toString();
      }
      return value.toString();
    }
    if (value is bool) {
      return value ? 'true' : 'false';
    }
    return value.toString();
  }

  PluginScriptOutcome toOutcome(Object? returned) {
    final messages = List<String>.unmodifiable(_messages);
    if (returned == null) {
      return _finishOutcome(
        text: _editorDirty ? _buffer : null,
        messages: messages,
      );
    }
    if (returned is String) {
      if (returned.length > maxOutputChars) {
        throw const PluginScriptException('Hasil script terlalu besar.');
      }
      return _finishOutcome(text: returned, messages: messages);
    }
    if (returned is Map) {
      final textValue = returned['text'];
      final messageValue = returned['message'];
      if (textValue != null && textValue is! String) {
        throw const PluginScriptException(
          'Hasil script tidak valid.',
          'text harus teks',
        );
      }
      if (messageValue != null && messageValue is! String) {
        throw const PluginScriptException(
          'Hasil script tidak valid.',
          'message harus teks',
        );
      }
      final text = textValue as String?;
      final message = messageValue as String?;
      if (text != null && text.length > maxOutputChars) {
        throw const PluginScriptException('Hasil script terlalu besar.');
      }
      if (message != null && message.length > kPluginScriptMaxMessageLength) {
        throw const PluginScriptException(
          'Hasil script tidak valid.',
          'message terlalu panjang',
        );
      }
      return _finishOutcome(
        text: text ?? (_editorDirty ? _buffer : null),
        message: message,
        messages: messages,
      );
    }
    throw PluginScriptException(
      'Hasil script tidak valid.',
      'tipe ${returned.runtimeType}',
    );
  }

  PluginScriptOutcome _finishOutcome({
    required String? text,
    String? message,
    required List<String> messages,
  }) {
    final usesEditor = _editorDirty && text == _buffer;
    return PluginScriptOutcome(
      text: text,
      message: message,
      messages: messages,
      clipboardText: _clipboardText,
      selectionStart: usesEditor ? _selectionStart : null,
      selectionEnd: usesEditor ? _selectionEnd : null,
    );
  }
}

const Set<String> _builtinNames = <String>{
  'fail',
  'len',
  'lines',
  'range',
  'str',
};
