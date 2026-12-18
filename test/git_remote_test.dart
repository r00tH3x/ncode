import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_pack.dart';
import 'package:ncode/core/git_remote.dart';
import 'package:ncode/core/git_repository.dart';

Uint8List _flushBytes() => Uint8List.fromList(ascii.encode('0000'));

Uint8List _utf8Bytes(String text) => Uint8List.fromList(utf8.encode(text));

Future<void> _writeRepoFile(
  GitRepository repo,
  String path,
  String content,
) async {
  final file = File('${repo.rootPath}/$path');
  await file.parent.create(recursive: true);
  await file.writeAsString(content);
}

Uint8List _hexToBytes(String hex) {
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

Uint8List _withPackChecksum(Uint8List content) {
  final checksum = sha1.convert(content).bytes;
  return Uint8List(content.length + 20)
    ..setRange(0, content.length, content)
    ..setRange(content.length, content.length + 20, checksum);
}

void _writePackHeader(BytesBuilder buffer, int typeCode, int size) {
  var remaining = size >> 4;
  var first = (typeCode << 4) | (size & 0x0f);
  if (remaining > 0) {
    first |= 0x80;
  }
  buffer.addByte(first);
  while (remaining > 0) {
    var byte = remaining & 0x7f;
    remaining >>= 7;
    if (remaining > 0) {
      byte |= 0x80;
    }
    buffer.addByte(byte);
  }
}

Uint8List _packHeader(int count) {
  return Uint8List(12)
    ..setRange(0, 4, ascii.encode('PACK'))
    ..buffer.asByteData().setUint32(4, 2)
    ..buffer.asByteData().setUint32(8, count);
}

List<int> _ofsDistanceBytes(int distance) {
  final bytes = <int>[distance & 0x7f];
  var value = distance >> 7;
  while (value > 0) {
    value -= 1;
    bytes.insert(0, 0x80 | (value & 0x7f));
    value >>= 7;
  }
  return bytes;
}

/// Delta kecil: `hello world\n` → `hello ncode\n`.
Uint8List _sampleDelta() {
  return Uint8List.fromList(<int>[
    0x0c, 0x0c, // ukuran basis dan hasil
    0x90, 0x06, // salin 6 byte dari offset 0
    0x05, 0x6e, 0x63, 0x6f, 0x64, 0x65, // sisip "ncode"
    0x91, 0x0b, 0x01, // salin 1 byte dari offset 11
  ]);
}

void main() {
  group('protokol remote Git', () {
    test('pkt-line encode dan reader menangani flush/delim/data', () {
      final bytes = <int>[
        ...encodePktLineText('halo'),
        ...ascii.encode('0000'),
        ...ascii.encode('0001'),
        ...ascii.encode('0002'),
      ];
      final reader = PktLineReader(Uint8List.fromList(bytes));
      final first = reader.next()!;
      expect(first.isData, isTrue);
      expect(first.text, 'halo');
      expect(reader.next()!.isFlush, isTrue);
      expect(reader.next()!.isDelimiter, isTrue);
      expect(reader.next()!.isResponseEnd, isTrue);
      expect(reader.next(), isNull);
      expect(encodePktLineText('halo').length, 8);
    });

    test('pkt-line tidak valid ditolak', () {
      final reader = PktLineReader(_utf8Bytes('zzzz'));
      expect(() => reader.next(), throwsA(isA<GitProtocolException>()));
      final shortReader = PktLineReader(_utf8Bytes('0009ab'));
      expect(() => shortReader.next(), throwsA(isA<GitProtocolException>()));
    });

    test('iklan upload-pack memuat capability, symref, dan branch', () {
      const hash = '1111111111111111111111111111111111111111';
      const other = '2222222222222222222222222222222222222222';
      const tag = '3333333333333333333333333333333333333333';
      final bytes = <int>[
        ...encodePktLineText('# service=git-upload-pack\n'),
        ...ascii.encode('0000'),
        ...encodePktLineText(
          '$hash HEAD\u0000multi_ack side-band-64k ofs-delta '
          'symref=HEAD:refs/heads/main\n',
        ),
        ...encodePktLineText('$hash refs/heads/main\n'),
        ...encodePktLineText('$other refs/heads/dev\n'),
        ...encodePktLineText('$tag refs/tags/v1.0.0\n'),
        ...encodePktLineText('$hash refs/tags/v1.0.0^{}\n'),
        ...ascii.encode('0000'),
      ];
      final ad = parseAdvertisement(
        Uint8List.fromList(bytes),
        expectedService: 'git-upload-pack',
      );
      expect(ad.refs['HEAD'], hash);
      expect(ad.headTarget, 'refs/heads/main');
      expect(ad.capabilities, contains('side-band-64k'));
      expect(ad.capabilities, contains('ofs-delta'));
      expect(ad.branches, <String, String>{'main': hash, 'dev': other});
      expect(ad.tags, <String, String>{'v1.0.0': tag});
      expect(ad.isEmpty, isFalse);
    });

    test('iklan repositori kosong dan layanan salah', () {
      const caps = 'side-band-64k symref=HEAD:refs/heads/main';
      final bytes = <int>[
        ...encodePktLineText('# service=git-upload-pack\n'),
        ...ascii.encode('0000'),
        ...encodePktLineText(
          '$kZeroGitHash capabilities^{}\u0000$caps\n',
        ),
        ...ascii.encode('0000'),
      ];
      final ad = parseAdvertisement(
        Uint8List.fromList(bytes),
        expectedService: 'git-upload-pack',
      );
      expect(ad.isEmpty, isTrue);
      expect(ad.branches, isEmpty);
      expect(ad.capabilities, contains('symref=HEAD:refs/heads/main'));
      expect(
        () => parseAdvertisement(
          Uint8List.fromList(bytes),
          expectedService: 'git-receive-pack',
        ),
        throwsA(isA<GitRemoteException>()),
      );
    });

    test('request upload-pack meminta want/have/done tanpa thin-pack', () {
      final request = buildUploadPackRequest(
        wants: const <String>['aaaa', 'bbbb'],
        haves: const <String>['cccc'],
        remoteCapabilities: const <String>{
          'side-band-64k',
          'ofs-delta',
          'no-progress',
          'thin-pack',
        },
      );
      final text = ascii.decode(request.body);
      expect(request.sideband, isTrue);
      expect(text, contains('want aaaa side-band-64k ofs-delta no-progress\n'));
      expect(text, contains('want bbbb\n'));
      expect(text, contains('have cccc\n'));
      expect(text, contains('done\n'));
      expect(text.contains('thin-pack'), isFalse);
      final reader = PktLineReader(request.body);
      final first = reader.next()!;
      expect(first.text, 'want aaaa side-band-64k ofs-delta no-progress\n');
      expect(reader.next()!.text, 'want bbbb\n');
      expect(reader.next()!.isFlush, isTrue);
      expect(reader.next()!.text, 'have cccc\n');
      expect(reader.next()!.text, 'done\n');
    });

    test('request upload-pack dangkal mengirim shallow dan deepen', () {
      const one = '1111111111111111111111111111111111111111';
      const two = '2222222222222222222222222222222222222222';
      const want = '3333333333333333333333333333333333333333';
      final request = buildUploadPackRequest(
        wants: const <String>[want],
        haves: const <String>[],
        remoteCapabilities: const <String>{'side-band-64k'},
        shallow: const <String>[one, 'bukan-hash', two],
        depth: 2,
      );
      final reader = PktLineReader(request.body);
      expect(reader.next()!.text, 'want $want side-band-64k\n');
      expect(reader.next()!.text, 'shallow $one\n');
      expect(reader.next()!.text, 'shallow $two\n');
      expect(reader.next()!.text, 'deepen 2\n');
      expect(reader.next()!.isFlush, isTrue);
      expect(reader.next()!.text, 'done\n');

      expect(
        () => buildUploadPackRequest(
          wants: const <String>[want],
          haves: const <String>[],
          remoteCapabilities: const <String>{},
          depth: 0,
        ),
        throwsArgumentError,
      );
    });

    test('balasan upload-pack membaca shallow dan unshallow', () {
      const old = '1111111111111111111111111111111111111111';
      const boundary = '2222222222222222222222222222222222222222';
      const pack = <int>[7, 8, 9];
      final bytes = <int>[
        ...encodePktLineText('shallow $boundary\n'),
        ...encodePktLineText('unshallow $old\n'),
        ...encodePktLineText('shallow $boundary\n'),
        ...encodePktLineText('NAK\n'),
        ...encodePktLine(<int>[2, ...utf8.encode('Menghitung\n')]),
        ...encodePktLine(<int>[1, ...pack]),
        ...ascii.encode('0000'),
      ];
      final response = parseUploadPackResponse(
        Uint8List.fromList(bytes),
        sideband: true,
      );
      expect(response.shallow, <String>[boundary]);
      expect(response.unshallow, <String>[old]);
      expect(response.acknowledgements, <String>['NAK']);
      expect(response.pack, pack);
    });

    test('balasan upload-pack sideband memisahkan progres dan pack', () {
      final pack = Uint8List.fromList(<int>[1, 2, 3, 4, 5]);
      final bytes = <int>[
        ...encodePktLineText('NAK\n'),
        ...encodePktLine(<int>[2, ...utf8.encode('Menghitung objek\n')]),
        ...encodePktLine(<int>[1, ...pack]),
        ...ascii.encode('0000'),
      ];
      final response = parseUploadPackResponse(
        Uint8List.fromList(bytes),
        sideband: true,
      );
      expect(response.acknowledgements, <String>['NAK']);
      expect(response.progress, 'Menghitung objek\n');
      expect(response.pack, pack);
    });

    test('balasan upload-pack non-sideband dan channel error', () {
      final pack = Uint8List.fromList(<int>[9, 8, 7]);
      final plain = <int>[
        ...encodePktLineText('ACK aaaa\n'),
        ...pack,
      ];
      final response = parseUploadPackResponse(
        Uint8List.fromList(plain),
        sideband: false,
      );
      expect(response.acknowledgements, <String>['ACK aaaa']);
      expect(response.pack, pack);

      final errorBytes = <int>[
        ...encodePktLineText('NAK\n'),
        ...encodePktLine(<int>[3, ...utf8.encode('gagal total')]),
      ];
      expect(
        () => parseUploadPackResponse(
          Uint8List.fromList(errorBytes),
          sideband: true,
        ),
        throwsA(isA<GitRemoteException>()),
      );
    });

    test('request receive-pack dan laporan status', () {
      final pack = Uint8List.fromList(<int>[4, 5, 6]);
      final body = buildReceivePackRequest(
        oldHash: 'a' * 40,
        newHash: 'b' * 40,
        ref: 'refs/heads/main',
        capabilities: const <String>['report-status'],
        pack: pack,
      );
      final reader = PktLineReader(body);
      final command = reader.next()!;
      expect(
        command.text,
        '${'a' * 40} ${'b' * 40} refs/heads/main\u0000report-status\n',
      );
      expect(reader.next()!.isFlush, isTrue);
      expect(Uint8List.sublistView(body, reader.offset), pack);

      final okReport = Uint8List.fromList(<int>[
        ...encodePktLineText('unpack ok\n'),
        ...encodePktLineText('ok refs/heads/main\n'),
        ...ascii.encode('0000'),
      ]);
      parseReceivePackReport(okReport, ref: 'refs/heads/main');

      final rejected = Uint8List.fromList(<int>[
        ...encodePktLineText('unpack ok\n'),
        ...encodePktLineText('ng refs/heads/main non-fast-forward\n'),
        ...ascii.encode('0000'),
      ]);
      expect(
        () => parseReceivePackReport(rejected, ref: 'refs/heads/main'),
        throwsA(isA<GitPushRejected>()),
      );

      final unpackFailed = Uint8List.fromList(<int>[
        ...encodePktLineText('unpack error\n'),
        ...encodePktLineText('ok refs/heads/main\n'),
        ...ascii.encode('0000'),
      ]);
      expect(
        () => parseReceivePackReport(unpackFailed, ref: 'refs/heads/main'),
        throwsA(isA<GitPushRejected>()),
      );
    });

    test('normalisasi URL remote dan kredensial', () {
      expect(
        normalizeGitRemoteUrl(' https://github.com/user/repo/ '),
        'https://github.com/user/repo.git',
      );
      expect(
        normalizeGitRemoteUrl('https://github.com/user/repo?x=1#bagian'),
        'https://github.com/user/repo.git',
      );
      expect(
        normalizeGitRemoteUrl('http://127.0.0.1:8765/repo'),
        'http://127.0.0.1:8765/repo.git',
      );
      expect(
        normalizeGitRemoteUrl(' git@github.com:user/repo/ '),
        'git@github.com:user/repo.git',
      );
      expect(
        normalizeGitRemoteUrl('ssh://git@example.com:2222/team/app'),
        'ssh://git@example.com:2222/team/app.git',
      );
      expect(
        normalizeGitRemoteUrl('ssh://example.com/repo?x=1#bagian'),
        'ssh://example.com/repo.git',
      );
      expect(repoNameFromUrl('https://github.com/user/repo.git'), 'repo');
      expect(repoNameFromUrl('git@github.com:user/repo.git'), 'repo');
      expect(repoNameFromUrl('ssh://git@example.com/team/app'), 'app');
      expect(repoNameFromUrl('bukan url'), 'repo');

      final badUrls = <String>[
        '',
        'ftp://example.com/repo.git',
        'https://user:pass@example.com/repo.git',
        'https://example.com/',
        'ssh://user:pass@example.com/repo.git',
        'ssh://example.com/',
        'git@github.com:',
      ];
      for (final bad in badUrls) {
        expect(
          () => normalizeGitRemoteUrl(bad),
          throwsA(isA<GitRemoteException>()),
          reason: bad,
        );
      }

      const empty = GitRemoteCredentials();
      expect(empty.hasToken, isFalse);
      expect(empty.authorizationHeader, isNull);
      expect(empty.sshProfileId, isEmpty);
      const creds = GitRemoteCredentials(token: 'rahasia');
      expect(creds.hasToken, isTrue);
      expect(creds.effectiveUsername, 'x-access-token');
      expect(
        creds.authorizationHeader,
        'Basic ${base64Encode(utf8.encode('x-access-token:rahasia'))}',
      );
    });

    test('parse lokasi SSH, kutip argumen, dan deteksi skema', () {
      expect(isGitSshRemote('git@github.com:user/repo.git'), isTrue);
      expect(isGitSshRemote('ssh://git@example.com/repo.git'), isTrue);
      expect(isGitSshRemote('https://github.com/user/repo.git'), isFalse);
      expect(isGitSshRemote('bukan url'), isFalse);

      final scp = parseGitSshLocation('git@github.com:user/repo.git');
      expect(scp.host, 'github.com');
      expect(scp.port, 22);
      expect(scp.username, 'git');
      expect(scp.path, 'user/repo.git');
      expect(scp.relative, isTrue);

      final url =
          parseGitSshLocation('ssh://git@example.com:2222/team/app.git');
      expect(url.host, 'example.com');
      expect(url.port, 2222);
      expect(url.username, 'git');
      expect(url.path, '/team/app.git');
      expect(url.relative, isFalse);

      final noUser = parseGitSshLocation('example.com:repo.git');
      expect(noUser.username, isEmpty);
      expect(noUser.host, 'example.com');
      expect(noUser.relative, isTrue);

      final homeRelative = parseGitSshLocation(
        normalizeGitRemoteUrl('git@example.com:~/proyek/app'),
      );
      expect(homeRelative.path, 'proyek/app.git');
      expect(homeRelative.relative, isTrue);

      expect(
        shellQuoteGitArgument("repo 'baru'"),
        "'repo '\\''baru'\\'''",
      );
      expect(shellQuoteGitArgument('/srv/repo.git'), "'/srv/repo.git'");
      expect(
        () => parseGitSshLocation('https://example.com/repo.git'),
        throwsA(isA<GitRemoteException>()),
      );
    });
  });

  group('packfile Git', () {
    test('encode dan decode pack bulat tanpa delta', () async {
      final objects = <GitRawObject>[
        GitRawObject(type: 'blob', data: _utf8Bytes('hello\n')),
        GitRawObject(type: 'blob', data: _utf8Bytes('dunia\n')),
        GitRawObject(
          type: 'commit',
          data: _utf8Bytes(
            'tree ${'0' * 40}\nauthor T <t@e> 1 +0000\n'
            'committer T <t@e> 1 +0000\n\nPesan\n',
          ),
        ),
      ];
      final pack = encodePackfile(objects);
      final decoded = await decodePackfile(pack);
      expect(decoded, hasLength(3));
      for (var i = 0; i < objects.length; i++) {
        expect(decoded[i].type, objects[i].type);
        expect(decoded[i].hash, objects[i].hash);
        expect(decoded[i].data, objects[i].data);
      }

      final tampered = Uint8List.fromList(pack);
      tampered[14] ^= 0xff;
      await expectLater(
        decodePackfile(tampered),
        throwsA(isA<GitRemoteException>()),
      );
    });

    test('delta copy/insert diterapkan pada basis', () {
      final base = _utf8Bytes('hello world\n');
      final result = applyGitDelta(base, _sampleDelta());
      expect(utf8.decode(result), 'hello ncode\n');
      expect(
        () => applyGitDelta(_utf8Bytes('hello world!!'), _sampleDelta()),
        throwsA(isA<GitRemoteException>()),
      );
    });

    test('pack berisi OFS_DELTA menghasilkan objek hasil delta', () async {
      final base = GitRawObject(
        type: 'blob',
        data: _utf8Bytes('hello world\n'),
      );
      final delta = _sampleDelta();
      final deflater = ZLibCodec();
      final buffer = BytesBuilder(copy: false)..add(_packHeader(2));
      const baseOffset = 12;
      _writePackHeader(buffer, 3, base.data.length);
      buffer.add(deflater.encode(base.data));
      final deltaOffset = buffer.length;
      _writePackHeader(buffer, 6, delta.length);
      buffer.add(_ofsDistanceBytes(deltaOffset - baseOffset));
      buffer.add(deflater.encode(delta));
      final pack = _withPackChecksum(buffer.takeBytes());

      final decoded = await decodePackfile(pack);
      expect(decoded, hasLength(2));
      expect(decoded[0].hash, base.hash);
      expect(decoded[1].type, 'blob');
      expect(utf8.decode(decoded[1].data), 'hello ncode\n');
      expect(
        decoded[1].hash,
        gitObjectHash('blob', _utf8Bytes('hello ncode\n')),
      );
    });

    test('thin pack REF_DELTA memakai objek lokal sebagai basis', () async {
      final base = GitRawObject(
        type: 'blob',
        data: _utf8Bytes('hello world\n'),
      );
      final delta = _sampleDelta();
      final deflater = ZLibCodec();
      final buffer = BytesBuilder(copy: false)..add(_packHeader(1));
      _writePackHeader(buffer, 7, delta.length);
      buffer.add(_hexToBytes(base.hash));
      buffer.add(deflater.encode(delta));
      final pack = _withPackChecksum(buffer.takeBytes());

      final decoded = await decodePackfile(
        pack,
        readLocalObject: (hash) async => hash == base.hash ? base : null,
      );
      expect(decoded, hasLength(1));
      expect(utf8.decode(decoded.single.data), 'hello ncode\n');
      expect(
        decoded.single.hash,
        gitObjectHash('blob', _utf8Bytes('hello ncode\n')),
      );

      await expectLater(
        decodePackfile(pack, readLocalObject: (hash) async => null),
        throwsA(isA<GitRemoteException>()),
      );
    });
  });

  group('operasi remote GitRepository', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('ncode_git_remote_cfg_');
    });

    tearDown(() async {
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });

    test('init tanpa gitignore dan config remote mempertahankan user',
        () async {
      final directory = Directory('${temp.path}/cfg');
      await directory.create();
      final repo = GitRepository(directory.path);
      await repo.init(writeGitignore: false);
      expect(await File('${directory.path}/.gitignore').exists(), isFalse);

      await repo.setUser('Tim Ncode', 'tim@example.com');
      await repo.setRemoteUrl('https://example.com/team/app/');
      expect(await repo.remoteUrl(), 'https://example.com/team/app.git');
      expect((await repo.user()).name, 'Tim Ncode');
      expect((await repo.user()).email, 'tim@example.com');

      var config = await File('${directory.path}/.git/config').readAsString();
      expect('[remote "origin"]'.allMatches(config).length, 1);
      expect(config, contains('url = https://example.com/team/app.git'));
      expect(
        config,
        contains('fetch = +refs/heads/*:refs/remotes/origin/*'),
      );

      await repo.setRemoteUrl('https://example.com/team/other');
      expect(await repo.remoteUrl(), 'https://example.com/team/other.git');
      config = await File('${directory.path}/.git/config').readAsString();
      expect('[remote "origin"]'.allMatches(config).length, 1);
      expect(config, isNot(contains('team/app.git')));
      expect((await repo.user()).name, 'Tim Ncode');

      await expectLater(
        repo.setRemoteUrl('https://user:token@example.com/team/app.git'),
        throwsA(isA<GitRemoteException>()),
      );
      expect(await repo.remoteUrl(), 'https://example.com/team/other.git');
    });

    test('isAncestor mengikuti semua parent dan fastForward aman', () async {
      final directory = Directory('${temp.path}/repo');
      await directory.create();
      final repo = GitRepository(directory.path);
      await repo.init();
      await _writeRepoFile(repo, 'a.txt', 'a\n');
      final a = await repo.commitAll('A');

      await repo.createBranch('fitur');
      await repo.switchBranch('fitur');
      await _writeRepoFile(repo, 'b.txt', 'b\n');
      final b = await repo.commitAll('B');
      await repo.switchBranch('main');
      await _writeRepoFile(repo, 'c.txt', 'c\n');
      final c = await repo.commitAll('C');

      final mergeBody = 'tree ${c.tree}\n'
          'parent ${c.hash}\n'
          'parent ${b.hash}\n'
          'author T <t@e> 1700000000 +0000\n'
          'committer T <t@e> 1700000000 +0000\n\nMerge\n';
      final mergeHash = await repo.writeRawObject(
        'commit',
        utf8.encode(mergeBody),
      );
      expect(await repo.isAncestor(b.hash, mergeHash), isTrue);
      expect(await repo.isAncestor(c.hash, mergeHash), isTrue);
      expect(await repo.isAncestor(a.hash, mergeHash), isTrue);
      expect(await repo.isAncestor(b.hash, c.hash), isFalse);

      await repo.createBranch('maju');
      await repo.switchBranch('maju');
      await _writeRepoFile(repo, 'd.txt', 'd\n');
      final d = await repo.commitAll('D');
      await repo.switchBranch('main');
      await repo.fastForwardTo(d.hash);
      expect(await repo.currentBranch(), 'main');
      expect(await repo.headCommit(), d.hash);
      expect(await repo.refHash('refs/heads/main'), d.hash);
      expect(await File('${directory.path}/d.txt').exists(), isTrue);
      expect((await repo.status()).isClean, isTrue);

      await repo.createBranch('lagi');
      await repo.switchBranch('lagi');
      await _writeRepoFile(repo, 'e.txt', 'e\n');
      final e = await repo.commitAll('E');
      await repo.switchBranch('main');
      await _writeRepoFile(repo, 'a.txt', 'kotor\n');
      await expectLater(
        repo.fastForwardTo(e.hash),
        throwsA(isA<GitWorkingTreeDirty>()),
      );
      expect(await repo.headCommit(), d.hash);
      expect(await File('${directory.path}/a.txt').readAsString(), 'kotor\n');
    });
  });

  group('smart HTTP remote', () {
    late Directory temp;
    late GitRepository seed;
    late _FakeGitServer server;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('ncode_git_remote_http_');
      seed = GitRepository('${temp.path}/seed');
      await seed.init();
      server = await _FakeGitServer.start(seed);
    });

    tearDown(() async {
      await server.close();
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });

    test('clone mengambil pack, checkout, dan menyimpan token di header',
        () async {
      await _writeRepoFile(seed, 'a.txt', 'halo\n');
      await _writeRepoFile(seed, 'lib/main.dart', 'void main() {}\n');
      final seedCommit = await seed.commitAll('Seed awal');

      const creds = GitRemoteCredentials(
        username: 'ncode-user',
        token: 'rahasia',
      );
      final target = '${temp.path}/clone';
      final clone = await cloneRepository(
        targetPath: target,
        url: '${server.baseUrl}/repo',
        credentials: creds,
      );
      expect(clone.branch, 'main');
      expect(clone.isEmpty, isFalse);
      expect(clone.receivedObjects, greaterThan(0));

      final repo = clone.repository;
      expect(await repo.remoteUrl(), '${server.baseUrl}/repo.git');
      expect(await repo.headCommit(), seedCommit.hash);
      expect(await repo.currentBranch(), 'main');
      expect(await File('$target/a.txt').readAsString(), 'halo\n');
      expect(
        await File('$target/lib/main.dart').readAsString(),
        'void main() {}\n',
      );
      expect((await repo.status()).isClean, isTrue);
      expect(await repo.refHash('refs/remotes/origin/main'), seedCommit.hash);
      expect(
        await repo.symbolicRefTarget('refs/remotes/origin/HEAD'),
        'refs/remotes/origin/main',
      );

      final expectedAuth =
          'Basic ${base64Encode(utf8.encode('ncode-user:rahasia'))}';
      expect(server.authHeaders, isNotEmpty);
      expect(
        server.authHeaders.where((header) => header != expectedAuth),
        isEmpty,
      );
      expect(server.errors, isEmpty);
    });

    test('clone remote kosong tidak membuat file sambutan', () async {
      final target = '${temp.path}/empty-clone';
      final clone = await cloneRepository(
        targetPath: target,
        url: server.remoteUrl,
      );
      expect(clone.isEmpty, isTrue);
      expect(clone.branch, 'main');
      expect(clone.receivedObjects, 0);
      final repo = clone.repository;
      expect(await repo.headCommit(), isNull);
      expect(await repo.refHash('refs/remotes/origin/main'), isNull);
      expect(
        await repo.symbolicRefTarget('refs/remotes/origin/HEAD'),
        isNull,
      );
      expect(await File('$target/.gitignore').exists(), isFalse);
      expect(server.errors, isEmpty);
    });

    test('pull fast-forward, local ahead, push, dan fetch', () async {
      await _writeRepoFile(seed, 'a.txt', 'satu\n');
      final first = await seed.commitAll('Awal');
      final clone = await cloneRepository(
        targetPath: '${temp.path}/clone',
        url: server.remoteUrl,
      );
      final repo = clone.repository;
      final remote = GitRemote(repo);

      await _writeRepoFile(seed, 'b.txt', 'dua\n');
      final second = await seed.commitAll('Remote kedua');
      final pull = await remote.pull();
      expect(pull.fastForwarded, isTrue);
      expect(pull.alreadyUpToDate, isFalse);
      expect(pull.localAhead, isFalse);
      expect(pull.oldHash, first.hash);
      expect(pull.newHash, second.hash);
      expect(pull.fetch.receivedObjects, greaterThan(0));
      expect(await repo.headCommit(), second.hash);
      expect(
        await File('${repo.rootPath}/b.txt').readAsString(),
        'dua\n',
      );
      expect((await repo.status()).isClean, isTrue);
      expect(await repo.refHash('refs/remotes/origin/main'), second.hash);

      final upToDate = await remote.pull();
      expect(upToDate.alreadyUpToDate, isTrue);
      expect(upToDate.fastForwarded, isFalse);

      await _writeRepoFile(repo, 'local.txt', 'lokal\n');
      final localCommit = await repo.commitAll('Lokal saja');
      final ahead = await remote.pull();
      expect(ahead.localAhead, isTrue);
      expect(ahead.fastForwarded, isFalse);
      expect(ahead.alreadyUpToDate, isFalse);

      final push = await remote.push();
      expect(push.alreadyUpToDate, isFalse);
      expect(push.createdBranch, isFalse);
      expect(push.sentObjects, greaterThan(0));
      expect(push.newHash, localCommit.hash);
      expect(
        await repo.refHash('refs/remotes/origin/main'),
        localCommit.hash,
      );
      expect(await seed.headCommit(), localCommit.hash);
      expect(
        utf8.decode((await seed.fileAtHead('local.txt'))!),
        'lokal\n',
      );

      final again = await remote.push();
      expect(again.alreadyUpToDate, isTrue);
      final fetched = await remote.fetch();
      expect(fetched.receivedObjects, 0);
      expect(fetched.branches['main'], localCommit.hash);
      expect(fetched.defaultBranch, 'main');
      expect(server.errors, isEmpty);
    });

    test('pull divergen menggabungkan otomatis lalu push berhasil', () async {
      await _writeRepoFile(seed, 'a.txt', 'satu\n');
      await seed.commitAll('Awal');
      final clone = await cloneRepository(
        targetPath: '${temp.path}/clone',
        url: server.remoteUrl,
      );
      final repo = clone.repository;
      final remote = GitRemote(repo);

      await _writeRepoFile(repo, 'lokal.txt', 'lokal\n');
      final localCommit = await repo.commitAll('Lokal');
      await _writeRepoFile(seed, 'remote.txt', 'remote\n');
      final remoteCommit = await seed.commitAll('Remote');

      await expectLater(
        remote.push(),
        throwsA(isA<GitNonFastForward>()),
      );
      expect(await repo.headCommit(), localCommit.hash);

      final pull = await remote.pull();
      expect(pull.fastForwarded, isFalse);
      expect(pull.merged, isTrue);
      expect(pull.conflicted, isFalse);
      expect(pull.conflicts, isEmpty);
      expect(pull.localAhead, isFalse);
      expect(pull.commitHash, isNotNull);
      expect(await repo.headCommit(), pull.commitHash);
      expect(
        await repo.commitParents(pull.commitHash!),
        <String>[localCommit.hash, remoteCommit.hash],
      );
      expect(
        await File('${repo.rootPath}/lokal.txt').readAsString(),
        'lokal\n',
      );
      expect(
        await File('${repo.rootPath}/remote.txt').readAsString(),
        'remote\n',
      );
      expect((await repo.status()).isClean, isTrue);

      final pushed = await remote.push();
      expect(pushed.alreadyUpToDate, isFalse);
      expect(pushed.newHash, pull.commitHash);
      expect(await seed.headCommit(), pull.commitHash);
      expect(
        await repo.refHash('refs/remotes/origin/main'),
        pull.commitHash,
      );
      expect(server.errors, isEmpty);
    });

    test('pull divergen dengan konflik ditandai lalu bisa diselesaikan',
        () async {
      await _writeRepoFile(seed, 'konflik.txt', 'awal\n');
      await seed.commitAll('Awal');
      final clone = await cloneRepository(
        targetPath: '${temp.path}/clone',
        url: server.remoteUrl,
      );
      final repo = clone.repository;
      final remote = GitRemote(repo);

      await _writeRepoFile(repo, 'konflik.txt', 'versi lokal\n');
      final localCommit = await repo.commitAll('Lokal');
      await _writeRepoFile(seed, 'konflik.txt', 'versi remote\n');
      final remoteCommit = await seed.commitAll('Remote');

      final pull = await remote.pull();
      expect(pull.merged, isFalse);
      expect(pull.conflicted, isTrue);
      expect(pull.conflicts, <String>['konflik.txt']);
      expect(pull.commitHash, isNull);
      expect(pull.newHash, localCommit.hash);
      expect(await repo.headCommit(), localCommit.hash);
      final state = await repo.mergeState();
      expect(state, isNotNull);
      expect(state!.conflicts, <String>['konflik.txt']);
      final marked = await File('${repo.rootPath}/konflik.txt').readAsString();
      expect(marked, contains('<<<<<<< HEAD'));
      expect(marked, contains('>>>>>>> origin/main'));

      await expectLater(
        remote.pull(),
        throwsA(isA<GitRemoteException>()),
      );
      await expectLater(
        remote.push(),
        throwsA(isA<GitRemoteException>()),
      );

      await _writeRepoFile(repo, 'konflik.txt', 'hasil gabungan\n');
      await repo.stageFile('konflik.txt');
      final mergeCommit = await repo.commitStaged('Gabung remote');
      expect(
        await repo.commitParents(mergeCommit.hash),
        <String>[localCommit.hash, remoteCommit.hash],
      );
      expect(await repo.mergeState(), isNull);
      expect((await repo.status()).isClean, isTrue);
      final pushed = await remote.push();
      expect(pushed.newHash, mergeCommit.hash);
      expect(await seed.headCommit(), mergeCommit.hash);
      expect(
        await seed.fileAtHead('konflik.txt'),
        utf8.encode('hasil gabungan\n'),
      );
      expect(server.errors, isEmpty);
    });

    test('shallow clone depth 1, pull, lalu ambil riwayat penuh', () async {
      await _writeRepoFile(seed, 'a.txt', 'versi 1\n');
      final first = await seed.commitAll('Commit pertama');
      await _writeRepoFile(seed, 'a.txt', 'versi 2\n');
      final second = await seed.commitAll('Commit kedua');
      await _writeRepoFile(seed, 'a.txt', 'versi 3\n');
      final third = await seed.commitAll('Commit ketiga');

      final clone = await cloneRepository(
        targetPath: '${temp.path}/shallow',
        url: server.remoteUrl,
        depth: 1,
      );
      final repo = clone.repository;
      expect(clone.isShallow, isTrue);
      expect(clone.shallow, <String>[third.hash]);
      expect(await repo.isShallow(), isTrue);
      expect(await repo.shallowCommits(), <String>{third.hash});
      expect(
        await File('${repo.rootPath}/.git/shallow').readAsLines(),
        <String>[third.hash],
      );
      expect(server.lastDeepen, 1);
      expect(
        await File('${repo.rootPath}/a.txt').readAsString(),
        'versi 3\n',
      );
      expect(await repo.hasObject(first.hash), isFalse);
      expect(await repo.hasObject(second.hash), isFalse);

      // Riwayat lokal berhenti di batas shallow.
      final shallowLog = await repo.log(limit: 20);
      expect(shallowLog.map((commit) => commit.hash), <String>[third.hash]);
      expect(shallowLog.single.parent, isNull);
      expect(
        await repo.fileHistory('a.txt'),
        hasLength(1),
      );
      final boundaryChanges = await repo.changesInCommit(third.hash);
      expect(
        boundaryChanges.firstWhere((change) => change.path == 'a.txt').kind,
        GitChangeKind.added,
      );
      expect(await repo.isAncestor(second.hash, third.hash), isFalse);
      expect(await repo.commitParents(third.hash), isEmpty);
      final rawThird = utf8.decode(
        (await repo.readRawObject(third.hash)).data,
      );
      expect(rawThird, contains('parent ${second.hash}'));

      // Commit baru di remote lalu pull dari clone dangkal.
      await _writeRepoFile(seed, 'b.txt', 'baru\n');
      final fourth = await seed.commitAll('Commit keempat');
      final remote = GitRemote(repo);
      final pull = await remote.pull();
      expect(pull.fastForwarded, isTrue);
      expect(pull.newHash, fourth.hash);
      expect(server.lastShallow, <String>[third.hash]);
      expect(server.lastDeepen, isNull);
      expect(await repo.headCommit(), fourth.hash);
      expect(await repo.shallowCommits(), <String>{third.hash});
      expect(await File('${repo.rootPath}/b.txt').readAsString(), 'baru\n');
      // Pull tetap tidak boleh menarik leluhur di balik batas shallow.
      expect(await repo.hasObject(first.hash), isFalse);
      expect(await repo.hasObject(second.hash), isFalse);

      // Ambil riwayat penuh melepas batas shallow dan mengunduh leluhur.
      final deepened = await remote.fetch(unshallow: true);
      expect(server.lastDeepen, 0x7fffffff);
      expect(server.lastShallow, <String>[third.hash]);
      expect(deepened.unshallowed, <String>[third.hash]);
      expect(deepened.isShallow, isFalse);
      expect(await repo.isShallow(), isFalse);
      expect(await File('${repo.rootPath}/.git/shallow').exists(), isFalse);
      expect(await repo.hasObject(first.hash), isTrue);
      expect(await repo.hasObject(second.hash), isTrue);
      final fullLog = await repo.log(limit: 20);
      expect(
        fullLog.map((commit) => commit.hash),
        <String>[fourth.hash, third.hash, second.hash, first.hash],
      );
      expect(await repo.isAncestor(first.hash, fourth.hash), isTrue);
      expect(fullLog.last.parent, isNull);
      expect(server.errors, isEmpty);
    });

    test('amend dan undo pada batas clone dangkal aman', () async {
      await _writeRepoFile(seed, 'a.txt', 'satu\n');
      final first = await seed.commitAll('Pertama');
      await _writeRepoFile(seed, 'a.txt', 'dua\n');
      final second = await seed.commitAll('Kedua');

      final clone = await cloneRepository(
        targetPath: '${temp.path}/shallow-amend',
        url: server.remoteUrl,
        depth: 1,
      );
      final repo = clone.repository;
      expect(await repo.shallowCommits(), <String>{second.hash});
      await expectLater(
        repo.undoLastCommit(),
        throwsA(isA<GitObjectException>()),
      );
      expect(await repo.headCommit(), second.hash);

      await _writeRepoFile(repo, 'a.txt', 'dua (amend)\n');
      await repo.stageAll();
      final amended = await repo.amendCommit('Kedua (amend)');
      expect(amended.parent, isNull);
      final raw = utf8.decode((await repo.readRawObject(amended.hash)).data);
      expect(raw, isNot(contains('parent ')));
      expect(await repo.log(limit: 10), hasLength(1));
      expect(await repo.shallowCommits(), <String>{second.hash});
      expect(await File('${repo.rootPath}/.git/shallow').readAsLines(),
          <String>[second.hash]);
      expect(await repo.hasObject(first.hash), isFalse);
      expect(server.errors, isEmpty);
    });

    test('push dari clone dangkal mengirim commit tanpa parent hilang',
        () async {
      await _writeRepoFile(seed, 'a.txt', 'awal\n');
      await seed.commitAll('Awal');
      await _writeRepoFile(seed, 'a.txt', 'kedua\n');
      final head = await seed.commitAll('Kedua');

      final clone = await cloneRepository(
        targetPath: '${temp.path}/shallow-push',
        url: server.remoteUrl,
        depth: 1,
      );
      final repo = clone.repository;
      expect(await repo.shallowCommits(), <String>{head.hash});
      await _writeRepoFile(repo, 'lokal.txt', 'dari clone\n');
      final local = await repo.commitAll('Lokal di clone dangkal');

      final remote = GitRemote(repo);
      final pushed = await remote.push();
      expect(pushed.alreadyUpToDate, isFalse);
      expect(pushed.newHash, local.hash);
      expect(await seed.headCommit(), local.hash);
      expect(
        utf8.decode((await seed.fileAtHead('lokal.txt'))!),
        'dari clone\n',
      );
      expect(await repo.shallowCommits(), <String>{head.hash});
      expect(server.errors, isEmpty);
    });

    test('fetch menyinkronkan tag remote dan pushTag mengirim tag', () async {
      await _writeRepoFile(seed, 'a.txt', 'satu\n');
      final first = await seed.commitAll('Awal');
      final clone = await cloneRepository(
        targetPath: '${temp.path}/clone',
        url: server.remoteUrl,
      );
      final repo = clone.repository;
      final remote = GitRemote(repo);

      await seed.createTag('v1.0.0', message: 'Rilis pertama');
      final fetched = await remote.fetch();
      expect(fetched.tags['v1.0.0'], isNotNull);
      expect(fetched.newTags, <String>['v1.0.0']);

      final localTag =
          (await repo.tags()).singleWhere((tag) => tag.name == 'v1.0.0');
      expect(localTag.isAnnotated, isTrue);
      expect(localTag.targetHash, first.hash);
      expect(localTag.message, 'Rilis pertama');

      final again = await remote.fetch();
      expect(again.newTags, isEmpty);

      // Tag lokal yang sudah ada tidak ditimpa oleh tag remote bernama sama.
      await _writeRepoFile(repo, 'b.txt', 'dua\n');
      final localCommit = await repo.commitAll('Lokal');
      await repo.writeRef('refs/tags/v2.0.0', localCommit.hash);
      await seed.createTag('v2.0.0', targetHash: first.hash);
      final conflictFetch = await remote.fetch();
      expect(conflictFetch.newTags, isEmpty);
      expect(await repo.refHash('refs/tags/v2.0.0'), localCommit.hash);

      final localTagInfo = await repo.createTag(
        'v0.1.0',
        message: 'Tag lokal',
      );
      final push = await remote.pushTag('v0.1.0');
      expect(push.created, isTrue);
      expect(push.alreadyUpToDate, isFalse);
      expect(push.sentObjects, greaterThan(0));
      expect(await seed.refHash('refs/tags/v0.1.0'), localTagInfo.objectHash);
      final seedTag =
          (await seed.tags()).singleWhere((tag) => tag.name == 'v0.1.0');
      expect(seedTag.isAnnotated, isTrue);
      expect(seedTag.targetHash, localCommit.hash);
      expect(seedTag.message, 'Tag lokal');

      final pushAgain = await remote.pushTag('v0.1.0');
      expect(pushAgain.alreadyUpToDate, isTrue);

      await repo.createTag('v9.0.0', targetHash: localCommit.hash);
      await seed.createTag('v9.0.0', targetHash: first.hash);
      await expectLater(
        remote.pushTag('v9.0.0'),
        throwsA(isA<GitRemoteException>()),
      );
      expect(await seed.refHash('refs/tags/v9.0.0'), first.hash);

      final forced = await remote.pushTag('v9.0.0', force: true);
      expect(forced.created, isFalse);
      expect(forced.alreadyUpToDate, isFalse);
      expect(await seed.refHash('refs/tags/v9.0.0'), localCommit.hash);

      await expectLater(
        remote.pushTag('tidak-ada'),
        throwsA(isA<GitRemoteException>()),
      );
      expect(server.errors, isEmpty);
    });
  });
}

