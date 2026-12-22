import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/remote_storage.dart';
import 'package:ncode/core/remote_storage_client.dart';

RemoteStorageProfile _profile({
  RemoteStorageKind kind = RemoteStorageKind.ftp,
  int port = 21,
  String username = 'user',
  String password = 'rahasia',
  String basePath = '/',
  String host = '127.0.0.1',
}) {
  return RemoteStorageProfile(
    id: 'r1',
    name: 'uji',
    kind: kind,
    host: host,
    port: port,
    basePath: basePath,
    username: username,
    password: password,
  );
}

void main() {
  group('model penyimpanan remote', () {
    test('normalisasi path dan validasi nama', () {
      expect(normalizeRemotePath(''), '/');
      expect(normalizeRemotePath(' /a//b/../c '), '/a/c');
      expect(normalizeRemotePath('/../../rahasia'), '/rahasia');
      expect(normalizeRemotePath('folder\\sub'), '/folder/sub');
      expect(validateRemoteEntryName('foto.png'), isNull);
      expect(validateRemoteEntryName(' '), 'Nama tidak boleh kosong');
      expect(validateRemoteEntryName('..'), 'Nama tidak valid');
      expect(
        validateRemoteEntryName('a/b'),
        'Nama tidak boleh mengandung / atau \\',
      );
      expect(
        validateRemoteEntryName('a\nb'),
        'Nama tidak valid',
      );
      expect(joinRemotePath('/a', 'b.txt'), '/a/b.txt');
      expect(remoteParentPath('/a/b'), '/a');
      expect(remoteParentPath('/a'), '/');
      expect(remoteBaseName('/a/b.txt'), 'b.txt');
    });

    test('profil tersimpan dan terbaca kembali', () {
      final profile = RemoteStorageProfile(
        id: 'remote-1',
        name: 'Server',
        kind: RemoteStorageKind.webdavs,
        host: 'dav.example.com',
        port: 8443,
        basePath: '/dav/',
        username: 'budi',
        password: 'sandi',
        rememberPassword: false,
        allowSelfSigned: true,
        lastUsed: 123,
      );
      expect(profile.effectivePort, 8443);
      expect(profile.normalizedBasePath, '/dav');
      expect(profile.target, contains('dav.example.com'));
      final decoded = decodeRemoteStorageProfiles(
        encodeRemoteStorageProfiles(<RemoteStorageProfile>[profile]),
      );
      expect(decoded, hasLength(1));
      final item = decoded.single;
      expect(item.kind, RemoteStorageKind.webdavs);
      expect(item.host, 'dav.example.com');
      expect(item.port, 8443);
      expect(item.basePath, '/dav');
      expect(item.username, 'budi');
      expect(item.password, 'sandi');
      expect(item.rememberPassword, isFalse);
      expect(item.allowSelfSigned, isTrue);
      expect(item.lastUsed, 123);
      expect(parseRemoteStoragePort(''), 0);
      expect(parseRemoteStoragePort('2121'), 2121);
      expect(parseRemoteStoragePort('70000'), isNull);
      expect(normalizeRemoteStorageHost('https://Host.test/a'), 'Host.test');
      expect(RemoteStorageKind.fromId('webdavs'), RemoteStorageKind.webdavs);
      expect(RemoteStorageKind.fromId('ftps'), RemoteStorageKind.ftps);
    });

    test('URI WebDAV memakai prefix dan mendekode href', () {
      final profile = _profile(
        kind: RemoteStorageKind.webdavs,
        host: 'contoh.test',
        port: 8443,
        basePath: '/dav',
      );
      final uri = buildRemoteWebDavUri(profile, '/folder/halo dunia.txt');
      expect(uri.scheme, 'https');
      expect(uri.port, 8443);
      expect(uri.toString(), contains('/dav/folder/halo%20dunia.txt'));
      expect(
        webDavHrefToRemotePath(profile, 'https://contoh.test/dav/folder/'),
        '/folder',
      );
      expect(
        webDavHrefToRemotePath(profile, '/dav/halo%20dunia.txt'),
        '/halo dunia.txt',
      );
      expect(webDavHrefToRemotePath(profile, '/dav/'), '/');
    });

    test('parser MLSD dan LIST membaca file serta folder', () {
      final mlsd = parseMlsdListing(
        '/pub',
        'type=dir;modify=20240102030405; sub\r\n'
            'type=file;size=12;modify=20240102030405.123; halo.txt\r\n'
            'type=cdir; .\r\n'
            'type=pdir; ..\r\n',
      );
      expect(mlsd, hasLength(2));
      expect(mlsd[0].name, 'sub');
      expect(mlsd[0].isDirectory, isTrue);
      expect(mlsd[1].name, 'halo.txt');
      expect(mlsd[1].size, 12);
      expect(mlsd[1].path, '/pub/halo.txt');
      expect(mlsd[1].modified, DateTime.utc(2024, 1, 2, 3, 4, 5));
      expect(parseFtpTimestamp('bukan'), isNull);

      final list = parseListListing(
        '/pub',
        '-rw-r--r-- 1 user group 5 Jan 02 03:04 data.txt\r\n'
            'drwxr-xr-x 2 user group 4096 Jan 02 03:04 foto\r\n'
            'lrwxrwxrwx 1 user group 7 Jan 02 03:04 tautan -> data.txt\r\n'
            '01-02-24  03:04PM       <DIR>          dos-folder\r\n'
            '01-02-24  03:04PM                   42 dos.txt\r\n',
      );
      expect(list.map((entry) => entry.name), <String>[
        'data.txt',
        'foto',
        'tautan',
        'dos-folder',
        'dos.txt',
      ]);
      expect(list[0].size, 5);
      expect(list[1].isDirectory, isTrue);
      expect(list[2].isDirectory, isFalse);
      expect(list[3].isDirectory, isTrue);
      expect(list[4].size, 42);
    });

    test('parser XML multistatus WebDAV mengabaikan folder saat ini', () {
      final profile = _profile(
        kind: RemoteStorageKind.webdav,
        basePath: '/dav',
      );
      const xml = '''<?xml version="1.0"?>
<d:multistatus xmlns:d="DAV:">
  <d:response>
    <d:href>/dav/</d:href>
    <d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat>
  </d:response>
  <d:response>
    <d:href>/dav/folder%20satu/</d:href>
    <d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat>
  </d:response>
  <d:response>
    <d:href>/dav/halo%20%26%20dunia.txt</d:href>
    <d:propstat><d:prop><d:resourcetype/>
      <d:getcontentlength>7</d:getcontentlength>
      <d:getlastmodified>Tue, 02 Jan 2024 03:04:05 GMT</d:getlastmodified>
    </d:prop></d:propstat>
  </d:response>
  <d:response>
    <d:href>/dav/folder%20satu/anak.txt</d:href>
    <d:propstat><d:prop><d:resourcetype/></d:prop></d:propstat>
  </d:response>
</d:multistatus>''';
      final entries = parseWebDavMultistatus(profile, '/', xml);
      expect(entries, hasLength(2));
      expect(entries[0].name, 'folder satu');
      expect(entries[0].isDirectory, isTrue);
      expect(entries[1].name, 'halo & dunia.txt');
      expect(entries[1].path, '/halo & dunia.txt');
      expect(entries[1].size, 7);
      expect(entries[1].isDirectory, isFalse);
      expect(entries[1].modified, isNotNull);
    });
  });

  group('klien FTP', () {
    test('browse, unduh, unggah, buat, ubah nama, dan hapus', () async {
      final server = _FakeFtpServer(
        dirs: <String>{'/', '/pub', '/pub/kosong'},
        files: <String, List<int>>{
          '/pub/halo.txt': utf8.encode('halo ftp'),
        },
      );
      await server.start();
      addTearDown(server.stop);
      final client = await connectRemoteStorage(
        _profile(port: server.port),
      );
      addTearDown(client.close);

      final entries = await client.list('/pub');
      expect(
        entries.map((entry) => entry.name).toSet(),
        <String>{'halo.txt', 'kosong'},
      );
      expect(
        entries.firstWhere((entry) => entry.name == 'halo.txt').size,
        8,
      );
      expect(
        utf8.decode(await client.download('/pub/halo.txt')),
        'halo ftp',
      );

      await client.upload('/pub/baru.txt', utf8.encode('isi baru'));
      expect(utf8.decode(server.files['/pub/baru.txt']!), 'isi baru');

      await client.createDirectory('/pub/folder-baru');
      expect(server.dirs.contains('/pub/folder-baru'), isTrue);

      await client.rename(
        '/pub/baru.txt',
        '/pub/ganti.txt',
        isDirectory: false,
      );
      expect(server.files.containsKey('/pub/baru.txt'), isFalse);
      expect(utf8.decode(server.files['/pub/ganti.txt']!), 'isi baru');

      await client.delete('/pub/ganti.txt', isDirectory: false);
      expect(server.files.containsKey('/pub/ganti.txt'), isFalse);
      await client.delete('/pub/folder-baru', isDirectory: true);
      expect(server.dirs.contains('/pub/folder-baru'), isFalse);
    });

    test('fallback LIST dan EPSV saat MLSD/PASV tidak didukung', () async {
      final server = _FakeFtpServer(
        supportMlsd: false,
        supportPasv: false,
        dirs: <String>{'/', '/data'},
        files: <String, List<int>>{
          '/data/satu.txt': utf8.encode('satu'),
        },
      );
      await server.start();
      addTearDown(server.stop);
      final client = await connectRemoteStorage(
        _profile(port: server.port),
      );
      addTearDown(client.close);
      final entries = await client.list('/data');
      expect(entries, hasLength(1));
      expect(entries.single.name, 'satu.txt');
      expect(entries.single.isDirectory, isFalse);
      expect(
        utf8.decode(await client.download('/data/satu.txt')),
        'satu',
      );
    });

    test('login salah dan batas ukuran unduhan menghasilkan error jelas',
        () async {
      final server = _FakeFtpServer(
        dirs: <String>{'/'},
        files: <String, List<int>>{
          '/besar.bin': List<int>.filled(10, 1),
        },
      );
      await server.start();
      addTearDown(server.stop);
      await expectLater(
        connectRemoteStorage(
          _profile(port: server.port, password: 'salah'),
        ),
        throwsA(
          isA<RemoteStorageException>().having(
            (error) => error.code,
            'code',
            530,
          ),
        ),
      );

      final client = await connectRemoteStorage(
        _profile(port: server.port),
      );
      addTearDown(client.close);
      await expectLater(
        client.download('/besar.bin', maxBytes: 4),
        throwsA(
          isA<RemoteStorageException>().having(
            (error) => error.message,
            'message',
            'Ukuran file melebihi batas {limit}',
          ),
        ),
      );
      // Koneksi tetap sinkron setelah transfer dibatalkan karena batas ukuran.
      expect(await client.list('/'), hasLength(1));
    });
  });

  group('klien WebDAV', () {
    test('browse, unduh, unggah, buat, ubah nama, dan hapus via prefix',
        () async {
      final server = _FakeWebDavServer(
        basePath: '/dav',
        dirs: <String>{'/', '/folder'},
        files: <String, List<int>>{
          '/halo dunia.txt': utf8.encode('halo dav'),
          '/folder/anak.txt': utf8.encode('anak'),
        },
      );
      await server.start();
      addTearDown(server.stop);
      final client = await connectRemoteStorage(
        _profile(
          kind: RemoteStorageKind.webdav,
          port: server.port,
          basePath: '/dav',
        ),
      );
      addTearDown(client.close);

      final entries = await client.list('/');
      expect(
        entries.map((entry) => entry.name).toSet(),
        <String>{'folder', 'halo dunia.txt'},
      );
      expect(
        utf8.decode(await client.download('/halo dunia.txt')),
        'halo dav',
      );

      await client.upload('/folder/baru.txt', utf8.encode('baru'));
      expect(utf8.decode(server.files['/folder/baru.txt']!), 'baru');

      await client.createDirectory('/folder/sub');
      expect(server.dirs.contains('/folder/sub'), isTrue);

      await client.rename(
        '/folder/baru.txt',
        '/folder/ganti.txt',
        isDirectory: false,
      );
      expect(server.files.containsKey('/folder/baru.txt'), isFalse);
      expect(utf8.decode(server.files['/folder/ganti.txt']!), 'baru');

      await client.rename(
        '/folder/sub',
        '/folder/sub-baru',
        isDirectory: true,
      );
      expect(server.dirs.contains('/folder/sub-baru'), isTrue);

      await client.delete('/folder/ganti.txt', isDirectory: false);
      expect(server.files.containsKey('/folder/ganti.txt'), isFalse);
      await client.delete('/folder/sub-baru', isDirectory: true);
      expect(server.dirs.contains('/folder/sub-baru'), isFalse);
    });

    test('autentikasi salah dan batas ukuran menghasilkan error', () async {
      final server = _FakeWebDavServer(
        basePath: '/dav',
        dirs: <String>{'/'},
        files: <String, List<int>>{
          '/besar.bin': List<int>.filled(10, 1),
        },
      );
      await server.start();
      addTearDown(server.stop);
      await expectLater(
        connectRemoteStorage(
          _profile(
            kind: RemoteStorageKind.webdav,
            port: server.port,
            basePath: '/dav',
            password: 'salah',
          ),
        ),
        throwsA(
          isA<RemoteStorageException>().having(
            (error) => error.code,
            'code',
            401,
          ),
        ),
      );

      final client = await connectRemoteStorage(
        _profile(
          kind: RemoteStorageKind.webdav,
          port: server.port,
          basePath: '/dav',
        ),
      );
      addTearDown(client.close);
      await expectLater(
        client.download('/besar.bin', maxBytes: 4),
        throwsA(
          isA<RemoteStorageException>().having(
            (error) => error.message,
            'message',
            'Ukuran file melebihi batas {limit}',
          ),
        ),
      );
    });
  });
}

