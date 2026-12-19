import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_lfs_client.dart';
import 'package:ncode/core/git_remote.dart';

void main() {
  group('Kunci Git LFS', () {
    test('locksUri diturunkan dari remote HTTP dan SSH', () {
      expect(
        GitLfsClient.locksUriForRemote(
          'https://example.com/team/repo.git',
        ).toString(),
        'https://example.com/team/repo.git/info/lfs/locks',
      );
      expect(
        GitLfsClient.locksUriForRemote('git@example.com:team/repo.git')
            .toString(),
        'https://example.com/team/repo.git/info/lfs/locks',
      );
    });

    test('listLocks mengikuti next_cursor dan memakai autentikasi remote',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requests = <Map<String, String?>>[];
      server.listen((request) async {
        requests.add(<String, String?>{
          'method': request.method,
          'uri': request.uri.toString(),
          'auth': request.headers.value(HttpHeaders.authorizationHeader),
        });
        final cursor = request.uri.queryParameters['cursor'];
        request.response.statusCode = 200;
        request.response.headers.contentType =
            ContentType('application', 'vnd.git-lfs+json');
        request.response.write(
          jsonEncode(
            cursor == 'next-1'
                ? <String, Object?>{
                    'locks': <Object?>[
                      <String, Object?>{
                        'id': '2',
                        'path': 'aset/dua.bin',
                        'owner': <String, Object?>{'name': 'siti'},
                        'locked_at': '2026-01-02T03:04:05Z',
                      },
                    ],
                  }
                : <String, Object?>{
                    'locks': <Object?>[
                      <String, Object?>{
                        'id': '1',
                        'path': 'aset/satu.bin',
                        'owner': <String, Object?>{'name': 'budi'},
                        'locked_at': '2026-01-01T00:00:00Z',
                      },
                    ],
                    'next_cursor': 'next-1',
                  },
          ),
        );
        await request.response.close();
      });

      final client = GitLfsClient(
        remoteUrl: 'http://127.0.0.1:${server.port}/repo.git',
        credentials: const GitRemoteCredentials(username: 'u', token: 't'),
      );
      try {
        final locks = await client.listLocks(
          path: 'aset/satu.bin',
          ref: 'refs/heads/main',
        );
        expect(locks, hasLength(2));
        expect(locks.first.id, '1');
        expect(locks.first.path, 'aset/satu.bin');
        expect(locks.first.owner, 'budi');
        expect(locks.first.lockedAt, DateTime.utc(2026));
        expect(locks.last.id, '2');
        expect(locks.last.owner, 'siti');
      } finally {
        client.close();
      }

      expect(requests, hasLength(2));
      final expectedAuth = 'Basic ${base64Encode(utf8.encode('u:t'))}';
      expect(requests.every((r) => r['method'] == 'GET'), isTrue);
      expect(requests.every((r) => r['auth'] == expectedAuth), isTrue);
      expect(
        requests.first['uri'],
        '/repo.git/info/lfs/locks?path=aset%2Fsatu.bin&ref=refs%2Fheads%2Fmain',
      );
      expect(requests.last['uri'], contains('cursor=next-1'));
    });

    test('createLock mengirim path/ref dan menolak 409 dengan pemilik',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      Map<String, Object?>? captured;
      server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        captured = <String, Object?>{
          'contentType': request.headers.value(HttpHeaders.contentTypeHeader),
          'body': jsonDecode(body),
        };
        request.response.headers.contentType =
            ContentType('application', 'vnd.git-lfs+json');
        if ((jsonDecode(body) as Map)['path'] == 'sudah.bin') {
          request.response.statusCode = 409;
          request.response.write(
            jsonEncode(<String, Object?>{
              'lock': <String, Object?>{
                'id': '9',
                'path': 'sudah.bin',
                'owner': <String, Object?>{'name': 'andi'},
              },
            }),
          );
        } else {
          request.response.statusCode = 201;
          request.response.write(
            jsonEncode(<String, Object?>{
              'lock': <String, Object?>{
                'id': '3',
                'path': 'data.bin',
                'owner': <String, Object?>{'name': 'budi'},
              },
            }),
          );
        }
        await request.response.close();
      });

      final client = GitLfsClient(
        remoteUrl: 'http://127.0.0.1:${server.port}/repo.git',
        credentials: const GitRemoteCredentials(username: 'u', token: 't'),
      );
      try {
        final lock = await client.createLock('data.bin', ref: 'main');
        expect(lock.id, '3');
        expect(lock.path, 'data.bin');
        expect(lock.owner, 'budi');
        expect(captured!['contentType'], contains('vnd.git-lfs+json'));
        expect(captured!['body'], <String, Object?>{
          'path': 'data.bin',
          'ref': 'main',
        });

        Object? error;
        try {
          await client.createLock('sudah.bin');
        } catch (caught) {
          error = caught;
        }
        expect(error, isA<GitRemoteException>());
        expect(error.toString(), contains('sudah dikunci'));
        expect(error.toString(), contains('andi'));
      } finally {
        client.close();
      }
    });

    test('unlock memanggil endpoint unlock dengan force', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      Map<String, Object?>? captured;
      server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        captured = <String, Object?>{
          'method': request.method,
          'uri': request.uri.toString(),
          'body': jsonDecode(body),
        };
        request.response.statusCode = 200;
        request.response.write('{}');
        await request.response.close();
      });

      final client = GitLfsClient(
        remoteUrl: 'http://127.0.0.1:${server.port}/repo.git',
        credentials: const GitRemoteCredentials(username: 'u', token: 't'),
      );
      try {
        await client.unlock('lock id/1', force: true);
      } finally {
        client.close();
      }
      expect(captured!['method'], 'POST');
      expect(
        captured!['uri'],
        '/repo.git/info/lfs/locks/lock%20id%2F1/unlock',
      );
      expect(captured!['body'], <String, Object?>{'force': true});
    });

    test('createLock dan unlock menolak argumen kosong', () async {
      final client = GitLfsClient(
        remoteUrl: 'https://example.com/repo.git',
        credentials: const GitRemoteCredentials(token: 't'),
      );
      try {
        await expectLater(
          client.createLock('  '),
          throwsA(isA<GitRemoteException>()),
        );
        await expectLater(
          client.unlock(' '),
          throwsA(isA<GitRemoteException>()),
        );
      } finally {
        client.close();
      }
    });
  });
}
