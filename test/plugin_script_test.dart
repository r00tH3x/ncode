import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/plugin_script.dart';

const PluginScriptEnvironment defaultEnv = PluginScriptEnvironment(
  text: 'c\na\nb',
  selectionStart: 0,
  selectionEnd: 0,
  languageId: 'plaintext',
  fileName: 'catatan.txt',
);

PluginScriptOutcome run(
  String source, {
  PluginScriptEnvironment environment = defaultEnv,
  int maxSteps = kPluginScriptMaxSteps,
  Duration timeout = const Duration(seconds: 5),
  int maxOutputChars = kPluginScriptMaxOutputChars,
}) {
  return runPluginScript(
    source,
    environment: environment,
    maxSteps: maxSteps,
    timeout: timeout,
    maxOutputChars: maxOutputChars,
  );
}

PluginScriptException captureError(void Function() action) {
  try {
    action();
  } on PluginScriptException catch (error) {
    return error;
  }
  throw StateError('tidak melempar PluginScriptException');
}

void main() {
  group('dasar script', () {
    test('mengembalikan teks baru', () {
      final outcome = run(
        'return text.toUpperCase();',
        environment: const PluginScriptEnvironment(text: 'halo'),
      );
      expect(outcome.text, 'HALO');
      expect(outcome.message, isNull);
    });

    test('membaca selection, posisi, bahasa, dan nama file', () {
      final outcome = run(
        'return text.slice(0, selectionStart) + "[" + selection + "]" + '
        'text.slice(selectionEnd) + "|" + language + "|" + fileName;',
        environment: const PluginScriptEnvironment(
          text: 'abcdef',
          selectionStart: 1,
          selectionEnd: 4,
          languageId: 'javascript',
          fileName: 'app.js',
        ),
      );
      expect(outcome.text, 'a[bcd]ef|javascript|app.js');
    });

    test('mengembalikan objek dengan teks dan pesan', () {
      final outcome = run(
        'return { text: "hasil", message: "Selesai." };',
      );
      expect(outcome.text, 'hasil');
      expect(outcome.message, 'Selesai.');
    });

    test('tanpa return berarti tidak ada perubahan', () {
      final outcome = run('let x = 1;');
      expect(outcome.text, isNull);
      expect(outcome.message, isNull);
    });

    test('mengurutkan baris dengan lines dan sort', () {
      final outcome = run(
        'let lines = text.lines();\n'
        'lines.sort();\n'
        'return { text: lines.join("\\n"), message: "Baris diurutkan." };',
      );
      expect(outcome.text, 'a\nb\nc');
      expect(outcome.message, 'Baris diurutkan.');
    });

    test('komentar, string escape, dan operator', () {
      final outcome = run(r'''
// komentar baris
/* komentar blok */
let name = "Ncode\t\u0041";
let value = (2 + 3) * 4 % 7;
return { text: name + "=" + str(value), message: "ok" };
''');
      expect(outcome.text, 'Ncode\tA=6');
      expect(outcome.message, 'ok');
    });
  });

  group('kontrol alur dan fungsi', () {
    test('if/else if/else, for, break, continue', () {
      final outcome = run('''
let out = [];
for (let i = 0; i < 6; i += 1) {
  if (i == 2) {
    continue;
  }
  if (i == 5) {
    break;
  }
  if (i % 2 == 0) {
    out.push("e" + str(i));
  } else {
    out.push("o" + str(i));
  }
}
return out.join(",");
''');
      expect(outcome.text, 'e0,o1,o3,e4');
    });

    test('while dan for-of dengan range', () {
      final outcome = run('''
let total = 0;
for (let n of range(1, 5)) {
  total += n;
}
let i = 0;
while (i < 3) {
  total += i;
  i += 1;
}
return str(total);
''');
      expect(outcome.text, '13');
    });

    test('fungsi di-hoist, rekursif, dan mengembalikan nilai', () {
      final outcome = run('''
return str(fact(6)) + ":" + double(4);

function fact(n) {
  if (n <= 1) {
    return 1;
  }
  return n * fact(n - 1);
}

function double(x) {
  return x * 2;
}
''');
      expect(outcome.text, '720:8');
    });

    test('map dan filter dengan fungsi bernama', () {
      final outcome = run('''
function addOne(x) {
  return x + 1;
}
function isEven(x) {
  return x % 2 == 0;
}
let nums = range(1, 6).map(addOne).filter(isEven);
return nums.join("-");
''');
      expect(outcome.text, '2-4-6');
    });
  });

  group('metode bawaan', () {
    test('metode teks', () {
      final outcome = run('''
let parts = "  a,b,c  ".trim().split(",");
parts.push("d");
parts.reverse();
return parts.join("|").toUpperCase();
''');
      expect(outcome.text, 'D|C|B|A');
    });

    test('slice, replace, padding, repeat, dan pencarian teks', () {
      final outcome = run('''
let s = "Ncode Editor";
let a = s.slice(0, 5);
let b = s.replace("Editor", "Android");
let c = "7".padStart(3, "0");
let d = "ab".repeat(2);
let e = str(s.indexOf("Editor")) + ":" + str(s.includes("code")) +
        ":" + str(s.startsWith("Nc")) + ":" + str(s.endsWith("tor"));
return [a, b, c, d, e].join("/");
''');
      expect(outcome.text, 'Ncode/Ncode Android/007/abab/6:true:true:true');
    });

    test('metode daftar: sort dengan pembanding, slice, includes, pop', () {
      final outcome = run('''
function cmp(a, b) {
  return a - b;
}
let nums = [10, 2, 33, 4];
nums.sort(cmp);
let popped = nums.pop();
let part = nums.slice(1, 3);
return {
  text: nums.join(",") + "|" + str(popped) + "|" + part.join(",") +
        "|" + str(nums.includes(2)) + "|" + str(nums.indexOf(33)),
  message: "ok"
};
''');
      expect(outcome.text, '2,4,10|33|4,10|true|-1');
    });

    test('sort string bawaan stabil secara abjad', () {
      final outcome =
          run('let a = ["b", "A", "c"]; a.sort(); return a.join("");');
      expect(outcome.text, 'Abc');
    });

    test('objek, properti, indeks, dan metode map', () {
      final outcome = run('''
let data = { a: 1, b: 2, nested: { ok: true } };
let extra = data["b"] + len(data);
return str(data.a) + ":" + str(extra) + ":" + str(data.nested.ok) +
       ":" + data.keys().join(",") + ":" + str(data.has("a"));
''');
      expect(outcome.text, '1:5:true:a,b,nested:true');
    });

    test('logika, null, dan perbandingan', () {
      final outcome = run('''
let result = "";
if (null || false) {
  result = "salah";
} else if ("" || 0) {
  result = "salah2";
} else {
  result = "benar";
}
let x = null;
let y = x == null && !x;
return result + ":" + str(y) + ":" + str("a" < "b") + ":" + (2 + 2);
''');
      expect(outcome.text, 'benar:true:true:4');
    });
  });

  group('sandbox dan batas eksekusi', () {
    test('validatePluginScript menerima script valid dan menolak rusak', () {
      validatePluginScript('let x = 1; return str(x);');
      expect(
        () => validatePluginScript('let x = ;'),
        throwsA(isA<PluginScriptException>()),
      );
      expect(
        () => validatePluginScript(''),
        throwsA(isA<PluginScriptException>()),
      );
    });

    test('tidak menyediakan akses file, jaringan, eval, atau pustaka', () {
      for (final source in <String>[
        'return eval("1");',
        'return require("fs");',
        'return dart.io;',
        'return print("x");',
        'return File("/etc/passwd");',
      ]) {
        final error = captureError(() => run(source));
        expect(error.message, 'Script plugin gagal dijalankan.');
      }
    });

    test('menolak kesalahan sintaks', () {
      final error = captureError(() => run('function f( {'));
      expect(error.message, 'Script plugin tidak valid.');
      final error2 = captureError(() => run('let x = 1 return x;'));
      expect(error2.message, 'Script plugin tidak valid.');
    });

    test('menolak break/continue di luar loop atau lintas fungsi', () {
      for (final source in <String>[
        'break;',
        'continue;',
        'function f() { break; } while (true) { f(); }',
      ]) {
        final error = captureError(() => validatePluginScript(source));
        expect(error.message, 'Script plugin tidak valid.');
      }
    });

    test('menolak variabel dan pembagian nol', () {
      final unknown = captureError(() => run('return tidakAda;'));
      expect(unknown.message, 'Script plugin gagal dijalankan.');
      final division = captureError(() => run('return str(1 / 0);'));
      expect(division.message, 'Script plugin gagal dijalankan.');
    });

    test('fail() menghentikan script dengan pesan', () {
      final error = captureError(() => run('fail("Isi tidak boleh kosong");'));
      expect(error.message, 'Script plugin gagal dijalankan.');
      expect(error.detail, 'Isi tidak boleh kosong');
    });

    test('batas langkah menangkap loop tak berujung', () {
      final error = captureError(
        () => run('while (true) {}', maxSteps: 200),
      );
      expect(error.message, 'Batas eksekusi script terlampaui.');
    });

    test('batas waktu menangkap eksekusi terlalu lama', () {
      final error = captureError(
        () => run(
          'while (true) {}',
          maxSteps: 1000000,
          timeout: Duration.zero,
        ),
      );
      expect(error.message, 'Waktu eksekusi script habis.');
    });

    test('batas kedalaman fungsi menangkap rekursi', () {
      final error = captureError(
        () => run('function f(n) { return f(n + 1); } return f(0);'),
      );
      expect(error.message, 'Pemanggilan fungsi script terlalu dalam.');
    });

    test('menolak sumber kosong dan terlalu panjang saat dijalankan', () {
      final empty = captureError(() => run(''));
      expect(empty.message, 'Script plugin tidak valid.');
      final tooLong = captureError(() => run(' ' * 70000));
      expect(tooLong.message, 'Script plugin tidak valid.');
    });

    test('menolak hasil yang bukan teks/objek atau terlalu besar', () {
      final invalid = captureError(() => run('return 42;'));
      expect(invalid.message, 'Hasil script tidak valid.');
      final big = captureError(
        () => run('return "abc";', maxOutputChars: 2),
      );
      expect(big.message, 'Hasil script terlalu besar.');
      final badMap = captureError(() => run('return { text: 5 };'));
      expect(badMap.message, 'Hasil script tidak valid.');
    });

    test('menolak teks yang tumbuh melebihi batas', () {
      final error = captureError(
        () => run('return "a".repeat(3000000);'),
      );
      expect(error.message, 'Script plugin gagal dijalankan.');
    });
  });

  group('API host plugin', () {
    const editorPerm = <String>{'editor:write'};
    const uiPerm = <String>{'ui:notify'};
    const workspacePerm = <String>{'workspace:read'};
    const clipboardPerm = <String>{'clipboard:write'};

    test('editor menolak tanpa izin editor:write', () {
      final error = captureError(() => run('editor.insert("x");'));
      expect(error.message, 'Izin plugin tidak mencukupi.');
      expect(error.detail, 'editor:write');
    });

    test('editor.insert dan replaceSelection mengubah buffer', () {
      const env = PluginScriptEnvironment(
        text: 'halo dunia',
        selectionStart: 4,
        selectionEnd: 4,
        permissions: editorPerm,
      );
      final inserted = run('editor.insert(", indah");', environment: env);
      expect(inserted.text, 'halo, indah dunia');
      expect(inserted.selectionStart, 11);
      expect(inserted.selectionEnd, 11);

      final replaced = run(
        'editor.selectAll(); editor.replaceSelection("X"); return editor.text;',
        environment: env,
      );
      expect(replaced.text, 'X');
      expect(replaced.selectionStart, 1);
      expect(replaced.selectionEnd, 1);
    });

    test('editor.setSelection, lineAt, dan deleteSelection', () {
      const env = PluginScriptEnvironment(
        text: 'a\nb\nc',
        permissions: editorPerm,
      );
      final outcome = run(
        'editor.setSelection(2, 3); '
        'let line = editor.lineAt(1); '
        'editor.deleteSelection(); '
        'return { text: editor.text, message: line };',
        environment: env,
      );
      expect(outcome.text, 'a\n\nc');
      expect(outcome.message, 'b');
      expect(outcome.selectionStart, 2);
      expect(outcome.selectionEnd, 2);
    });

    test('ui.notify mengumpulkan pesan dan butuh izin', () {
      final denied = captureError(() => run('ui.notify("halo");'));
      expect(denied.message, 'Izin plugin tidak mencukupi.');
      final outcome = run(
        'ui.notify("satu"); ui.notify("dua");',
        environment: const PluginScriptEnvironment(
          text: 'x',
          permissions: uiPerm,
        ),
      );
      expect(outcome.messages, <String>['satu', 'dua']);
      expect(outcome.text, isNull);
    });

    test('ui.confirm meminta konfirmasi lalu bisa dijalankan ulang', () {
      const source = 'if (ui.confirm("Yakin?")) { editor.insert("!"); }';
      Object? caught;
      try {
        run(
          source,
          environment: const PluginScriptEnvironment(
            text: 'x',
            selectionStart: 1,
            selectionEnd: 1,
            permissions: editorPerm,
          ),
        );
      } on PluginScriptConfirmationRequired catch (error) {
        caught = error;
      }
      expect(caught, isA<PluginScriptConfirmationRequired>());
      expect(
        (caught! as PluginScriptConfirmationRequired).message,
        'Yakin?',
      );

      final approved = run(
        source,
        environment: const PluginScriptEnvironment(
          text: 'x',
          selectionStart: 1,
          selectionEnd: 1,
          permissions: editorPerm,
          confirmAll: true,
        ),
      );
      expect(approved.text, 'x!');
    });

    test('workspace memakai callback host dan butuh izin', () {
      const files = <String>['lib/a.dart', 'lib/b.dart'];
      PluginScriptEnvironment env(Set<String> permissions) {
        return PluginScriptEnvironment(
          text: '',
          permissions: permissions,
          workspaceFiles: () => files,
          readWorkspaceText: (path) =>
              path == 'lib/a.dart' ? 'void main() {}' : null,
        );
      }

      final denied = captureError(
        () => run('workspace.listFiles();', environment: env(const {})),
      );
      expect(denied.message, 'Izin plugin tidak mencukupi.');

      final outcome = run(
        'let daftar = workspace.listFiles(); '
        'let isi = workspace.readText("lib/a.dart"); '
        'return { text: isi + "|" + daftar.join(",") };',
        environment: env(workspacePerm),
      );
      expect(outcome.text, 'void main() {}|lib/a.dart,lib/b.dart');
    });

    test('workspace memberi error jelas tanpa host', () {
      final error = captureError(
        () => run(
          'let daftar = workspace.listFiles();',
          environment: const PluginScriptEnvironment(
            text: '',
            permissions: workspacePerm,
          ),
        ),
      );
      expect(error.message, 'Akses workspace tidak tersedia.');
    });

    test('workspace.readText dibatasi jumlah panggilan', () {
      final error = captureError(
        () => run(
          'let i = 0; while (i < 30) { workspace.readText("a"); i = i + 1; }',
          environment: PluginScriptEnvironment(
            text: '',
            permissions: workspacePerm,
            workspaceFiles: () => const <String>[],
            readWorkspaceText: (path) => 'a',
          ),
        ),
      );
      expect(error.message, 'Script plugin gagal dijalankan.');
      expect(error.detail, 'terlalu banyak baca workspace');
    });

    test('clipboard.write menyimpan teks dengan izin', () {
      final denied = captureError(() => run('clipboard.write("x");'));
      expect(denied.message, 'Izin plugin tidak mencukupi.');
      final outcome = run(
        'clipboard.write("salin");',
        environment: const PluginScriptEnvironment(
          text: 'a',
          permissions: clipboardPerm,
        ),
      );
      expect(outcome.clipboardText, 'salin');
      expect(outcome.text, isNull);
    });
  });
}
