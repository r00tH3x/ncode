import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/ssh_profile.dart';

/// Menyimpan profil SSH/SFTP dan known-hosts di preferensi privat aplikasi.
///
/// Kata sandi dan kunci privat ikut tersimpan di SharedPreferences aplikasi
/// (bukan file proyek dan bukan world-readable), tetapi belum memakai Android
/// Keystore. Jangan pakai untuk kunci produksi yang sangat sensitif.
class SshService extends ChangeNotifier {
  static const String _profilesKey = 'ssh_profiles_v1';
  static const String _knownHostsKey = 'ssh_known_hosts_v1';

  SharedPreferences? _prefs;
  List<SshProfile> _profiles = <SshProfile>[];
  Map<String, String> _knownHosts = <String, String>{};
  bool _loaded = false;

  List<SshProfile> get profiles => List<SshProfile>.unmodifiable(_profiles);

  bool get isLoaded => _loaded;

  /// Profil terurut dari yang terakhir dipakai.
  List<SshProfile> get sortedProfiles {
    final sorted = List<SshProfile>.of(_profiles);
    sorted.sort((a, b) {
      final byUsed = b.lastUsed.compareTo(a.lastUsed);
      if (byUsed != 0) {
        return byUsed;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return sorted;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    _profiles = decodeSshProfiles(prefs.getString(_profilesKey));
    _knownHosts = decodeSshKnownHosts(prefs.getString(_knownHostsKey));
    _loaded = true;
    notifyListeners();
  }

  SshProfile? profileById(String id) {
    for (final profile in _profiles) {
      if (profile.id == id) {
        return profile;
      }
    }
    return null;
  }

  Future<void> saveProfile(SshProfile profile) async {
    final next = List<SshProfile>.of(_profiles);
    final index = next.indexWhere((item) => item.id == profile.id);
    if (index >= 0) {
      next[index] = profile;
    } else {
      next.add(profile);
    }
    _profiles = next;
    notifyListeners();
    await _persistProfiles();
  }

  Future<void> removeProfile(String id) async {
    final next = _profiles.where((profile) => profile.id != id).toList();
    if (next.length == _profiles.length) {
      return;
    }
    _profiles = next;
    notifyListeners();
    await _persistProfiles();
  }

  /// Menandai profil baru saja dipakai.
  Future<void> touchProfile(String id) async {
    final profile = profileById(id);
    if (profile == null) {
      return;
    }
    await saveProfile(
      profile.copyWith(lastUsed: DateTime.now().microsecondsSinceEpoch),
    );
  }

  String? fingerprintFor(String host, int port) {
    return _knownHosts[sshKnownHostKey(host, port)];
  }

  /// Salinan known-hosts (`host:port` → fingerprint) untuk diteruskan ke
  /// operasi Git SSH yang berjalan di isolate.
  Map<String, String> get knownHosts =>
      Map<String, String>.unmodifiable(_knownHosts);

  Future<void> rememberHostKey(
    String host,
    int port,
    String fingerprint,
  ) async {
    _knownHosts[sshKnownHostKey(host, port)] = fingerprint;
    notifyListeners();
    await _persistKnownHosts();
  }

  Future<void> forgetHostKey(String host, int port) async {
    final removed = _knownHosts.remove(sshKnownHostKey(host, port));
    if (removed == null) {
      return;
    }
    notifyListeners();
    await _persistKnownHosts();
  }

  Future<void> _persistProfiles() async {
    final prefs = _prefs;
    if (prefs != null) {
      await prefs.setString(_profilesKey, encodeSshProfiles(_profiles));
    }
  }

  Future<void> _persistKnownHosts() async {
    final prefs = _prefs;
    if (prefs != null) {
      await prefs.setString(_knownHostsKey, encodeSshKnownHosts(_knownHosts));
    }
  }
}
