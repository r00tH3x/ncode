import 'dart:convert';
import 'dart:typed_data';

/// Kesalahan yang aman ditampilkan ke pengguna (tidak pernah memuat token).
///
/// [message] adalah kunci teks Indonesia yang juga punya terjemahan Inggris;
/// [args] diisi ke placeholder `{nama}` oleh UI lewat `context.tr`.
class GitRemoteException implements Exception {
  const GitRemoteException(this.message, [this.args]);

  final String message;
  final Map<String, Object?>? args;

  @override
  String toString() {
    var text = message;
    final values = args;
    if (values != null) {
      values.forEach((key, value) {
        text = text.replaceAll('{$key}', '$value');
      });
    }
    return text;
  }
}

/// Balasan server Git tidak sesuai protokol.
class GitProtocolException extends GitRemoteException {
  const GitProtocolException(super.message, [super.args]);
}

/// Push ditolak karena remote tidak bisa di-fast-forward.
class GitPushRejected extends GitRemoteException {
  const GitPushRejected(super.message, [super.args]);
}

/// Push ditolak karena branch remote sudah punya commit yang tidak ada di
/// branch lokal. UI menawarkan push paksa untuk kasus ini.
class GitNonFastForward extends GitRemoteException {
  const GitNonFastForward(super.message, [super.args]);
}

/// Kredensial remote. Token dan ID profil SSH hanya disimpan di penyimpanan
/// aplikasi.
class GitRemoteCredentials {
  const GitRemoteCredentials({
    this.username = '',
    this.token = '',
    this.sshProfileId = '',
  });

  final String username;
  final String token;

  /// Profil SSH yang dipakai untuk remote `ssh://` / `user@host:path`.
  final String sshProfileId;

  bool get hasToken => token.trim().isNotEmpty;

  String get effectiveUsername {
    final clean = username.trim();
    return clean.isEmpty ? 'x-access-token' : clean;
  }

  /// Header HTTP Basic, atau `null` kalau tidak memakai token.
  String? get authorizationHeader {
    if (!hasToken) {
      return null;
    }
    final encoded = base64Encode(
      utf8.encode('$effectiveUsername:${token.trim()}'),
    );
    return 'Basic $encoded';
  }
}

const String kZeroGitHash = '0000000000000000000000000000000000000000';

/// Satu pkt-line Git.
///
/// [kind]: 0 = flush, 1 = delimiter, 2 = response-end, 3 = data.
class PktLine {
  const PktLine._(this.kind, this.data);

  const PktLine.flush() : this._(0, null);
  const PktLine.delimiter() : this._(1, null);
  const PktLine.responseEnd() : this._(2, null);
  const PktLine.data(List<int> data) : this._(3, data);

  final int kind;
  final List<int>? data;

  bool get isFlush => kind == 0;
  bool get isDelimiter => kind == 1;
  bool get isResponseEnd => kind == 2;
  bool get isData => kind == 3;

  String get text => utf8.decode(data!, allowMalformed: true);
}

final Uint8List _kFlushBytes = Uint8List.fromList(
  ascii.encode('0000'),
);

/// Mengkodekan payload menjadi pkt-line (4 digit hex panjang + payload).
Uint8List encodePktLine(List<int> payload) {
  final length = payload.length + 4;
  if (length > 0xffff) {
    throw ArgumentError.value(payload.length, 'payload', 'terlalu besar');
  }
  final header = ascii.encode(length.toRadixString(16).padLeft(4, '0'));
  final output = Uint8List(4 + payload.length)
    ..setRange(0, 4, header)
    ..setRange(4, 4 + payload.length, payload);
  return output;
}

Uint8List encodePktLineText(String text) => encodePktLine(utf8.encode(text));

/// Membaca pkt-line dari buffer byte, termasuk data pack mentah setelahnya.
class PktLineReader {
  PktLineReader(this.bytes, [this.offset = 0]);

  final Uint8List bytes;
  int offset;

  bool get isDone => offset >= bytes.length;

