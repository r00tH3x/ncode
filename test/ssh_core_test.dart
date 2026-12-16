import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/sftp_path.dart';
import 'package:ncode/core/ssh_profile.dart';

void main() {
  group('SshProfile', () {
    const profile = SshProfile(
      id: 'ssh-1',
      name: 'Produksi',
      host: 'server.example.com',
      username: 'deploy',
      port: 2222,
      authMethod: SshAuthMethod.privateKey,
      password: 'rahasia',
      privateKey: '-----BEGIN OPENSSH PRIVATE KEY-----',
      passphrase: 'frasa',
      rememberPassword: false,
      lastUsed: 1234,
    );

    test('roundtrip JSON mempertahankan semua field', () {
      final decoded =
          decodeSshProfiles(encodeSshProfiles(<SshProfile>[profile]));
      expect(decoded.length, 1);
      final item = decoded.single;
      expect(item.id, profile.id);
      expect(item.name, profile.name);
      expect(item.host, profile.host);
      expect(item.username, profile.username);
      expect(item.port, 2222);
      expect(item.authMethod, SshAuthMethod.privateKey);
      expect(item.password, 'rahasia');
      expect(item.privateKey, profile.privateKey);
      expect(item.passphrase, 'frasa');
      expect(item.rememberPassword, isFalse);
      expect(item.lastUsed, 1234);
    });

    test('entri rusak dilewati dan ID duplikat dibuat unik', () {
      final raw = jsonEncode(<Object?>[
        <String, Object?>{'host': '', 'username': 'x'},
        <String, Object?>{
          'id': 'sama',
          'host': 'a.com',
          'username': 'satu',
        },
        <String, Object?>{
          'id': 'sama',
          'host': 'b.com',
          'username': 'dua',
        },
        'bukan map',
      ]);
      final profiles = decodeSshProfiles(raw);
      expect(profiles.length, 2);
      expect(profiles[0].id, 'sama');
      expect(profiles[1].id, isNot('sama'));
      expect(profiles[1].name, 'dua@b.com:22');
    });

    test('JSON tidak valid menghasilkan daftar kosong', () {
      expect(decodeSshProfiles('{bukan json'), isEmpty);
      expect(decodeSshProfiles('[]'), isEmpty);
      expect(decodeSshProfiles(null), isEmpty);
    });

    test('port di luar rentang dikembalikan ke 22', () {
      final profile = SshProfile.fromJson(<String, Object?>{
        'host': 'a.com',
        'username': 'u',
        'port': 70000,
      });
      expect(profile.port, 22);
    });

    test('target dan copyWith', () {
      expect(profile.target, 'deploy@server.example.com:2222');
      final copy = profile.copyWith(name: 'Staging', port: 22);
      expect(copy.name, 'Staging');
      expect(copy.port, 22);
      expect(copy.id, profile.id);
    });
  });

  group('validasi profil', () {
    test('parseSshPort menerima 1–65535 saja', () {
      expect(parseSshPort('22'), 22);
      expect(parseSshPort(' 65535 '), 65535);
      expect(parseSshPort('0'), isNull);
      expect(parseSshPort('65536'), isNull);
      expect(parseSshPort('abc'), isNull);
      expect(parseSshPort(''), isNull);
    });

    test('normalizeSshHost membersihkan skema dan spasi', () {
      expect(normalizeSshHost('  ssh://server.com/ '), 'server.com');
      expect(normalizeSshHost('server.com'), 'server.com');
      expect(normalizeSshHost('  '), '');
    });

    test('ID profil memakai waktu mikrodetik', () {
      final id = newSshProfileId(DateTime.fromMicrosecondsSinceEpoch(42));
      expect(id, 'ssh-42');
    });

    test('label metode autentikasi tetap teks sumber i18n', () {
      expect(SshAuthMethod.password.label, 'Kata sandi');
      expect(SshAuthMethod.privateKey.label, 'Kunci privat');
      expect(SshAuthMethod.fromId('key'), SshAuthMethod.privateKey);
      expect(SshAuthMethod.fromId(null), SshAuthMethod.password);
    });
  });

  group('known hosts', () {
    test('kunci host dinormalkan dan fingerprint disimpan', () {
      final map = <String, String>{
        sshKnownHostKey('Server.COM ', 22): 'SHA256:abc',
      };
      expect(map.keys.single, 'server.com:22');
      expect(map.values.single, 'SHA256:abc');

      final roundtrip = decodeSshKnownHosts(encodeSshKnownHosts(map));
      expect(roundtrip['server.com:22'], 'SHA256:abc');
    });

    test('known hosts rusak diabaikan', () {
      expect(decodeSshKnownHosts('bukan json'), isEmpty);
      expect(decodeSshKnownHosts('[]'), isEmpty);
    });

    test('describeSshFingerprint menambahkan prefiks SHA256', () {
      expect(describeSshFingerprint('SHA256:abc'), 'SHA256:abc');
      expect(describeSshFingerprint('abc'), 'SHA256:abc');
    });
  });

  group('sftp path', () {
    test('normalize merapikan garis miring, titik, dan ..', () {
      expect(normalizeSftpPath(''), '/');
      expect(normalizeSftpPath('/a//b/./c'), '/a/b/c');
      expect(normalizeSftpPath('/a/b/../c'), '/a/c');
      expect(normalizeSftpPath('/../../x'), '/x');
      expect(normalizeSftpPath('a/b/'), '/a/b');
    });

    test('join menghormati path absolut', () {
      expect(joinSftpPath('/home/user', 'file.txt'), '/home/user/file.txt');
      expect(joinSftpPath('/home/user', '/etc/hosts'), '/etc/hosts');
      expect(joinSftpPath('/', 'var'), '/var');
    });

    test('parent dan base name', () {
      expect(parentSftpPath('/home/user/file.txt'), '/home/user');
      expect(parentSftpPath('/home'), '/');
      expect(parentSftpPath('/'), '/');
      expect(sftpBaseName('/home/user/file.txt'), 'file.txt');
      expect(sftpBaseName('/'), '/');
    });

    test('isSftpRoot', () {
      expect(isSftpRoot('/'), isTrue);
      expect(isSftpRoot('//'), isTrue);
      expect(isSftpRoot('/home'), isFalse);
    });
  });
}