class _FakeGitServer {
  _FakeGitServer._(this._server, this.seed);

  final HttpServer _server;
  final GitRepository seed;

  final List<String?> authHeaders = <String?>[];
  final List<String> paths = <String>[];
  final List<String> errors = <String>[];
  int uploadPackPosts = 0;
  int receivePackPosts = 0;
  List<String> lastWants = <String>[];
  List<String> lastShallow = <String>[];
  List<String> lastHaves = <String>[];
  int? lastDeepen;

  String get baseUrl => 'http://127.0.0.1:${_server.port}';
  String get remoteUrl => '$baseUrl/repo.git';

  static Future<_FakeGitServer> start(GitRepository seed) async {
    final httpServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final server = _FakeGitServer._(httpServer, seed);
    httpServer.listen((request) {
      unawaited(server._handle(request));
    });
    return server;
  }

  Future<void> close() async {
    await _server.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    final service = request.uri.queryParameters['service'];
    paths.add('${request.method} ${request.uri}');
    authHeaders.add(request.headers.value(HttpHeaders.authorizationHeader));
    try {
      if (request.method == 'GET' &&
          path == '/repo.git/info/refs' &&
          service != null) {
        final bytes = await _advertisement(service);
        request.response.statusCode = 200;
        request.response.headers.set(
          'Content-Type',
          'application/x-git-$service-advertisement',
        );
        request.response.headers.set('Cache-Control', 'no-cache');
        request.response.add(bytes);
        await request.response.close();
        return;
      }
      if (request.method == 'POST' && path == '/repo.git/git-upload-pack') {
        uploadPackPosts++;
        final body = await _readBody(request);
        final bytes = await _uploadPackResponse(body);
        request.response.statusCode = 200;
        request.response.headers.set(
          'Content-Type',
          'application/x-git-upload-pack-result',
        );
        request.response.add(bytes);
        await request.response.close();
        return;
      }
      if (request.method == 'POST' && path == '/repo.git/git-receive-pack') {
        receivePackPosts++;
        final body = await _readBody(request);
        final report = await _receivePackResponse(body);
        request.response.statusCode = 200;
        request.response.headers.set(
          'Content-Type',
          'application/x-git-receive-pack-result',
        );
        request.response.add(report);
        await request.response.close();
        return;
      }
      request.response.statusCode = 404;
      request.response.write('tidak ditemukan');
      await request.response.close();
    } catch (error, stack) {
      errors.add('$error\n$stack');
      try {
        request.response.statusCode = 500;
        request.response.write('$error');
        await request.response.close();
      } catch (_) {
        // Abaikan kegagalan menulis balasan error.
      }
    }
  }

