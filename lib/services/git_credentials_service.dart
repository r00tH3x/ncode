import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/git_remote.dart';

/// Menyimpan username/token remote Git di penyimpanan aplikasi.
///
/// Data dikelompokkan per host (termasuk port) dan tidak pernah ditulis ke
/// `.git/config`, file proyek, atau URL remote.
class GitCredentialsService {
  const GitCredentialsService._();

  static const String _key = 'git_credentials_v1';

  /// Kunci host/port dari URL remote, mis. `github.com` atau `git.local:8443`.
  static String hostKey(String url) {
    final trimmed = url.trim();
    if (isGitSshRemote(trimmed)) {
      try {
        final location = parseGitSshLocation(trimmed);
        final host = location.host.toLowerCase();
        return location.port == 22 ? host : '$host:${location.port}';
      } on GitRemoteException {
        // Pakai cadangan di bawah.
      }
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      return trimmed.toLowerCase();
    }
    final host = uri.host.toLowerCase();
    return uri.hasPort ? '$host:${uri.port}' : host;
  }

  /// Kredensial tersimpan untuk host URL [url], atau kosong.
  static Future<GitRemoteCredentials> loadForUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final entries = _decode(prefs.getString(_key));
    final entry = entries[hostKey(url)];
    if (entry == null) {
      return const GitRemoteCredentials();
    }
    return GitRemoteCredentials(
      username: entry['username'] ?? '',
      token: entry['token'] ?? '',
      sshProfileId: entry['sshProfileId'] ?? '',
    );
  }

  /// Menyimpan kredensial untuk host [url]. Isian kosong menghapus entri.
  static Future<void> saveForUrl(
    String url, {
    required String username,
    required String token,
    String sshProfileId = '',
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final entries = _decode(prefs.getString(_key));
    final key = hostKey(url);
    final cleanUser = username.trim();
    final cleanToken = token.trim();
    final cleanSsh = sshProfileId.trim();
    if (cleanUser.isEmpty && cleanToken.isEmpty && cleanSsh.isEmpty) {
      entries.remove(key);
    } else {
      entries[key] = <String, String>{
        'username': cleanUser,
        'token': cleanToken,
        'sshProfileId': cleanSsh,
      };
    }
    await prefs.setString(_key, jsonEncode(entries));
  }

  /// Menghapus token/username tersimpan untuk host [url].
  static Future<void> clearForUrl(String url) {
    return saveForUrl(url, username: '', token: '');
  }

  static Map<String, Map<String, String>> _decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return <String, Map<String, String>>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return <String, Map<String, String>>{};
      }
      final result = <String, Map<String, String>>{};
      decoded.forEach((key, value) {
        if (key is String && value is Map) {
          result[key] = <String, String>{
            'username': '${value['username'] ?? ''}',
            'token': '${value['token'] ?? ''}',
            'sshProfileId': '${value['sshProfileId'] ?? ''}',
          };
        }
      });
      return result;
    } catch (_) {
      return <String, Map<String, String>>{};
    }
  }
}
