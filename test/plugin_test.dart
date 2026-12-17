import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/plugin.dart';

Uint8List buildZip(Map<String, String> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  final encoded = ZipEncoder().encode(archive);
  if (encoded == null) {
    throw StateError('gagal membuat zip');
  }
  return Uint8List.fromList(encoded);
}

Map<String, String> sampleFiles({String prefix = ''}) {
  final files = <String, String>{
    '${prefix}plugin.json': jsonEncode(<String, Object?>{
      'id': 'com.contoh.senja',
      'name': 'Paket Senja',
      'version': '1.0.0',
      'author': 'Nusacode',
      'description': 'Tema dan snippet contoh',
      'type': 'mixed',
      'contributes': <String, Object?>{
        'themes': <String>['themes/senja.json'],
        'snippets': <String>['snippets/js.json'],
        'templates': <String>['templates/landing.json'],
      },
    }),
    '${prefix}themes/senja.json': jsonEncode(<String, Object?>{
      'id': 'senja',
      'name': 'Tema Senja',
      'isDark': true,
      'background': '#1B1B2F',
      'foreground': '#E6E6F0',
      'styles': <String, Object?>{
        'keyword': <String, Object?>{
          'color': '#FF7A93',
          'bold': true,
        },
        'string': '#A6E3A1',
      },
    }),
    '${prefix}snippets/js.json': jsonEncode(<String, Object?>{
      'snippets': <Object?>[
        <String, Object?>{
          'label': 'logx',
          'body': 'console.log(\$0);',
          'description': 'Log cepat',
          'language': 'javascript',
        },
        <String, Object?>{
          'label': 'todo',
          'body': '// TODO: \$0',
        },
      ],
    }),
    '${prefix}templates/landing.json': jsonEncode(<String, Object?>{
      'id': 'landing-kafe',
      'name': 'Landing Kafe',
      'description': 'Halaman promo kafe',
      'folderName': 'landing-kafe',
      'icon': 'rocket_launch',
      'files': <String, Object?>{
        'index.html': '<h1>Kafe</h1>',
        'css/style.css': 'body { color: #333; }',
      },
    }),
  };
  return files;
}