  PktLine? next() {
    if (offset >= bytes.length) {
      return null;
    }
    if (offset + 4 > bytes.length) {
      throw const GitProtocolException('Balasan Git tidak valid: {detail}', {
        'detail': 'panjang pkt-line terpotong',
      });
    }
    var length = 0;
    for (var i = 0; i < 4; i++) {
      final byte = bytes[offset + i];
      final digit = byte >= 0x30 && byte <= 0x39
          ? byte - 0x30
          : byte >= 0x61 && byte <= 0x66
              ? byte - 0x61 + 10
              : byte >= 0x41 && byte <= 0x46
                  ? byte - 0x41 + 10
                  : -1;
      if (digit < 0) {
        throw const GitProtocolException('Balasan Git tidak valid: {detail}', {
          'detail': 'panjang pkt-line bukan hex',
        });
      }
      length = (length << 4) | digit;
    }
    if (length == 0) {
      offset += 4;
      return const PktLine.flush();
    }
    if (length == 1) {
      offset += 4;
      return const PktLine.delimiter();
    }
    if (length == 2) {
      offset += 4;
      return const PktLine.responseEnd();
    }
    if (length < 4 || offset + length > bytes.length) {
      throw const GitProtocolException('Balasan Git tidak valid: {detail}', {
        'detail': 'panjang pkt-line di luar buffer',
      });
    }
    final data = Uint8List.sublistView(bytes, offset + 4, offset + length);
    offset += length;
    return PktLine.data(data);
  }
}

/// Iklan ref dari `GET <remote>/info/refs?service=git-...`.
class GitRefAdvertisement {
  const GitRefAdvertisement({
    required this.refs,
    required this.capabilities,
    this.headTarget,
  });

  /// Semua ref (termasuk `HEAD`, branch, dan tag) yang punya hash valid.
  final Map<String, String> refs;
  final Set<String> capabilities;

  /// Target symref `HEAD`, mis. `refs/heads/main`.
  final String? headTarget;

  /// Hanya branch remote: nama branch → hash commit.
  Map<String, String> get branches {
    final result = <String, String>{};
    for (final entry in refs.entries) {
      if (entry.key.startsWith('refs/heads/')) {
        result[entry.key.substring('refs/heads/'.length)] = entry.value;
      }
    }
    return result;
  }

  /// Tag remote: nama tag → hash objek tag (atau commit untuk tag ringan).
  Map<String, String> get tags {
    final result = <String, String>{};
    for (final entry in refs.entries) {
      if (entry.key.startsWith('refs/tags/') && !entry.key.endsWith('^{}')) {
        result[entry.key.substring('refs/tags/'.length)] = entry.value;
      }
    }
    return result;
  }

  bool get isEmpty => branches.isEmpty;
}

/// Membaca iklan ref dari server smart HTTP (protokol v0).
GitRefAdvertisement parseAdvertisement(
  Uint8List bytes, {
  String? expectedService,
}) {
  if (bytes.isEmpty) {
    throw const GitProtocolException('Balasan remote kosong', null);
  }
  final reader = PktLineReader(bytes);
  var packet = reader.next();
  if (packet != null && packet.isData) {
    final text = packet.text;
    if (text.startsWith('# service=')) {
      final service = text.substring('# service='.length).trim();
      if (expectedService != null && service != expectedService) {
        throw GitProtocolException('Layanan remote tidak sesuai: {detail}', {
          'detail': service,
        });
      }
      final flush = reader.next();
      if (flush == null || !flush.isFlush) {
        throw const GitProtocolException('Balasan Git tidak valid: {detail}', {
          'detail': 'header layanan tidak diikuti flush',
        });
      }
      packet = reader.next();
    }
  }

  final refs = <String, String>{};
  final capabilities = <String>{};
  String? headTarget;
  var firstRefLine = true;

  while (packet != null) {
    if (packet.isFlush) {
      break;
    }
    if (!packet.isData) {
      packet = reader.next();
      continue;
    }
    var text = packet.text;
    if (text.endsWith('\n')) {
      text = text.substring(0, text.length - 1);
    }
    if (text.startsWith('ERR ')) {
      throw GitProtocolException('Remote mengembalikan kesalahan: {detail}', {
        'detail': text.substring(4),
      });
    }
    final nul = text.indexOf('\u0000');
    final refPart = nul >= 0 ? text.substring(0, nul) : text;
    if (nul >= 0 && firstRefLine) {
      for (final raw in text.substring(nul + 1).split(' ')) {
        final capability = raw.trim();
        if (capability.isEmpty) {
          continue;
        }
        capabilities.add(capability);
        if (capability.startsWith('symref=')) {
          final value = capability.substring('symref='.length);
          final colon = value.indexOf(':');
          if (colon > 0 && value.substring(0, colon) == 'HEAD') {
            headTarget = value.substring(colon + 1);
          }
        }
      }
    }
    firstRefLine = false;
    final parts = refPart.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2 &&
        RegExp(r'^[0-9a-f]{40}$').hasMatch(parts[0]) &&
        parts[0] != kZeroGitHash) {
      refs[parts[1]] = parts[0];
    }
    packet = reader.next();
  }

  return GitRefAdvertisement(
    refs: refs,
    capabilities: capabilities,
    headTarget: headTarget,
  );
}

