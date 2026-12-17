import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/project_format.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ncode_project_format_');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  Future<File> write(String name, String content) async {
    final file = File('${temp.path}/$name');
    await file.writeAsString(content);
    return file;
  }

  test('isProjectFormatCandidate memfilter ekstensi, biner, dan ukuran', () {
    expect(isProjectFormatCandidate('/tmp/a.jsx', size: 100), isTrue);
    expect(isProjectFormatCandidate('/tmp/a.tsx', size: 100), isTrue);
    expect(isProjectFormatCandidate('/tmp/a.py', size: 100), isFalse);
    expect(isProjectFormatCandidate('/tmp/a.png', size: 100), isFalse);
    expect(isProjectFormatCandidate('/tmp/a.js', size: 1024, maxBytes: 100),
        isFalse);
  });

  test('merapikan file didukung, melewati yang lain, dan mencatat kegagalan',
      () async {
    final json = await write('data.json', '{"name":"Ncode"}');
    final css = await write('style.css', 'body{color:red}');
    final jsx = await write('App.jsx', 'const el=<div>Halo {name}</div>;');
    final tsx = await write(
      'Comp.tsx',
      'const el: JSX.Element=<MyComp value={1} />;',
    );
    final html = await write('index.html', '<div><h1>Judul</h1></div>');
    final already = await write('rapi.css', 'body {\n  color: red\n}');
    final python = await write('script.py', 'print("halo")');
    final binary = File('${temp.path}/logo.png');
    await binary.writeAsBytes(<int>[0, 1, 2, 3]);
    final large = await write('besar.js', List.filled(120, 'x').join());
    final invalid = await write('rusak.json', '{"name": }');
    final missing = '${temp.path}/tidak-ada.json';

    final result = await formatProjectFiles(
      paths: <String>[
        json.path,
        json.path,
        css.path,
        jsx.path,
        tsx.path,
        html.path,
        already.path,
        python.path,
        binary.path,
        large.path,
        invalid.path,
        missing,
      ],
      maxBytes: 100,
    );

    expect(result.filesChanged, 5);
    expect(
      result.changedPaths,
      containsAll(<String>[
        json.path,
        css.path,
        jsx.path,
        tsx.path,
        html.path,
      ]),
    );
    expect(result.unchangedPaths, <String>[already.path]);
    expect(
      result.skippedPaths,
      containsAll(<String>[python.path, binary.path, large.path]),
    );
    expect(result.failures.map((failure) => failure.path).toSet(),
        <String>{invalid.path, missing});
    expect(result.hasFailures, isTrue);

    expect(
      await json.readAsString(),
      '{\n  "name": "Ncode"\n}',
    );
    expect(await jsx.readAsString(), 'const el = <div>Halo {name}</div>;');
    expect(
      await tsx.readAsString(),
      'const el: JSX.Element = <MyComp value={1} />;',
    );
    expect(await already.readAsString(), 'body {\n  color: red\n}');
    expect(await python.readAsString(), 'print("halo")');
    expect(await large.readAsString(), List.filled(120, 'x').join());
    expect(await invalid.readAsString(), '{"name": }');
  });

  test('tidak menulis ulang file yang sudah rapi', () async {
    final file = await write('style.css', 'body {\n  color: red\n}');
    final before = await file.lastModified();

    final result = await formatProjectFiles(paths: <String>[file.path]);

    expect(result.filesChanged, 0);
    expect(result.filesUnchanged, 1);
    expect(await file.lastModified(), before);
  });
}