void main() {
  group('parse plugin files', () {
    test('membaca tema, snippet, dan template dengan path aman', () {
      final decoded = parsePluginFiles(sampleFiles());
      final plugin = decoded.definition;

      expect(plugin.id, 'com.contoh.senja');
      expect(plugin.name, 'Paket Senja');
      expect(plugin.version, '1.0.0');
      expect(plugin.author, 'Nusacode');

      expect(plugin.themes, hasLength(1));
      final theme = plugin.themes.single;
      expect(theme.id, 'senja');
      expect(theme.name, 'Tema Senja');
      expect(theme.isDark, isTrue);
      expect(theme.background, 0xFF1B1B2F);
      expect(theme.foreground, 0xFFE6E6F0);
      expect(theme.styles['keyword']?.color, 0xFFFF7A93);
      expect(theme.styles['keyword']?.bold, isTrue);
      expect(theme.styles['string']?.color, 0xFFA6E3A1);
      expect(theme.styles['root']?.color, 0xFFE6E6F0);
      expect(theme.styles['root']?.background, 0xFF1B1B2F);
      expect(plugin.themeGlobalId('senja'), 'plugin:com.contoh.senja:senja');

      expect(plugin.snippets, hasLength(2));
      expect(plugin.snippets.first.label, 'logx');
      expect(plugin.snippets.first.languageId, 'javascript');
      expect(plugin.snippets.last.languageId, 'any');

      expect(plugin.templates, hasLength(1));
      final template = plugin.templates.single;
      expect(template.id, 'landing-kafe');
      expect(template.folderName, 'landing-kafe');
      expect(template.files.map((file) => file.path).toList(), <String>[
        'index.html',
        'css/style.css',
      ]);
      expect(plugin.templates.single.icon, 'rocket_launch');
    });

    test('parsePluginTheme memakai warna bawaan dan shorthand', () {
      final theme = parsePluginTheme(
        jsonEncode(<String, Object?>{
          'name': 'Terang',
          'isDark': false,
          'styles': <String, Object?>{
            'comment': <String, Object?>{'italic': true},
          },
        }),
        fallbackId: 'terang',
        fallbackName: 'terang',
      );
      expect(theme.id, 'terang');
      expect(theme.background, 0xFFFFFFFF);
      expect(theme.foreground, 0xFF24292E);
      expect(theme.styles['comment']?.italic, isTrue);
      expect(theme.styles['comment']?.color, isNull);
    });

    test('parsePluginTheme mendukung #RGB dan #AARRGGBB', () {
      final theme = parsePluginTheme(
        jsonEncode(<String, Object?>{
          'id': 'warna',
          'name': 'Warna',
          'background': '#abc',
          'foreground': '#80112233',
        }),
        fallbackId: 'x',
        fallbackName: 'x',
      );
      expect(theme.background, 0xFFAABBCC);
      expect(theme.foreground, 0x80112233);
    });

    test('parsePluginSnippets menerima daftar langsung dan languageId', () {
      final snippets = parsePluginSnippets(
        jsonEncode(<Object?>[
          <String, Object?>{
            'label': 'def',
            'body': 'function \$0() {}',
            'languageId': 'javascript',
          },
        ]),
        source: 'snippets.json',
      );
      expect(snippets.single.label, 'def');
      expect(snippets.single.languageId, 'javascript');
    });

    test('parsePluginTemplate menerima files berbentuk daftar', () {
      final template = parsePluginTemplate(
        jsonEncode(<String, Object?>{
          'id': 'mini',
          'name': 'Mini',
          'folderName': '../.rahasia',
          'files': <Object?>[
            <String, Object?>{'path': 'index.html', 'content': 'ok'},
          ],
        }),
        fallbackId: 'mini',
        fallbackName: 'Mini',
      );
      expect(template.folderName, 'rahasia');
      expect(template.files.single.path, 'index.html');
    });
  });

  group('decodePluginArchive', () {
    test('membaca ZIP dengan plugin.json di akar', () {
      final decoded = decodePluginArchive(buildZip(sampleFiles()));
      expect(decoded.definition.id, 'com.contoh.senja');
      expect(decoded.files.containsKey('themes/senja.json'), isTrue);
    });

    test('membaca ZIP dengan satu folder pembungkus', () {
      final decoded = decodePluginArchive(
        buildZip(sampleFiles(prefix: 'paket-senja/')),
      );
      expect(decoded.definition.name, 'Paket Senja');
      expect(decoded.files.containsKey('plugin.json'), isTrue);
      expect(decoded.files.containsKey('themes/senja.json'), isTrue);
    });

    test('menolak ZIP kosong atau rusak', () {
      expect(
        () => decodePluginArchive(Uint8List(0)),
        throwsA(isA<PluginFormatException>()),
      );
      expect(
        () => decodePluginArchive(Uint8List.fromList(<int>[1, 2, 3, 4])),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak path traversal di ZIP', () {
      final files = sampleFiles();
      final bad = <String, String>{
        ...files,
        '../jahat.json': '{}',
      };
      expect(
        () => decodePluginArchive(buildZip(bad)),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak ZIP tanpa plugin.json', () {
      final files = sampleFiles()..remove('plugin.json');
      expect(
        () => decodePluginArchive(buildZip(files)),
        throwsA(isA<PluginFormatException>()),
      );
    });
  });

  group('validasi plugin', () {
    test('menolak ID plugin tidak valid', () {
      final files = sampleFiles();
      files['plugin.json'] = jsonEncode(<String, Object?>{
        'id': 'Com.Contoh/../x',
        'name': 'X',
        'version': '1',
        'contributes': <String, Object?>{
          'themes': <String>['themes/senja.json'],
        },
      });
      expect(
        () => parsePluginFiles(files),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak plugin tanpa kontribusi', () {
      final files = <String, String>{
        'plugin.json': jsonEncode(<String, Object?>{
          'id': 'com.kosong',
          'name': 'Kosong',
          'version': '1.0.0',
        }),
      };
      expect(
        () => parsePluginFiles(files),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak file rujukan yang hilang', () {
      final files = sampleFiles()..remove('themes/senja.json');
      expect(
        () => parsePluginFiles(files),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak path kontribusi keluar folder plugin', () {
      final files = sampleFiles();
      files['plugin.json'] = jsonEncode(<String, Object?>{
        'id': 'com.contoh.senja',
        'name': 'Paket',
        'version': '1.0.0',
        'contributes': <String, Object?>{
          'themes': <String>['../rahasia.json'],
        },
      });
      expect(
        () => parsePluginFiles(files),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak warna tema yang salah', () {
      expect(
        () => parsePluginTheme(
          jsonEncode(<String, Object?>{'background': 'merah'}),
          fallbackId: 'x',
          fallbackName: 'x',
        ),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak ID tema ganda', () {
      final files = sampleFiles();
      files['themes/kedua.json'] = jsonEncode(<String, Object?>{
        'id': 'senja',
        'name': 'Duplikat',
      });
      files['plugin.json'] = jsonEncode(<String, Object?>{
        'id': 'com.contoh.senja',
        'name': 'Paket',
        'version': '1.0.0',
        'contributes': <String, Object?>{
          'themes': <String>['themes/senja.json', 'themes/kedua.json'],
        },
      });
      expect(
        () => parsePluginFiles(files),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak snippet tanpa label atau body', () {
      expect(
        () => parsePluginSnippets(
          jsonEncode(<Object?>[
            <String, Object?>{'label': '', 'body': 'x'},
          ]),
          source: 'snippets.json',
        ),
        throwsA(isA<PluginFormatException>()),
      );
      expect(
        () => parsePluginSnippets(
          jsonEncode(<Object?>[
            <String, Object?>{'label': 'a b', 'body': 'x'},
          ]),
          source: 'snippets.json',
        ),
        throwsA(isA<PluginFormatException>()),
      );
      expect(
        () => parsePluginSnippets(
          jsonEncode(<Object?>[
            <String, Object?>{'label': 'a', 'body': '  '},
          ]),
          source: 'snippets.json',
        ),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak template dengan path file tidak aman', () {
      expect(
        () => parsePluginTemplate(
          jsonEncode(<String, Object?>{
            'id': 'jahat',
            'name': 'Jahat',
            'files': <String, Object?>{'../keluar.txt': 'x'},
          }),
          fallbackId: 'jahat',
          fallbackName: 'Jahat',
        ),
        throwsA(isA<PluginFormatException>()),
      );
      expect(
        () => parsePluginTemplate(
          jsonEncode(<String, Object?>{
            'id': 'jahat',
            'name': 'Jahat',
            'files': <String, Object?>{'/abs.txt': 'x'},
          }),
          fallbackId: 'jahat',
          fallbackName: 'Jahat',
        ),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak template tanpa file', () {
      expect(
        () => parsePluginTemplate(
          jsonEncode(<String, Object?>{'id': 'kosong', 'name': 'Kosong'}),
          fallbackId: 'kosong',
          fallbackName: 'Kosong',
        ),
        throwsA(isA<PluginFormatException>()),
      );
    });
  });
}