final RegExp _objectHashPattern = RegExp(r'^[0-9a-f]{40}$');

bool _isObjectHash(String value) => _objectHashPattern.hasMatch(value);

/// Request `git-upload-pack` yang siap dikirim lewat POST.
class GitUploadPackRequest {
  const GitUploadPackRequest({required this.body, required this.sideband});

  final Uint8List body;
  final bool sideband;
}

/// Menyusun request fetch: `want` + (`shallow`/`deepen`) + flush + `have` +
/// `done`.
///
/// [shallow] berisi batas commit yang sudah dimiliki klien (isi `.git/shallow`)
/// dan [depth] meminta riwayat sedalam itu dari server. Sengaja tidak meminta
/// `thin-pack`: pack hasilnya mandiri dan lebih aman dibaca, meskipun decode
/// tetap mendukung thin pack.
GitUploadPackRequest buildUploadPackRequest({
  required List<String> wants,
  required List<String> haves,
  required Set<String> remoteCapabilities,
  List<String> shallow = const <String>[],
  int? depth,
}) {
  if (wants.isEmpty) {
    throw ArgumentError('wants tidak boleh kosong');
  }
  final capabilities = <String>[];
  if (remoteCapabilities.contains('side-band-64k')) {
    capabilities.add('side-band-64k');
  } else if (remoteCapabilities.contains('side-band')) {
    capabilities.add('side-band');
  }
  if (remoteCapabilities.contains('ofs-delta')) {
    capabilities.add('ofs-delta');
  }
  if (remoteCapabilities.contains('no-progress')) {
    capabilities.add('no-progress');
  }
  final builder = BytesBuilder(copy: false);
  for (var index = 0; index < wants.length; index++) {
    final suffix = index == 0 && capabilities.isNotEmpty
        ? ' ${capabilities.join(' ')}'
        : '';
    builder.add(encodePktLineText('want ${wants[index]}$suffix\n'));
  }
  for (final hash in shallow) {
    if (_isObjectHash(hash)) {
      builder.add(encodePktLineText('shallow $hash\n'));
    }
  }
  if (depth != null) {
    if (depth <= 0) {
      throw ArgumentError.value(depth, 'depth', 'harus lebih dari 0');
    }
    builder.add(encodePktLineText('deepen $depth\n'));
  }
  builder.add(_kFlushBytes);
  for (final have in haves) {
    builder.add(encodePktLineText('have $have\n'));
  }
  builder.add(encodePktLineText('done\n'));
  return GitUploadPackRequest(
    body: builder.takeBytes(),
    sideband:
        capabilities.any((capability) => capability.startsWith('side-band')),
  );
}

/// Hasil `git-upload-pack`: isi pack dan pesan progres (kalau ada).
class GitUploadPackResponse {
  const GitUploadPackResponse({
    required this.pack,
    required this.progress,
    required this.acknowledgements,
    this.shallow = const <String>[],
    this.unshallow = const <String>[],
  });

  final Uint8List pack;
  final String progress;
  final List<String> acknowledgements;

  /// Batas commit baru yang harus dicatat di `.git/shallow`.
  final List<String> shallow;

  /// Batas commit lama yang sudah tidak dangkal lagi.
  final List<String> unshallow;
}