class _FakeFtpServer {
  _FakeFtpServer({
    Map<String, List<int>>? files,
    Set<String>? dirs,
    this.supportMlsd = true,
    this.supportPasv = true,
  })  : files = <String, List<int>>{
          for (final entry in (files ?? <String, List<int>>{}).entries)
            normalizeRemotePath(entry.key): List<int>.of(entry.value),
        },
        dirs = <String>{
          for (final dir in (dirs ?? <String>{'/'})) normalizeRemotePath(dir),
        };

  final Map<String, List<int>> files;
  final Set<String> dirs;
  final bool supportMlsd;
  final bool supportPasv;
  ServerSocket? _server;
  ServerSocket? _dataServer;
  final List<Socket> _clients = <Socket>[];
  String _cwd = '/';
  String? _pendingUser;
  String? _renameFrom;

  int get port => _server!.port;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((socket) {
      _clients.add(socket);
      unawaited(_greet(socket));
    });
  }

  Future<void> stop() async {
    for (final client in _clients) {
      client.destroy();
    }
    _clients.clear();
    try {
      await _dataServer?.close();
    } catch (_) {
      // Abaikan.
    }
    _dataServer = null;
    try {
      await _server?.close();
    } catch (_) {
      // Abaikan.
    }
    _server = null;
  }

  Future<void> _greet(Socket socket) async {
    await _reply(socket, '220 Fake FTP siap');
    final lines = socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    lines.listen(
      (line) => unawaited(_handle(socket, line)),
      onError: (_) {},
      onDone: () {},
    );
  }

  Future<void> _reply(Socket socket, String line) async {
    try {
      socket.write('$line\r\n');
      await socket.flush();
    } catch (_) {
      // Klien mungkin sudah menutup.
    }
  }

  String _pathArg(String arg) {
    final trimmed = arg.trim();
    if (trimmed.isEmpty) {
      return _cwd;
    }
    if (!trimmed.startsWith('/')) {
      return normalizeRemotePath('$_cwd/$trimmed');
    }
    return normalizeRemotePath(trimmed);
  }

  Future<void> _handle(Socket socket, String line) async {
    final space = line.indexOf(' ');
    final command = (space < 0 ? line : line.substring(0, space)).toUpperCase();
    final arg = space < 0 ? '' : line.substring(space + 1);

    switch (command) {
      case 'USER':
        _pendingUser = arg.trim();
        await _reply(socket, '331 Password required');
        return;
      case 'PASS':
        if ((_pendingUser == 'user' && arg == 'rahasia') ||
            _pendingUser == 'anonymous') {
          await _reply(socket, '230 Logged in');
        } else {
          await _reply(socket, '530 Login incorrect');
        }
        return;
      case 'OPTS':
        await _reply(socket, '200 OK');
        return;
      case 'TYPE':
        await _reply(socket, '200 Type set');
        return;
      case 'CWD':
        final path = _pathArg(arg);
        if (dirs.contains(path)) {
          _cwd = path;
          await _reply(socket, '250 CWD ok');
        } else {
          await _reply(socket, '550 No such directory');
        }
        return;
      case 'PASV':
        if (!supportPasv) {
          await _reply(socket, '502 PASV not supported');
          return;
        }
        await _startPassive(socket, extended: false);
        return;
      case 'EPSV':
        await _startPassive(socket, extended: true);
        return;
      case 'MLSD':
        if (!supportMlsd) {
          await _reply(socket, '500 MLSD not supported');
          return;
        }
        await _sendListing(socket, _pathArg(arg), extended: true);
        return;
      case 'LIST':
        await _sendListing(socket, _pathArg(arg), extended: false);
        return;
      case 'RETR':
        await _sendFile(socket, _pathArg(arg));
        return;
      case 'STOR':
        await _receiveFile(socket, _pathArg(arg));
        return;
      case 'MKD':
        final path = _pathArg(arg);
        if (dirs.contains(path) || files.containsKey(path)) {
          await _reply(socket, '550 Already exists');
          return;
        }
        dirs.add(path);
        await _reply(socket, '257 "$path" created');
        return;
      case 'DELE':
        final path = _pathArg(arg);
        if (files.remove(path) == null) {
          await _reply(socket, '550 No such file');
        } else {
          await _reply(socket, '250 Deleted');
        }
        return;
      case 'RMD':
        final path = _pathArg(arg);
        if (!dirs.contains(path) || path == '/') {
          await _reply(socket, '550 No such directory');
          return;
        }
        dirs.remove(path);
        files.removeWhere((key, _) => key.startsWith('$path/'));
        dirs.removeWhere((dir) => dir.startsWith('$path/'));
        await _reply(socket, '250 Removed');
        return;
      case 'RNFR':
        final path = _pathArg(arg);
        if (files.containsKey(path) || dirs.contains(path)) {
          _renameFrom = path;
          await _reply(socket, '350 Ready for RNTO');
        } else {
          await _reply(socket, '550 No such item');
        }
        return;
      case 'RNTO':
        final source = _renameFrom;
        final target = _pathArg(arg);
        if (source == null ||
            !(files.containsKey(source) || dirs.contains(source)) ||
            files.containsKey(target) ||
            dirs.contains(target)) {
          await _reply(socket, '550 Rename failed');
          return;
        }
        if (dirs.contains(source)) {
          final movedDirs = dirs
              .where((dir) => dir == source || dir.startsWith('$source/'))
              .toList();
          for (final dir in movedDirs) {
            dirs.remove(dir);
            dirs.add('$target${dir.substring(source.length)}');
          }
          final movedFiles = files.entries
              .where((entry) => entry.key.startsWith('$source/'))
              .toList();
          for (final entry in movedFiles) {
            files.remove(entry.key);
            files['$target${entry.key.substring(source.length)}'] = entry.value;
          }
        } else {
          final content = files.remove(source)!;
          files[target] = content;
        }
        _renameFrom = null;
        await _reply(socket, '250 Renamed');
        return;
      case 'QUIT':
        await _reply(socket, '221 Bye');
        socket.destroy();
        return;
      default:
        await _reply(socket, '500 Unknown command');
    }
  }

  Future<void> _startPassive(Socket socket, {required bool extended}) async {
    try {
      await _dataServer?.close();
    } catch (_) {
      // Abaikan.
    }
    final dataServer = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _dataServer = dataServer;
    final port = dataServer.port;
    if (extended) {
      await _reply(socket, '229 Entering Extended Passive Mode (|||$port|)');
    } else {
      await _reply(
        socket,
        '227 Entering Passive Mode '
        '(127,0,0,1,${port >> 8},${port & 255})',
      );
    }
  }

  Future<Socket> _acceptData() async {
    final server = _dataServer;
    if (server == null) {
      throw StateError('PASV belum dipanggil');
    }
    final socket = await server.first.timeout(const Duration(seconds: 5));
    _dataServer = null;
    try {
      await server.close();
    } catch (_) {
      // Abaikan.
    }
    return socket;
  }

  String? _childName(String directory, String item) {
    final prefix = directory == '/' ? '/' : '$directory/';
    if (!item.startsWith(prefix)) {
      return null;
    }
    final remainder = item.substring(prefix.length);
    if (remainder.isEmpty || remainder.contains('/')) {
      return null;
    }
    return remainder;
  }

  Future<void> _sendListing(
    Socket socket,
    String path, {
    required bool extended,
  }) async {
    if (!dirs.contains(path)) {
      await _reply(socket, '550 No such directory');
      return;
    }
    await _reply(socket, '150 Opening data connection');
    final data = await _acceptData();
    final buffer = StringBuffer();
    for (final dir in dirs) {
      final name = _childName(path, dir);
      if (name == null) {
        continue;
      }
      if (extended) {
        buffer.write('type=dir;modify=20240102030405; $name\r\n');
      } else {
        buffer.write(
          'drwxr-xr-x 2 user group 4096 Jan 02 03:04 $name\r\n',
        );
      }
    }
    for (final entry in files.entries) {
      final name = _childName(path, entry.key);
      if (name == null) {
        continue;
      }
      if (extended) {
        buffer.write(
          'type=file;size=${entry.value.length};'
          'modify=20240102030405; $name\r\n',
        );
      } else {
        buffer.write(
          '-rw-r--r-- 1 user group ${entry.value.length} '
          'Jan 02 03:04 $name\r\n',
        );
      }
    }
    data.write(buffer.toString());
    await data.flush();
    await data.close();
    data.destroy();
    await _reply(socket, '226 Transfer complete');
  }

  Future<void> _sendFile(Socket socket, String path) async {
    final content = files[path];
    if (content == null) {
      await _reply(socket, '550 No such file');
      return;
    }
    await _reply(socket, '150 Opening data connection');
    final data = await _acceptData();
    data.add(content);
    await data.flush();
    await data.close();
    data.destroy();
    await _reply(socket, '226 Transfer complete');
  }

  Future<void> _receiveFile(Socket socket, String path) async {
    final parent = remoteParentPath(path);
    if (!dirs.contains(parent) ||
        validateRemoteEntryName(remoteBaseName(path)) != null) {
      await _reply(socket, '550 Cannot store file');
      return;
    }
    await _reply(socket, '150 Ok to send data');
    final data = await _acceptData();
    final builder = BytesBuilder(copy: false);
    await for (final chunk in data) {
      builder.add(chunk);
    }
    data.destroy();
    files[path] = builder.takeBytes();
    await _reply(socket, '226 Transfer complete');
  }
}

