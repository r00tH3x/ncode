import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_pull_request.dart';
import 'package:ncode/core/git_remote.dart';

void main() {
  group('GitPullRequestTarget', () {
    test('mengenali GitHub HTTPS, SSH, dan scp-like', () {
      final https = GitPullRequestTarget.tryParse(
        'https://github.com/pemilik/proyek.git',
      )!;
      expect(https.provider, GitPullRequestProvider.github);
      expect(https.host, 'github.com');
      expect(https.projectPath, 'pemilik/proyek');
      expect(https.apiBase.toString(), 'https://api.github.com');

      final ssh = GitPullRequestTarget.tryParse(
        'git@github.com:pemilik/proyek.git',
      )!;
      expect(ssh.provider, GitPullRequestProvider.github);
      expect(ssh.projectPath, 'pemilik/proyek');

      final ssh2 = GitPullRequestTarget.tryParse(
        'ssh://git@github.com:2222/pemilik/proyek',
      )!;
      expect(ssh2.projectPath, 'pemilik/proyek');
    });

    test('mengenali GitLab dengan namespace bertingkat', () {
      final target = GitPullRequestTarget.tryParse(
        'git@gitlab.com:grup/sub/proyek.git',
      )!;
      expect(target.provider, GitPullRequestProvider.gitlab);
      expect(target.host, 'gitlab.com');
      expect(target.projectPath, 'grup/sub/proyek');
      expect(target.apiBase.toString(), 'https://gitlab.com/api/v4');
    });

    test('mengenali instance GitHub/GitLab mandiri', () {
      final github = GitPullRequestTarget.tryParse(
        'https://github.corp.local/team/repo.git',
      )!;
      expect(github.provider, GitPullRequestProvider.github);
      expect(github.apiBase.toString(), 'https://github.corp.local/api/v3');

      final gitlab = GitPullRequestTarget.tryParse(
        'https://gitlab.corp.local/team/repo.git',
      )!;
      expect(gitlab.provider, GitPullRequestProvider.gitlab);
      expect(gitlab.apiBase.toString(), 'https://gitlab.corp.local/api/v4');
    });

    test('menolak remote lain, URL rusak, dan path kurang', () {
      expect(GitPullRequestTarget.tryParse(null), isNull);
      expect(GitPullRequestTarget.tryParse(''), isNull);
      expect(
        GitPullRequestTarget.tryParse('https://example.com/a/b.git'),
        isNull,
      );
      expect(
        GitPullRequestTarget.tryParse('https://github.com/hanya-satu.git'),
        isNull,
      );
      expect(GitPullRequestTarget.tryParse('bukan url'), isNull);
      expect(
        GitPullRequestTarget.tryParse('ftp://github.com/a/b.git'),
        isNull,
      );
    });
  });

  group('GitPullRequestClient', () {
    test('membuat Pull Request GitHub dengan token Bearer', () async {
      final router = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => router.close(force: true));
      Map<String, Object?>? captured;
      router.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        captured = <String, Object?>{
          'method': request.method,
          'path': request.uri.path,
          'authorization': request.headers.value('authorization'),
          'accept': request.headers.value(HttpHeaders.acceptHeader),
          'user-agent': request.headers.value(HttpHeaders.userAgentHeader),
          'body': jsonDecode(body),
        };
        request.response.statusCode = 201;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode(<String, Object?>{
            'html_url': 'https://github.com/pemilik/proyek/pull/7',
            'number': 7,
          }),
        );
        await request.response.close();
      });

      final client = GitPullRequestClient(
        remoteUrl: 'https://github.com/pemilik/proyek.git',
        credentials: const GitRemoteCredentials(token: 'gh-token'),
        target: GitPullRequestTarget(
          provider: GitPullRequestProvider.github,
          host: 'localhost',
          projectPath: 'pemilik/proyek',
          apiBase: Uri.parse('http://127.0.0.1:${router.port}'),
        ),
      );
      try {
        final result = await client.create(
          title: 'Perbaikan',
          body: 'Isi PR',
          base: 'main',
          head: 'fitur',
          draft: true,
        );
        expect(result.provider, GitPullRequestProvider.github);
        expect(result.number, 7);
        expect(result.url, 'https://github.com/pemilik/proyek/pull/7');
      } finally {
        client.close();
      }

      expect(captured, isNotNull);
      expect(captured!['method'], 'POST');
      expect(captured!['path'], '/repos/pemilik/proyek/pulls');
      expect(captured!['authorization'], 'Bearer gh-token');
      expect(captured!['accept'], 'application/vnd.github+json');
      expect(captured!['user-agent'], contains('Ncode/1.45.1'));
      expect(captured!['body'], <String, Object?>{
        'title': 'Perbaikan',
        'body': 'Isi PR',
        'base': 'main',
        'head': 'fitur',
        'draft': true,
      });
    });

    test('membuat Merge Request GitLab dengan PRIVATE-TOKEN', () async {
      final router = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => router.close(force: true));
      Map<String, Object?>? captured;
      router.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        captured = <String, Object?>{
          'method': request.method,
          'uri': request.uri.toString(),
          'private-token': request.headers.value('private-token'),
          'accept': request.headers.value(HttpHeaders.acceptHeader),
          'body': jsonDecode(body),
        };
        request.response.statusCode = 201;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode(<String, Object?>{
            'web_url': 'https://gitlab.com/grup/sub/proyek/-/merge_requests/3',
            'iid': 3,
          }),
        );
        await request.response.close();
      });

      final client = GitPullRequestClient(
        remoteUrl: 'git@gitlab.com:grup/sub/proyek.git',
        credentials: const GitRemoteCredentials(token: 'gl-token'),
        target: GitPullRequestTarget(
          provider: GitPullRequestProvider.gitlab,
          host: 'localhost',
          projectPath: 'grup/sub/proyek',
          apiBase: Uri.parse('http://127.0.0.1:${router.port}/api/v4'),
        ),
      );
      try {
        final result = await client.create(
          title: 'Fitur baru',
          body: 'Keterangan',
          base: 'main',
          head: 'fitur',
        );
        expect(result.provider, GitPullRequestProvider.gitlab);
        expect(result.number, 3);
        expect(
          result.url,
          'https://gitlab.com/grup/sub/proyek/-/merge_requests/3',
        );
      } finally {
        client.close();
      }

      expect(captured, isNotNull);
      expect(captured!['method'], 'POST');
      expect(captured!['private-token'], 'gl-token');
      expect(captured!['accept'], 'application/json');
      expect(
        captured!['uri'],
        '/api/v4/projects/grup%2Fsub%2Fproyek/merge_requests',
      );
      expect(captured!['body'], <String, Object?>{
        'source_branch': 'fitur',
        'target_branch': 'main',
        'title': 'Fitur baru',
        'description': 'Keterangan',
      });
    });

    test('menolak token kosong, branch sama, dan judul kosong', () async {
      final noToken = GitPullRequestClient(
        remoteUrl: 'https://github.com/pemilik/proyek.git',
      );
      try {
        await expectLater(
          noToken.create(title: 'A', body: '', base: 'main', head: 'fitur'),
          throwsA(isA<GitRemoteException>()),
        );
      } finally {
        noToken.close();
      }

      final client = GitPullRequestClient(
        remoteUrl: 'https://github.com/pemilik/proyek.git',
        credentials: const GitRemoteCredentials(token: 'token'),
      );
      try {
        await expectLater(
          client.create(title: 'A', body: '', base: 'main', head: 'main'),
          throwsA(isA<GitRemoteException>()),
        );
        await expectLater(
          client.create(title: '  ', body: '', base: 'main', head: 'fitur'),
          throwsA(isA<GitRemoteException>()),
        );
        await expectLater(
          client.create(title: 'A', body: '', base: ' ', head: 'fitur'),
          throwsA(isA<GitRemoteException>()),
        );
      } finally {
        client.close();
      }
    });

    test('meneruskan detail penolakan 422 GitHub/GitLab', () async {
      final router = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => router.close(force: true));
      router.listen((request) async {
        await request.drain<void>();
        request.response.statusCode = 422;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode(<String, Object?>{
            'message': 'Validation Failed',
            'errors': <Object?>[
              <String, Object?>{'field': 'head', 'code': 'invalid'},
            ],
          }),
        );
        await request.response.close();
      });

      final client = GitPullRequestClient(
        remoteUrl: 'https://github.com/pemilik/proyek.git',
        credentials: const GitRemoteCredentials(token: 'token'),
        target: GitPullRequestTarget(
          provider: GitPullRequestProvider.github,
          host: 'localhost',
          projectPath: 'pemilik/proyek',
          apiBase: Uri.parse('http://127.0.0.1:${router.port}'),
        ),
      );
      try {
        Object? error;
        try {
          await client.create(
            title: 'A',
            body: '',
            base: 'main',
            head: 'tidak-ada',
          );
        } catch (caught) {
          error = caught;
        }
        expect(error, isA<GitRemoteException>());
        final message = error.toString();
        expect(message, contains('HTTP 422'));
        expect(message, contains('Validation Failed'));
        expect(message, contains('head invalid'));
      } finally {
        client.close();
      }
    });

    test('tidak mengirim token ke host lain saat dialihkan', () async {
      final targetServer = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => targetServer.close(force: true));
      var targetHit = false;
      String? targetAuth;
      targetServer.listen((request) async {
        targetHit = true;
        targetAuth = request.headers.value(HttpHeaders.authorizationHeader);
        await request.drain<void>();
        request.response.statusCode = 201;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode(<String, Object?>{
            'html_url': 'https://github.com/pemilik/proyek/pull/9',
            'number': 9,
          }),
        );
        await request.response.close();
      });

      final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => origin.close(force: true));
      origin.listen((request) async {
        await request.drain<void>();
        request.response.statusCode = 307;
        request.response.headers.set(
          HttpHeaders.locationHeader,
          'http://127.0.0.1:${targetServer.port}/repos/pemilik/proyek/pulls',
        );
        await request.response.close();
      });

      final client = GitPullRequestClient(
        remoteUrl: 'https://github.com/pemilik/proyek.git',
        credentials: const GitRemoteCredentials(token: 'rahasia'),
        target: GitPullRequestTarget(
          provider: GitPullRequestProvider.github,
          host: 'localhost',
          projectPath: 'pemilik/proyek',
          apiBase: Uri.parse('http://127.0.0.1:${origin.port}'),
        ),
      );
      try {
        final result = await client.create(
          title: 'A',
          body: '',
          base: 'main',
          head: 'fitur',
        );
        expect(result.number, 9);
      } finally {
        client.close();
      }
      expect(targetHit, isTrue);
      expect(targetAuth, isNull);
    });

    test('remote bukan GitHub/GitLab ditolak', () async {
      final client = GitPullRequestClient(
        remoteUrl: 'https://example.com/a/b.git',
        credentials: const GitRemoteCredentials(token: 'token'),
      );
      try {
        await expectLater(
          client.create(title: 'A', body: '', base: 'main', head: 'fitur'),
          throwsA(isA<GitRemoteException>()),
        );
      } finally {
        client.close();
      }
    });
  });
}