/// Membaca balasan upload-pack: baris ACK/NAK lalu pack (langsung atau
/// lewat sideband channel 1).
GitUploadPackResponse parseUploadPackResponse(
  Uint8List bytes, {
  required bool sideband,
}) {
  final reader = PktLineReader(bytes);
  final acknowledgements = <String>[];
  final shallow = <String>[];
  final unshallow = <String>[];
  while (true) {
    final packet = reader.next();
    if (packet == null) {
      throw const GitProtocolException('Balasan remote kosong', null);
    }
    if (!packet.isData) {
      continue;
    }
    final raw = packet.text;
    final line = raw.endsWith('\n') ? raw.substring(0, raw.length - 1) : raw;
    if (line.startsWith('ERR ')) {
      throw GitRemoteException('Remote menolak permintaan: {reason}', {
        'reason': line.substring(4),
      });
    }
    if (line.startsWith('shallow ')) {
      final hash = line.substring('shallow '.length).trim();
      if (_isObjectHash(hash) && !shallow.contains(hash)) {
        shallow.add(hash);
      }
      continue;
    }
    if (line.startsWith('unshallow ')) {
      final hash = line.substring('unshallow '.length).trim();
      if (_isObjectHash(hash) && !unshallow.contains(hash)) {
        unshallow.add(hash);
      }
      continue;
    }
    if (line == 'NAK' || line.startsWith('ACK ')) {
      acknowledgements.add(line);
      break;
    }
    final preview = line.length > 80 ? line.substring(0, 80) : line;
    throw GitProtocolException('Balasan remote tidak dikenal: {detail}', {
      'detail': preview,
    });
  }

  final progress = StringBuffer();
  if (!sideband) {
    return GitUploadPackResponse(
      pack: Uint8List.sublistView(bytes, reader.offset),
      progress: '',
      acknowledgements: acknowledgements,
      shallow: shallow,
      unshallow: unshallow,
    );
  }

  final packBuilder = BytesBuilder(copy: false);
  while (true) {
    final packet = reader.next();
    if (packet == null) {
      break;
    }
    if (packet.isFlush) {
      break;
    }
    if (!packet.isData) {
      continue;
    }
    final data = packet.data!;
    if (data.isEmpty) {
      continue;
    }
    final channel = data[0];
    final payload = data.length > 1 ? data.sublist(1) : const <int>[];
    if (channel == 1) {
      packBuilder.add(payload);
    } else if (channel == 2) {
      progress.write(utf8.decode(payload, allowMalformed: true));
    } else if (channel == 3) {
      final message = utf8.decode(payload, allowMalformed: true).trim();
      throw GitRemoteException('Remote mengirim kesalahan: {reason}', {
        'reason': message,
      });
    } else {
      throw GitProtocolException('Paket sideband tidak dikenal: {detail}', {
        'detail': '$channel',
      });
    }
  }
  return GitUploadPackResponse(
    pack: packBuilder.takeBytes(),
    progress: progress.toString(),
    acknowledgements: acknowledgements,
    shallow: shallow,
    unshallow: unshallow,
  );
}

/// Menyusun request push: satu perintah ref, flush, lalu packfile mentah.
Uint8List buildReceivePackRequest({
  required String oldHash,
  required String newHash,
  required String ref,
  required List<String> capabilities,
  required Uint8List pack,
}) {
  final cleanCaps = capabilities.where((cap) => cap.trim().isNotEmpty).toList();
  final command = BytesBuilder(copy: false)
    ..add(utf8.encode('$oldHash $newHash $ref'));
  if (cleanCaps.isNotEmpty) {
    command.addByte(0);
    command.add(utf8.encode(cleanCaps.join(' ')));
  }
  command.addByte(0x0a);
  final builder = BytesBuilder(copy: false)
    ..add(encodePktLine(command.takeBytes()))
    ..add(_kFlushBytes)
    ..add(pack);
  return builder.takeBytes();
}

