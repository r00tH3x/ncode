import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/remote_file.dart';

void main() {
  group('remoteMirrorPath', () {
    test('menggabungkan root, profil, dan path remote', () {
      expect(
        remoteMirrorPath('/data/support', 'ssh-1', '/home/user/a.txt'),
        '/data/support/ssh-1/home/user/a.txt',
      );
      expect(
        remoteMirrorPath('/data/support/', 'ssh-1', 'home/user/a.txt'),
        '/data/support/ssh-1/home/user/a.txt',
      );
    });

    test('path remote dinormalkan sebelum dipakai', () {
      expect(
        remoteMirrorPath('/cache', 'ssh-2', '/var/www/../app//index.js'),
        '/cache/ssh-2/var/app/index.js',
      );
    });
  });

  group('parseRemoteMirrorPath', () {
    test('mengembalikan profil dan path remote', () {
      final parsed = parseRemoteMirrorPath(
        '/data/support/remote_edit',
        '/data/support/remote_edit/ssh-42/home/user/file.conf',
      );
      expect(parsed, isNotNull);
      expect(parsed!.profileId, 'ssh-42');
      expect(parsed.remotePath, '/home/user/file.conf');
    });

    test('root dengan garis miring di akhir tetap cocok', () {
      final parsed = parseRemoteMirrorPath(
        '/data/support/remote_edit/',
        '/data/support/remote_edit/ssh-7/etc/hosts',
      );
      expect(parsed?.profileId, 'ssh-7');
      expect(parsed?.remotePath, '/etc/hosts');
    });

    test('menolak path di luar root atau struktur rusak', () {
      expect(
        parseRemoteMirrorPath('/cache', '/lain/ssh-1/file.txt'),
        isNull,
      );
      expect(
        parseRemoteMirrorPath('/cache', '/cache/ssh-1'),
        isNull,
      );
      expect(
        parseRemoteMirrorPath('/cache', '/cache/ssh-1/'),
        isNull,
      );
      expect(
        parseRemoteMirrorPath('/cache', '/cache/../file.txt'),
        isNull,
      );
      expect(
        parseRemoteMirrorPath('/cache', '/cache/ssh.1/file.txt'),
        isNull,
      );
    });
  });

  group('RemoteFileStamp', () {
    test('JSON roundtrip dan data rusak', () {
      const stamp = RemoteFileStamp(modifyTime: 1700000000, size: 123);
      final decoded = RemoteFileStamp.fromJson(stamp.toJson());
      expect(decoded?.modifyTime, 1700000000);
      expect(decoded?.size, 123);
      expect(RemoteFileStamp.fromJson('rusak'), isNull);
      expect(RemoteFileStamp.fromJson(<String, Object?>{'size': 1}), isNull);
    });

    test('mendeteksi perubahan waktu atau ukuran', () {
      const baseline = RemoteFileStamp(modifyTime: 100, size: 10);
      expect(
        remoteFileStampChanged(
          baseline,
          const RemoteFileStamp(modifyTime: 100, size: 10),
        ),
        isFalse,
      );
      expect(
        remoteFileStampChanged(
          baseline,
          const RemoteFileStamp(modifyTime: 101, size: 10),
        ),
        isTrue,
      );
      expect(
        remoteFileStampChanged(
          baseline,
          const RemoteFileStamp(modifyTime: 100, size: 11),
        ),
        isTrue,
      );
    });

    test('tanpa modifyTime dari server tidak dianggap berubah', () {
      const baseline = RemoteFileStamp(modifyTime: 100, size: 10);
      expect(
        remoteFileStampChanged(
          baseline,
          const RemoteFileStamp(size: 99),
        ),
        isFalse,
      );
    });
  });

  group('RemoteFileRef', () {
    test('target dan label memakai profil kalau tersedia', () {
      const ref = RemoteFileRef(
        profileId: 'ssh-1',
        remotePath: '/home/deploy/app.txt',
        host: 'server.example.com',
        username: 'deploy',
        port: 2222,
        profileName: 'Produksi',
      );
      expect(ref.target, 'deploy@server.example.com:2222');
      expect(ref.label, 'Produksi');
    });

    test('target jatuh ke path remote kalau profil hilang', () {
      const ref = RemoteFileRef(
        profileId: 'ssh-1',
        remotePath: '/etc/hosts',
      );
      expect(ref.target, '/etc/hosts');
      expect(ref.label, '/etc/hosts');
      expect(ref.port, 22);
    });

    test('copyWith hanya mengganti field yang diminta', () {
      const ref = RemoteFileRef(
        profileId: 'ssh-1',
        remotePath: '/a.txt',
        host: 'a.com',
        username: 'u',
      );
      final copy = ref.copyWith(remotePath: '/b.txt', profileName: 'Staging');
      expect(copy.remotePath, '/b.txt');
      expect(copy.profileName, 'Staging');
      expect(copy.profileId, 'ssh-1');
      expect(copy.host, 'a.com');
      expect(copy.username, 'u');
    });
  });
}
