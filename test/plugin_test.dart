import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/builtin_plugins.dart';
import 'package:ncode/core/plugin.dart';
import 'package:ncode/core/plugin_script.dart';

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

Map<String, String> commandFiles({String prefix = ''}) {
  return <String, String>{
    '${prefix}plugin.json': jsonEncode(<String, Object?>{
      'id': 'com.contoh.alat',
      'name': 'Alat Teks',
      'version': '1.0.0',
      'contributes': <String, Object?>{
        'commands': <Object?>[
          <String, Object?>{
            'id': 'urutkan-baris',
            'name': 'Urutkan baris',
            'description': 'Urutkan baris dokumen A-Z',
            'script': 'scripts/urutkan.ncs',
          },
        ],
      },
    }),
    '${prefix}scripts/urutkan.ncs': 'let lines = text.lines();\n'
        'lines.sort();\n'
        'return lines.join("\\n");',
  };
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

  group('perintah plugin sandbox', () {
    test('membaca perintah inline dan script .ncs', () {
      final decoded = parsePluginFiles(commandFiles());
      final plugin = decoded.definition;
      expect(plugin.commands, hasLength(1));
      final command = plugin.commands.single;
      expect(command.id, 'urutkan-baris');
      expect(command.name, 'Urutkan baris');
      expect(command.description, 'Urutkan baris dokumen A-Z');
      expect(command.scriptPath, 'scripts/urutkan.ncs');
      expect(command.source, contains('lines.sort'));
      expect(plugin.commandGlobalId('urutkan-baris'),
          'plugin:com.contoh.alat:urutkan-baris');
      expect(plugin.isEmpty, isFalse);
    });

    test('membaca perintah dari file deskriptor JSON', () {
      final files = commandFiles();
      files['plugin.json'] = jsonEncode(<String, Object?>{
        'id': 'com.contoh.alat',
        'name': 'Alat Teks',
        'version': '1.0.0',
        'contributes': <String, Object?>{
          'commands': <String>['commands/urutkan.json'],
        },
      });
      files['commands/urutkan.json'] = jsonEncode(<String, Object?>{
        'id': 'urutkan-baris',
        'name': 'Urutkan baris',
        'script': 'scripts/urutkan.ncs',
      });
      final plugin = parsePluginFiles(files).definition;
      expect(plugin.commands.single.id, 'urutkan-baris');
      expect(plugin.commands.single.description, '');
    });

    test('membaca ZIP plugin berisi perintah dalam folder pembungkus', () {
      final decoded =
          decodePluginArchive(buildZip(commandFiles(prefix: 'alat/')));
      expect(decoded.definition.commands, hasLength(1));
      expect(decoded.files.containsKey('scripts/urutkan.ncs'), isTrue);
    });

    test('menolak script yang hilang atau ekstensi salah', () {
      final missing = commandFiles()..remove('scripts/urutkan.ncs');
      expect(
        () => parsePluginFiles(missing),
        throwsA(isA<PluginFormatException>()),
      );
      final wrongExtension = commandFiles();
      final manifest = jsonDecode(wrongExtension['plugin.json']!) as Map;
      final contributes = manifest['contributes'] as Map;
      final commands = contributes['commands'] as List;
      (commands.first as Map)['script'] = 'scripts/urutkan.json';
      wrongExtension['plugin.json'] = jsonEncode(manifest);
      expect(
        () => parsePluginFiles(wrongExtension),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak path script traversal dan keluar folder', () {
      for (final path in <String>[
        '../jahat.ncs',
        '/tmp/jahat.ncs',
        'a/../b.ncs'
      ]) {
        final files = commandFiles();
        final manifest = jsonDecode(files['plugin.json']!) as Map;
        final contributes = manifest['contributes'] as Map;
        final commands = contributes['commands'] as List;
        (commands.first as Map)['script'] = path;
        files['plugin.json'] = jsonEncode(manifest);
        expect(
          () => parsePluginFiles(files),
          throwsA(isA<PluginFormatException>()),
        );
      }
    });

    test('menolak script dengan sintaks rusak', () {
      final files = commandFiles();
      files['scripts/urutkan.ncs'] = 'let lines = text.lines(;';
      expect(
        () => parsePluginFiles(files),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak ID perintah ganda dan nama kosong', () {
      final duplicate = commandFiles();
      final manifest = jsonDecode(duplicate['plugin.json']!) as Map;
      final contributes = manifest['contributes'] as Map;
      final commands = contributes['commands'] as List;
      commands.add(<String, Object?>{
        'id': 'urutkan-baris',
        'name': 'Duplikat',
        'script': 'scripts/urutkan.ncs',
      });
      duplicate['plugin.json'] = jsonEncode(manifest);
      expect(
        () => parsePluginFiles(duplicate),
        throwsA(isA<PluginFormatException>()),
      );

      final noName = commandFiles();
      final manifest2 = jsonDecode(noName['plugin.json']!) as Map;
      final commands2 = (manifest2['contributes'] as Map)['commands'] as List;
      (commands2.first as Map)['name'] = '  ';
      noName['plugin.json'] = jsonEncode(manifest2);
      expect(
        () => parsePluginFiles(noName),
        throwsA(isA<PluginFormatException>()),
      );
    });

    test('menolak script yang terlalu besar', () {
      final files = commandFiles();
      files['scripts/urutkan.ncs'] = 'a' * 70000;
      expect(
        () => parsePluginFiles(files),
        throwsA(isA<PluginFormatException>()),
      );
    });
  });
  group('plugin bawaan', () {
    test('katalog berisi plugin resmi yang valid dan unik', () {
      expect(kBuiltinPlugins, isNotEmpty);
      final ids = <String>{};
      for (final decoded in kBuiltinPlugins) {
        final plugin = decoded.definition;
        expect(ids.add(plugin.id), isTrue, reason: plugin.id);
        expect(plugin.name, isNotEmpty);
        expect(plugin.isEmpty, isFalse);
        expect(decoded.files.containsKey('plugin.json'), isTrue);
      }
      expect(
        isBuiltinPluginId('ncode.tema.resmi'),
        isTrue,
      );
      expect(builtinPluginById('ncode.tema.resmi')?.definition.themes,
          hasLength(3));
      expect(builtinPluginById('ncode.snippet.web')?.definition.snippets,
          isNotEmpty);
      expect(builtinPluginById('ncode.template.pro')?.definition.templates,
          hasLength(2));
      expect(builtinPluginById('ncode.perintah.teks')?.definition.commands,
          hasLength(8));
      final apiPlugin = builtinPluginById('ncode.perintah.api')!.definition;
      expect(apiPlugin.commands, hasLength(4));
      expect(
        apiPlugin.permissions,
        <String>[
          'editor:write',
          'ui:notify',
          'workspace:read',
          'clipboard:write',
        ],
      );
      expect(builtinPluginById('tidak.ada'), isNull);
      expect(isBuiltinPluginId('tidak.ada'), isFalse);
    });

    test('semua perintah bawaan berjalan di sandbox', () {
      final plugin = builtinPluginById('ncode.perintah.teks')!;
      PluginCommandDefinition command(String id) =>
          plugin.definition.commands.firstWhere((item) => item.id == id);

      PluginScriptOutcome run(String id, String text) {
        return runPluginScript(
          command(id).source,
          environment: PluginScriptEnvironment(text: text),
        );
      }

      expect(run('urutkan-baris', 'c\na\nb').text, 'a\nb\nc');
      expect(run('balik-baris', 'a\nb\nc').text, 'c\nb\na');
      expect(run('hapus-baris-kosong', 'a\n\n \nc').text, 'a\nc');
      expect(run('hapus-duplikat', 'a\nb\na\nc\nb').text, 'a\nb\nc');
      expect(run('rapikan-spasi', '  a  b  \n c ').text, 'a b\nc');
      expect(run('nomor-baris', 'a\nb').text, '1. a\n2. b');
      expect(run('huruf-besar', 'Halo').text, 'HALO');
      expect(run('huruf-kecil', 'Halo').text, 'halo');
    });

    test('perintah plugin API bawaan berjalan dengan izinnya', () {
      final plugin = builtinPluginById('ncode.perintah.api')!;
      final permissions = plugin.definition.permissions.toSet();
      PluginCommandDefinition command(String id) =>
          plugin.definition.commands.firstWhere((item) => item.id == id);

      PluginScriptOutcome run(
        String id, {
        String text = '',
        int selectionStart = 0,
        int selectionEnd = 0,
        List<String> files = const <String>[],
        String? Function(String path)? readText,
        bool confirmAll = false,
        Set<String> extraPermissions = const <String>{},
      }) {
        return runPluginScript(
          command(id).source,
          environment: PluginScriptEnvironment(
            text: text,
            selectionStart: selectionStart,
            selectionEnd: selectionEnd,
            permissions: <String>{...permissions, ...extraPermissions},
            workspaceFiles: () => files,
            readWorkspaceText: readText,
            confirmAll: confirmAll,
          ),
        );
      }

      final sorted = run('urutkan-baris-api', text: 'c\na\nb');
      expect(sorted.text, 'a\nb\nc');
      expect(sorted.selectionStart, 5);
      expect(sorted.messages, contains('Baris diurutkan lewat API editor.'));

      Object? pending;
      try {
        run('balik-teks-konfirmasi', text: 'a\nb');
      } on PluginScriptConfirmationRequired catch (error) {
        pending = error;
      }
      expect(pending, isA<PluginScriptConfirmationRequired>());
      final reversed =
          run('balik-teks-konfirmasi', text: 'a\nb', confirmAll: true);
      expect(reversed.text, 'b\na');

      final listed = run(
        'salin-daftar-file',
        files: <String>['lib/a.dart', 'lib/b.dart'],
      );
      expect(listed.clipboardText, 'lib/a.dart\nlib/b.dart');
      expect(listed.messages, contains('Daftar 2 file disalin ke clipboard.'));

      final readme = run(
        'salin-readme',
        files: <String>['README.md'],
        readText: (path) => path == 'README.md' ? '# Halo' : null,
      );
      expect(readme.clipboardText, '# Halo');
      expect(
        readme.messages,
        contains('Isi README.md disalin (6 karakter).'),
      );
      final missing = run(
        'salin-readme',
        files: <String>[],
        readText: (path) => null,
      );
      expect(missing.clipboardText, isNull);
      expect(
        missing.messages,
        contains(
            'README.md di akar proyek tidak ditemukan atau tidak bisa dibaca.'),
      );
    });

    test('template bawaan memakai path file yang aman', () {
      final plugin = builtinPluginById('ncode.template.pro')!;
      for (final template in plugin.definition.templates) {
        expect(template.files, isNotEmpty);
        for (final file in template.files) {
          expect(file.path.startsWith('/'), isFalse);
          expect(file.path.contains('..'), isFalse);
          expect(file.content, isNotEmpty);
        }
      }
    });
  });

  group('izin plugin', () {
    Map<String, String> withPermissions(Object? value) {
      final files = sampleFiles();
      final manifest =
          jsonDecode(files['plugin.json']!) as Map<String, Object?>;
      manifest['permissions'] = value;
      files['plugin.json'] = jsonEncode(manifest);
      return files;
    }

    test('membaca izin valid dan membuang duplikat', () {
      final plugin = parsePluginFiles(
        withPermissions(<String>['editor:write', 'ui:notify', 'editor:write']),
      ).definition;
      expect(plugin.permissions, <String>['editor:write', 'ui:notify']);
    });

    test('plugin tanpa izin memiliki daftar kosong', () {
      final plugin = parsePluginFiles(sampleFiles()).definition;
      expect(plugin.permissions, isEmpty);
    });

    test('menolak izin tidak dikenal atau bentuk salah', () {
      for (final value in <Object?>[
        <String>['jaringan'],
        'editor:write',
        <Object?>[1],
      ]) {
        expect(
          () => parsePluginFiles(withPermissions(value)),
          throwsA(isA<PluginFormatException>()),
          reason: '$value',
        );
      }
    });

    test('tanda tangan izin tidak bergantung urutan atau duplikat', () {
      final a = pluginPermissionSignature(
        'com.contoh',
        <String>['ui:notify', 'editor:write', 'ui:notify'],
      );
      final b = pluginPermissionSignature(
        'com.contoh',
        <String>['editor:write', 'ui:notify'],
      );
      expect(a, b);
      expect(
        pluginPermissionSignature('com.lain', <String>['editor:write']),
        isNot(b),
      );
    });
  });
}