/// Membaca laporan `report-status` dari `git-receive-pack`.
///
/// Balasan kosong dianggap sukses (server yang tidak mengiklankan
/// `report-status`).
void parseReceivePackReport(Uint8List bytes, {required String ref}) {
  if (bytes.isEmpty) {
    return;
  }
  final reader = PktLineReader(bytes);
  var unpackOk = false;
  var refOk = false;
  while (true) {
    final packet = reader.next();
    if (packet == null) {
      break;
    }
    if (packet.isFlush) {
      break;
    }
    if (!packet.isData) {
      continue;
    }
    var line = packet.text;
    if (line.endsWith('\n')) {
      line = line.substring(0, line.length - 1);
    }
    if (line.endsWith('\r')) {
      line = line.substring(0, line.length - 1);
    }
    if (line.isEmpty) {
      continue;
    }
    if (line.startsWith('ERR ')) {
      throw GitPushRejected('Remote menolak push: {reason}', {
        'reason': line.substring(4),
      });
    }
    if (line.startsWith('unpack ')) {
      final status = line.substring('unpack '.length).trim();
      if (status != 'ok') {
        throw GitPushRejected('Remote gagal membuka pack: {reason}', {
          'reason': status,
        });
      }
      unpackOk = true;
      continue;
    }
    if (line.startsWith('ng ')) {
      final rest = line.substring(3);
      final space = rest.indexOf(' ');
      final ngRef = space < 0 ? rest : rest.substring(0, space);
      final reason = space < 0 ? '' : rest.substring(space + 1);
      throw GitPushRejected('Remote menolak update {ref}: {reason}', {
        'ref': ngRef,
        'reason': reason,
      });
    }
    if (line.startsWith('ok ')) {
      final okRef = line.substring(3);
      if (okRef == ref) {
        refOk = true;
      }
      continue;
    }
    // Baris option/atribut report-status-v2 atau progres diabaikan.
  }
  if (!unpackOk && !refOk) {
    throw GitProtocolException('Remote tidak mengonfirmasi update {ref}', {
      'ref': ref,
    });
  }
  if (!refOk) {
    throw GitProtocolException('Remote tidak mengonfirmasi update {ref}', {
      'ref': ref,
    });
  }
}

/// Memvalidasi dan menormalkan URL remote HTTP(S).
///
/// - Hanya `http`/`https`, tanpa username/token di URL.
/// - Spasi di ujung dibuang, garis miring di ujung dihapus.
/// - Akhiran `.git` ditambahkan kalau belum ada supaya URL web GitHub/GitLab
///   bisa langsung dipakai.
/// - Query dan fragment dibuang.
final RegExp _scpLikePattern = RegExp(
  r'^(?:([^@\s/:]+)@)?([^:\s/]+):(.+)$',
);

final RegExp _windowsDrivePattern = RegExp(r'^[A-Za-z]:[\\/]');

String? _scpLikeUser(String input) =>
    _scpLikePattern.firstMatch(input)?.group(1);

String? _scpLikeHost(String input) =>
    _scpLikePattern.firstMatch(input)?.group(2);

String? _scpLikePath(String input) =>
    _scpLikePattern.firstMatch(input)?.group(3);

bool _looksLikeScpRemote(String input) {
  if (input.contains('://') ||
      input.startsWith('/') ||
      input.startsWith('.') ||
      _windowsDrivePattern.hasMatch(input)) {
    return false;
  }
  return _scpLikePattern.hasMatch(input);
}

/// Lokasi remote Git lewat SSH yang sudah dipisah menjadi bagian-bagian.
class GitSshLocation {
  const GitSshLocation({
    required this.host,
    required this.port,
    required this.username,
    required this.path,
    required this.relative,
  });

  final String host;
  final int port;

  /// Kosong berarti pakai username dari profil SSH.
  final String username;

  /// Path repositori di server. Kalau [relative] `true` (gaya SCP
  /// `git@host:repo.git`), path relatif terhadap home pengguna SSH.
  final String path;
  final bool relative;
}

/// Apakah [input] tampak seperti remote SSH (`ssh://...` atau `user@host:path`).
bool isGitSshRemote(String input) {
  final trimmed = input.trim();
  if (trimmed.toLowerCase().startsWith('ssh://')) {
    return true;
  }
  return _looksLikeScpRemote(trimmed);
}

void _validateRemotePath(String path) {
  if (path.contains('\u0000') || path.contains('\n') || path.contains('\r')) {
    throw const GitRemoteException('URL remote memuat karakter tidak valid.');
  }
}

String _addGitSuffix(String path) {
  var clean = path;
  while (clean.length > 1 && clean.endsWith('/')) {
    clean = clean.substring(0, clean.length - 1);
  }
  if (clean.isEmpty || clean == '/') {
    throw const GitRemoteException(
      'URL remote belum memuat nama repositori.',
    );
  }
  _validateRemotePath(clean);
  if (!clean.endsWith('.git')) {
    clean = '$clean.git';
  }
  return clean;
}