  Future<Uint8List> _readBody(HttpRequest request) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Future<Uint8List> _advertisement(String service) async {
    final buffer = BytesBuilder(copy: false);
    buffer.add(encodePktLineText('# service=$service\n'));
    buffer.add(_flushBytes());
    final branch = await seed.currentBranch();
    final head = await seed.headCommit();
    final branches = await seed.branches();
    final capabilities = service == 'git-upload-pack'
        ? 'multi_ack thin-pack side-band side-band-64k ofs-delta '
            'no-progress symref=HEAD:refs/heads/$branch'
        : 'report-status delete-refs side-band-64k quiet atomic ofs-delta';
    final lines = <String>[];
    if (head != null) {
      lines.add('$head HEAD');
    }
    for (final entry in branches) {
      if (entry.hash != null) {
        lines.add('${entry.hash} refs/heads/${entry.name}');
      }
    }
    for (final tag in await seed.tags()) {
      lines.add('${tag.objectHash} refs/tags/${tag.name}');
      if (tag.isAnnotated) {
        lines.add('${tag.targetHash} refs/tags/${tag.name}^{}');
      }
    }
    if (lines.isEmpty) {
      buffer.add(
        encodePktLineText(
          '$kZeroGitHash capabilities^{}\u0000$capabilities\n',
        ),
      );
    } else {
      for (var index = 0; index < lines.length; index++) {
        if (index == 0) {
          buffer.add(
            encodePktLineText('${lines[index]}\u0000$capabilities\n'),
          );
        } else {
          buffer.add(encodePktLineText('${lines[index]}\n'));
        }
      }
    }
    buffer.add(_flushBytes());
    return buffer.takeBytes();
  }