class _FakeWebDavServer {
  _FakeWebDavServer({
    required this.basePath,
    Map<String, List<int>>? files,
    Set<String>? dirs,
  })  : files = <String, List<int>>{
          for (final entry in (files ?? <String, List<int>>{}).entries)
            normalizeRemotePath(entry.key): List<int>.of(entry.value),
        },
        dirs = <String>{
          for (final dir in (dirs ?? <String>{'/'})) normalizeRemotePath(dir),
        };

  final String basePath;
  final Map<String, List<int>> files;
  final Set<String> dirs;
  HttpServer? _server;

  int get port => _server!.port;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((request) => unawaited(_handle(request)));
  }

  Future<void> stop() async {
    try {
      await _server?.close(force: true);
    } catch (_) {
      // Abaikan.
    }
    _server = null;
  }

  String? _remotePathFromUri(Uri uri) {
    final baseSegments =
        basePath.split('/').where((segment) => segment.isNotEmpty).toList();
    final segments = uri.pathSegments;
    if (segments.length < baseSegments.length) {
      return null;
    }
    for (var i = 0; i < baseSegments.length; i++) {
      if (segments[i] != baseSegments[i]) {
        return null;
      }
    }
    final rest = segments.skip(baseSegments.length).toList();
    return normalizeRemotePath('/${rest.join('/')}');
  }

  String _escapeXml(String raw) => raw
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  String _href(String remotePath, bool isDirectory) {
    final base = basePath == '/' ? '' : basePath;
    final segments =
        remotePath == '/' ? <String>[] : remotePath.substring(1).split('/');
    final encoded = segments.map(Uri.encodeComponent).join('/');
    var path = '$base${encoded.isEmpty ? '' : '/$encoded'}';
    if (path.isEmpty) {
      path = '/';
    }
    if (isDirectory && !path.endsWith('/')) {
      path = '$path/';
    }
    return _escapeXml(path);
  }

  String _entryXml(String path, bool isDirectory) {
    final size = isDirectory ? null : files[path]?.length ?? 0;
    final modified = HttpDate.format(DateTime.utc(2024, 1, 2, 3, 4, 5));
    return '<D:response><D:href>${_href(path, isDirectory)}</D:href>'
        '<D:propstat><D:prop><D:resourcetype>'
        '${isDirectory ? '<D:collection/>' : ''}'
        '</D:resourcetype>'
        '${isDirectory ? '' : '<D:getcontentlength>$size</D:getcontentlength>'}'
        '<D:getlastmodified>$modified</D:getlastmodified>'
        '</D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat>'
        '</D:response>';
  }

  String? _childName(String directory, String item) {
    final prefix = directory == '/' ? '/' : '$directory/';
    if (!item.startsWith(prefix)) {
      return null;
    }
    final remainder = item.substring(prefix.length);
    if (remainder.isEmpty || remainder.contains('/')) {
      return null;
    }
    return remainder;
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final expectedAuth = 'Basic ${base64Encode(utf8.encode('user:rahasia'))}';
      if (request.headers.value(HttpHeaders.authorizationHeader) !=
          expectedAuth) {
        request.response.statusCode = HttpStatus.unauthorized;
        request.response.headers.set(
          HttpHeaders.wwwAuthenticateHeader,
          'Basic realm="dav"',
        );
        await request.response.close();
        return;
      }
      final remotePath = _remotePathFromUri(request.uri);
      if (remotePath == null) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      switch (request.method.toUpperCase()) {
        case 'PROPFIND':
          await _propfind(request, remotePath);
          return;
        case 'GET':
          final content = files[remotePath];
          if (content == null) {
            request.response.statusCode = HttpStatus.notFound;
          } else {
            request.response.headers.contentType = ContentType.binary;
            request.response.contentLength = content.length;
            request.response.add(content);
          }
          await request.response.close();
          return;
        case 'PUT':
          final builder = BytesBuilder(copy: false);
          await for (final chunk in request) {
            builder.add(chunk);
          }
          final parent = remoteParentPath(remotePath);
          if (!dirs.contains(parent) || remotePath == '/') {
            request.response.statusCode = HttpStatus.conflict;
          } else {
            final existed = files.containsKey(remotePath);
            files[remotePath] = builder.takeBytes();
            request.response.statusCode =
                existed ? HttpStatus.noContent : HttpStatus.created;
          }
          await request.response.close();
          return;
        case 'MKCOL':
          final parent = remoteParentPath(remotePath);
          if (dirs.contains(remotePath) ||
              files.containsKey(remotePath) ||
              !dirs.contains(parent)) {
            request.response.statusCode = HttpStatus.methodNotAllowed;
          } else {
            dirs.add(remotePath);
            request.response.statusCode = HttpStatus.created;
          }
          await request.response.close();
          return;
        case 'DELETE':
          if (!files.containsKey(remotePath) && !dirs.contains(remotePath)) {
            request.response.statusCode = HttpStatus.notFound;
          } else {
            files.remove(remotePath);
            if (dirs.remove(remotePath)) {
              files.removeWhere((key, _) => key.startsWith('$remotePath/'));
              dirs.removeWhere((dir) => dir.startsWith('$remotePath/'));
            }
            request.response.statusCode = HttpStatus.noContent;
          }
          await request.response.close();
          return;
        case 'MOVE':
          final destinationRaw = request.headers.value('destination');
          final destinationUri =
              destinationRaw == null ? null : Uri.tryParse(destinationRaw);
          final destination = destinationUri == null
              ? null
              : _remotePathFromUri(destinationUri);
          if (destination == null) {
            request.response.statusCode = HttpStatus.badRequest;
          } else if (destination == remotePath) {
            request.response.statusCode = HttpStatus.forbidden;
          } else if (files.containsKey(destination) ||
              dirs.contains(destination)) {
            request.response.statusCode = HttpStatus.preconditionFailed;
          } else if (files.containsKey(remotePath)) {
            files[destination] = files.remove(remotePath)!;
            request.response.statusCode = HttpStatus.created;
          } else if (dirs.contains(remotePath) && remotePath != '/') {
            final movedDirs = dirs
                .where((dir) =>
                    dir == remotePath || dir.startsWith('$remotePath/'))
                .toList();
            for (final dir in movedDirs) {
              dirs.remove(dir);
              dirs.add('$destination${dir.substring(remotePath.length)}');
            }
            final movedFiles = files.entries
                .where((entry) => entry.key.startsWith('$remotePath/'))
                .toList();
            for (final entry in movedFiles) {
              files.remove(entry.key);
              files['$destination${entry.key.substring(remotePath.length)}'] =
                  entry.value;
            }
            request.response.statusCode = HttpStatus.created;
          } else {
            request.response.statusCode = HttpStatus.notFound;
          }
          await request.response.close();
          return;
        default:
          request.response.statusCode = HttpStatus.methodNotAllowed;
          await request.response.close();
          return;
      }
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {
        // Abaikan.
      }
    }
  }

  Future<void> _propfind(HttpRequest request, String path) async {
    final isDirectory = dirs.contains(path);
    final isFile = files.containsKey(path);
    if (!isDirectory && !isFile) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    final depth = request.headers.value('depth') ?? '1';
    final buffer = StringBuffer()
      ..write('<?xml version="1.0" encoding="utf-8"?>')
      ..write('<D:multistatus xmlns:D="DAV:">');
    if (isDirectory) {
      buffer.write(_entryXml(path, true));
      if (depth != '0') {
        for (final dir in dirs) {
          final name = _childName(path, dir);
          if (name != null) {
            buffer.write(_entryXml('${path == '/' ? '' : path}/$name', true));
          }
        }
        for (final entry in files.entries) {
          final name = _childName(path, entry.key);
          if (name != null) {
            buffer.write(
              _entryXml('${path == '/' ? '' : path}/$name', false),
            );
          }
        }
      }
    } else {
      buffer.write(_entryXml(path, false));
    }
    buffer.write('</D:multistatus>');
    final body = utf8.encode(buffer.toString());
    request.response.statusCode = 207;
    request.response.headers.contentType = ContentType('application', 'xml');
    request.response.contentLength = body.length;
    request.response.add(body);
    await request.response.close();
  }
}
