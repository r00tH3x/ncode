import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/remote_storage.dart';

/// Menyimpan profil FTP/FTPS/WebDAV di preferensi privat aplikasi.
///
/// Kata sandi ikut tersimpan di SharedPreferences bila pengguna memilih
/// "Simpan kata sandi di perangkat". Data tidak ditulis ke folder proyek dan
/// belum memakai Android Keystore, jadi jangan simpan kredensial produksi yang
/// sangat sensitif.
class RemoteStorageService extends ChangeNotifier {
  static const String _profilesKey = 'remote_storage_profiles_v1';

  SharedPreferences? _prefs;
  List<RemoteStorageProfile> _profiles = <RemoteStorageProfile>[];
  bool _loaded = false;

  List<RemoteStorageProfile> get profiles =>
      List<RemoteStorageProfile>.unmodifiable(_profiles);

  bool get isLoaded => _loaded;

  List<RemoteStorageProfile> get sortedProfiles {
    final sorted = List<RemoteStorageProfile>.of(_profiles);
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
    _profiles = decodeRemoteStorageProfiles(prefs.getString(_profilesKey));
    _loaded = true;
    notifyListeners();
  }

  RemoteStorageProfile? profileById(String id) {
    for (final profile in _profiles) {
      if (profile.id == id) {
        return profile;
      }
    }
    return null;
  }

  Future<void> saveProfile(RemoteStorageProfile profile) async {
    final next = List<RemoteStorageProfile>.of(_profiles);
    final index = next.indexWhere((item) => item.id == profile.id);
    if (index >= 0) {
      next[index] = profile;
    } else {
      next.add(profile);
    }
    _profiles = next;
    notifyListeners();
    await _persist();
  }

  Future<void> removeProfile(String id) async {
    final next = _profiles.where((profile) => profile.id != id).toList();
    if (next.length == _profiles.length) {
      return;
    }
    _profiles = next;
    notifyListeners();
    await _persist();
  }

  Future<void> touchProfile(String id) async {
    final profile = profileById(id);
    if (profile == null) {
      return;
    }
    await saveProfile(
      profile.copyWith(lastUsed: DateTime.now().microsecondsSinceEpoch),
    );
  }

  Future<void> _persist() async {
    final prefs = _prefs;
    if (prefs != null) {
      await prefs.setString(
          _profilesKey, encodeRemoteStorageProfiles(_profiles));
    }
  }
}