  Future<Uint8List> _uploadPackResponse(Uint8List body) async {
    // Baca bagian request sebelum flush pertama: want, shallow, deepen.
    final reader = PktLineReader(body);
    final wants = <String>[];
    final shallow = <String>[];
    final haves = <String>[];
    int? deepen;
    var sawWant = false;
    while (true) {
      final packet = reader.next();
      if (packet == null || packet.isFlush) {
        break;
      }
      if (!packet.isData) {
        continue;
      }
      final line = packet.text.trim();
      if (line.startsWith('want ')) {
        sawWant = true;
        final parts = line.split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          wants.add(parts[1]);
        }
      } else if (line.startsWith('shallow ')) {
        final parts = line.split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          shallow.add(parts[1]);
        }
      } else if (line.startsWith('deepen ')) {
        final parts = line.split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          deepen = int.tryParse(parts[1]);
        }
      }
    }
    // Baca have/done setelah flush (tidak wajib untuk fake server ini).
    while (true) {
      final packet = reader.next();
      if (packet == null) {
        break;
      }
      if (packet.isData && packet.text.trim().startsWith('have ')) {
        final parts = packet.text.trim().split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          haves.add(parts[1]);
        }
      }
    }
    if (!sawWant) {
      throw StateError('upload-pack tanpa want');
    }
    lastWants = List<String>.of(wants);
    lastShallow = List<String>.of(shallow);
    lastHaves = List<String>.of(haves);
    lastDeepen = deepen;

    final List<GitRawObject> objects;
    final responseShallow = <String>[];
    final responseUnshallow = <String>[];
    if (deepen == null) {
      final all = <String, GitRawObject>{
        for (final object in await _allObjects()) object.hash: object,
      };
      final clientShallow = shallow.toSet();
      List<String> childrenOf(GitRawObject object) {
        if (object.type == 'commit') {
          final text = utf8.decode(object.data, allowMalformed: true);
          final lines = const LineSplitter().convert(text);
          final children = <String>[];
          for (final line in lines) {
            if (line.isEmpty) {
              break;
            }
            if (line.startsWith('tree ')) {
              children.add(line.substring(5).trim());
            } else if (line.startsWith('parent ') &&
                !clientShallow.contains(object.hash)) {
              children.add(line.substring(7).trim());
            }
          }
          return children;
        }
        if (object.type == 'tree') {
          return _treeChildren(object.data);
        }
        if (object.type == 'tag') {
          final text = utf8.decode(object.data, allowMalformed: true);
          for (final line in const LineSplitter().convert(text)) {
            if (line.startsWith('object ')) {
              return <String>[line.substring(7).trim()];
            }
          }
        }
        return const <String>[];
      }

      Future<Set<String>> reachable(Iterable<String> starts) async {
        final visited = <String>{};
        final stack = <String>[...starts];
        while (stack.isNotEmpty) {
          final hash = stack.removeLast();
          if (!visited.add(hash)) {
            continue;
          }
          final object = all[hash];
          if (object == null) {
            continue;
          }
          stack.addAll(childrenOf(object));
        }
        return visited;
      }

      final known = await reachable(haves);
      final selected = <String>{};
      final stack = <String>[...wants];
      while (stack.isNotEmpty) {
        final hash = stack.removeLast();
        if (known.contains(hash) || !selected.add(hash)) {
          continue;
        }
        final object = all[hash];
        if (object == null) {
          continue;
        }
        stack.addAll(childrenOf(object));
      }
      final hashes = selected.toList()..sort();
      objects = <GitRawObject>[
        for (final hash in hashes)
          if (all[hash] != null) all[hash]!,
      ];
    } else {
      final all = <String, GitRawObject>{
        for (final object in await _allObjects()) object.hash: object,
      };
      final selected = <String>{};
      final commits = <String, GitCommitInfo>{};
      final shallowBoundaries = <String>{};
      final maxDepth = deepen == 0x7fffffff ? 1 << 30 : deepen;
      Future<void> collectTree(String hash) async {
        if (!selected.add(hash)) {
          return;
        }
        final object = all[hash];
        if (object == null) {
          return;
        }
        if (object.type == 'tree') {
          for (final child in _treeChildren(object.data)) {
            await collectTree(child);
          }
        }
      }

      Future<String?> commitTargetOf(String hash) async {
        final object = all[hash];
        if (object == null) {
          return null;
        }
        if (object.type == 'commit') {
          return hash;
        }
        if (object.type == 'tag') {
          selected.add(hash);
          final text = utf8.decode(object.data, allowMalformed: true);
          for (final line in const LineSplitter().convert(text)) {
            if (line.startsWith('object ')) {
              return commitTargetOf(line.substring(7).trim());
            }
          }
        }
        return null;
      }

      // BFS commit graph per want dengan batas kedalaman.
      final queue = <(String, int)>[];
      for (final want in wants) {
        final target = await commitTargetOf(want);
        if (target != null) {
          queue.add((target, 0));
        }
      }
      while (queue.isNotEmpty) {
        final current = queue.removeAt(0);
        final hash = current.$1;
        final depth = current.$2;
        if (commits.containsKey(hash) || depth >= maxDepth) {
          continue;
        }
        if (!all.containsKey(hash)) {
          continue;
        }
        final commit = await seed.readCommit(hash);
        commits[hash] = commit;
        selected.add(hash);
        await collectTree(commit.tree);
        final parents = await seed.commitParents(hash);
        if (depth + 1 >= maxDepth) {
          if (parents.isNotEmpty) {
            shallowBoundaries.add(hash);
          }
        } else {
          for (final parent in parents) {
            queue.add((parent, depth + 1));
          }
        }
      }
      if (maxDepth == 1 << 30) {
        responseUnshallow.addAll(shallow);
      } else {
        responseUnshallow.addAll(shallow);
        responseShallow.addAll(shallowBoundaries);
      }
      final hashes = selected.toList()..sort();
      objects = <GitRawObject>[
        for (final hash in hashes)
          if (all[hash] != null) all[hash]!,
      ];
    }

    final pack = encodePackfile(objects);
    final buffer = BytesBuilder(copy: false);
    for (final hash in responseShallow) {
      buffer.add(encodePktLineText('shallow $hash\n'));
    }
    for (final hash in responseUnshallow) {
      buffer.add(encodePktLineText('unshallow $hash\n'));
    }
    buffer.add(encodePktLineText('NAK\n'));
    buffer.add(
      encodePktLine(<int>[2, ...utf8.encode('Menghitung objek...\n')]),
    );
    const chunkSize = 30000;
    for (var offset = 0; offset < pack.length; offset += chunkSize) {
      final end = math.min(offset + chunkSize, pack.length);
      buffer.add(encodePktLine(<int>[1, ...pack.sublist(offset, end)]));
    }
    buffer.add(_flushBytes());
    return buffer.takeBytes();
  }

  List<String> _treeChildren(Uint8List data) {
    final children = <String>[];
    var index = 0;
    while (index < data.length) {
      final space = data.indexOf(0x20, index);
      if (space < 0) {
        break;
      }
      final zero = data.indexOf(0x00, space + 1);
      if (zero < 0 || zero + 21 > data.length) {
        break;
      }
      final mode = ascii.decode(data.sublist(index, space), allowInvalid: true);
      if (mode != '160000') {
        children.add(
          data
              .sublist(zero + 1, zero + 21)
              .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
              .join(),
        );
      }
      index = zero + 21;
    }
    return children;
  }

  Future<Uint8List> _receivePackResponse(Uint8List body) async {
    final reader = PktLineReader(body);
    final command = reader.next();
    if (command == null || !command.isData) {
      throw StateError('receive-pack tanpa perintah');
    }
    final flush = reader.next();
    if (flush == null || !flush.isFlush) {
      throw StateError('receive-pack tanpa flush');
    }
    var commandText = command.text;
    final nul = commandText.indexOf('\u0000');
    if (nul >= 0) {
      commandText = commandText.substring(0, nul);
    }
    final parts = commandText.trim().split(RegExp(r'\s+'));
    if (parts.length < 3) {
      throw StateError('perintah receive-pack tidak valid');
    }
    final newHash = parts[1];
    final ref = parts[2];
    if (reader.offset < body.length) {
      final packBytes = Uint8List.sublistView(body, reader.offset);
      if (packBytes.isNotEmpty) {
        final objects = await decodePackfile(packBytes);
        for (final object in objects) {
          if (!await seed.hasObject(object.hash)) {
            await seed.writeRawObject(object.type, object.data);
          }
        }
      }
    }
    if (newHash == kZeroGitHash) {
      await seed.deleteRef(ref);
    } else {
      await seed.writeRef(ref, newHash);
    }
    final out = BytesBuilder(copy: false)
      ..add(encodePktLineText('unpack ok\n'))
      ..add(encodePktLineText('ok $ref\n'))
      ..add(_flushBytes());
    return out.takeBytes();
  }

  Future<List<GitRawObject>> _allObjects() async {
    final directory = Directory('${seed.gitPath}/objects');
    final objects = <GitRawObject>[];
    if (!await directory.exists()) {
      return objects;
    }
    await for (final entity in directory.list(recursive: true)) {
      if (entity is! File) {
        continue;
      }
      final parts = entity.path.split(Platform.pathSeparator);
      if (parts.length < 2) {
        continue;
      }
      final fileName = parts[parts.length - 1];
      final parentName = parts[parts.length - 2];
      if (!RegExp(r'^[0-9a-f]{2}$').hasMatch(parentName) ||
          !RegExp(r'^[0-9a-f]{38}$').hasMatch(fileName)) {
        continue;
      }
      final hash = '$parentName$fileName';
      try {
        objects.add(await seed.readRawObject(hash));
      } on GitObjectException {
        // Lewati objek yang tidak terbaca.
      }
    }
    return objects;
  }
}