String normalizeGitRemoteUrl(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) {
    throw const GitRemoteException('URL remote tidak boleh kosong');
  }

  if (_looksLikeScpRemote(trimmed)) {
    final user = _scpLikeUser(trimmed) ?? '';
    final host = _scpLikeHost(trimmed)!;
    if (host.startsWith('-') || host.contains(' ')) {
      throw const GitRemoteException('Host remote tidak valid.');
    }
    final path = _addGitSuffix(_scpLikePath(trimmed)!);
    return user.isEmpty ? '$host:$path' : '$user@$host:$path';
  }

  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.host.isEmpty) {
    throw const GitRemoteException(
      'URL remote harus diawali https://, ssh://, atau user@host:path',
    );
  }
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'http' || scheme == 'https') {
    if (uri.userInfo.isNotEmpty) {
      throw const GitRemoteException(
        'Jangan menaruh username atau token di URL. Gunakan kolom token.',
      );
    }
    final path = _addGitSuffix(uri.path);
    final normalized = Uri(
      scheme: scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    );
    return normalized.toString();
  }
  if (scheme == 'ssh') {
    if (uri.userInfo.contains(':')) {
      throw const GitRemoteException(
        'Jangan menaruh kata sandi di URL SSH. Gunakan profil SSH.',
      );
    }
    final path = _addGitSuffix(uri.path);
    final normalized = Uri(
      scheme: 'ssh',
      userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    );
    return normalized.toString();
  }
  throw const GitRemoteException(
    'URL remote harus diawali https://, ssh://, atau user@host:path',
  );
}

/// Mengurai remote SSH yang sudah dinormalkan menjadi host/port/user/path.
GitSshLocation parseGitSshLocation(String input) {
  final trimmed = input.trim();
  if (_looksLikeScpRemote(trimmed)) {
    final user = _scpLikeUser(trimmed) ?? '';
    final host = _scpLikeHost(trimmed)!;
    var path = _scpLikePath(trimmed)!;
    while (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path.startsWith('~/')) {
      path = path.substring(2);
    }
    if (path.isEmpty || host.isEmpty) {
      throw const GitRemoteException('URL remote SSH tidak lengkap.');
    }
    _validateRemotePath(path);
    return GitSshLocation(
      host: host,
      port: 22,
      username: user,
      path: path,
      relative: true,
    );
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.host.isEmpty || uri.scheme.toLowerCase() != 'ssh') {
    throw const GitRemoteException('URL remote bukan alamat SSH.');
  }
  if (uri.userInfo.contains(':')) {
    throw const GitRemoteException(
      'Jangan menaruh kata sandi di URL SSH. Gunakan profil SSH.',
    );
  }
  final path = uri.path;
  if (path.isEmpty || path == '/') {
    throw const GitRemoteException(
      'URL remote belum memuat nama repositori.',
    );
  }
  _validateRemotePath(path);
  return GitSshLocation(
    host: uri.host,
    port: uri.hasPort ? uri.port : 22,
    username: uri.userInfo,
    path: path,
    relative: false,
  );
}

/// Mengutip satu argumen shell dengan aman untuk perintah SSH.
String shellQuoteGitArgument(String value) {
  return "'${value.replaceAll("'", "'\\''")}'";
}

/// Nama proyek bawaan dari URL remote, mis. `.../repo.git` → `repo`.
String repoNameFromUrl(String input) {
  final trimmed = input.trim();
  try {
    if (isGitSshRemote(trimmed)) {
      final location = parseGitSshLocation(trimmed);
      final segments = location.path
          .split('/')
          .where((segment) => segment.trim().isNotEmpty)
          .toList();
      if (segments.isNotEmpty) {
        var name = segments.last.trim();
        if (name.endsWith('.git')) {
          name = name.substring(0, name.length - 4);
        }
        if (name.isNotEmpty && name != '~') {
          return name;
        }
      }
      return 'repo';
    }
    final uri = Uri.parse(trimmed);
    if (uri.host.isEmpty || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      return 'repo';
    }
    final segments =
        uri.pathSegments.where((segment) => segment.trim().isNotEmpty).toList();
    if (segments.isNotEmpty) {
      var name = segments.last.trim();
      if (name.endsWith('.git')) {
        name = name.substring(0, name.length - 4);
      }
      if (name.isNotEmpty) {
        return name;
      }
    }
  } catch (_) {
    // Pakai nama cadangan.
  }
  return 'repo';
}
