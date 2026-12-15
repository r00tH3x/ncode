import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show Inflate, InputStream;
import 'package:crypto/crypto.dart';

import 'git_remote_protocol.dart';

/// Satu objek Git mentah: tipe (`commit`, `tree`, `blob`, `tag`) dan isinya.
class GitRawObject {
  GitRawObject({
    required this.type,
    required this.data,
    String? hash,
  }) : hash = hash ?? gitObjectHash(type, data);

  final String type;
  final Uint8List data;

  /// SHA-1 objek Git, yaitu SHA-1 dari `"<tipe> <ukuran>\0<isi>"`.
  final String hash;
}

/// SHA-1 objek Git untuk [type] dan [data].
String gitObjectHash(String type, List<int> data) {
  final builder = BytesBuilder(copy: false)
    ..add(utf8.encode('$type ${data.length}\x00'))
    ..add(data);
  return sha1.convert(builder.takeBytes()).toString();
}

const Map<String, int> _kPackTypeCodes = <String, int>{
  'commit': 1,
  'tree': 2,
  'blob': 3,
  'tag': 4,
};

const Map<int, String> _kPackTypeNames = <int, String>{
  1: 'commit',
  2: 'tree',
  3: 'blob',
  4: 'tag',
};

/// Batas ukuran satu objek agar pack rusak/berbahaya tidak menghabiskan RAM.
const int kMaxGitObjectBytes = 256 * 1024 * 1024;

/// Mengubah packfile menjadi daftar objek Git beserta hash-nya.
///
/// Mendukung objek biasa, `OFS_DELTA`, `REF_DELTA`, dan *thin pack*: kalau
/// basis delta tidak ada di dalam pack, [readLocalObject] dipanggil untuk
/// mencari objek di repositori lokal. Checksum SHA-1 pack selalu diverifikasi.
Future<List<GitRawObject>> decodePackfile(
  Uint8List bytes, {
  Future<GitRawObject?> Function(String hash)? readLocalObject,
  int maxObjectBytes = kMaxGitObjectBytes,
}) async {
  if (bytes.length < 32) {
    throw const GitRemoteException('Data pack Git rusak: {detail}', {
      'detail': 'terlalu pendek',
    });
  }
  if (ascii.decode(bytes.sublist(0, 4), allowInvalid: true) != 'PACK') {
    throw const GitRemoteException('Data pack Git rusak: {detail}', {
      'detail': 'header PACK tidak ditemukan',
    });
  }
  final header = ByteData.sublistView(bytes);
  final version = header.getUint32(4);
  if (version != 2 && version != 3) {
    throw GitRemoteException('Data pack Git rusak: {detail}', {
      'detail': 'versi pack $version tidak didukung',
    });
  }
  final count = header.getUint32(8);
  final payloadEnd = bytes.length - 20;
  final actualChecksum =
      sha1.convert(Uint8List.sublistView(bytes, 0, payloadEnd));
  final expectedChecksum = bytes.sublist(payloadEnd);
  for (var i = 0; i < 20; i++) {
    if (actualChecksum.bytes[i] != expectedChecksum[i]) {
      throw const GitRemoteException('Data pack Git rusak: {detail}', {
        'detail': 'checksum SHA-1 tidak cocok',
      });
    }
  }

  final entries = <_RawPackEntry>[];
  final indexByOffset = <int, int>{};
  var offset = 12;

  int readByte(String what) {
    if (offset >= payloadEnd) {
      throw GitRemoteException('Data pack Git rusak: {detail}', {
        'detail': '$what terpotong',
      });
    }
    return bytes[offset++];
  }

  for (var index = 0; index < count; index++) {
    final entryOffset = offset;
    var byte = readByte('header objek');
    final typeCode = (byte >> 4) & 0x07;
    var size = byte & 0x0f;
    var shift = 4;
    while ((byte & 0x80) != 0) {
      byte = readByte('ukuran objek');
      if (shift > 56) {
        throw const GitRemoteException('Data pack Git rusak: {detail}', {
          'detail': 'ukuran objek terlalu besar',
        });
      }
      size |= (byte & 0x7f) << shift;
      shift += 7;
    }
    if (size < 0 || size > maxObjectBytes) {
      throw GitRemoteException('Data pack Git rusak: {detail}', {
        'detail': 'ukuran objek $size melebihi batas',
      });
    }

    if (typeCode == 6) {
      // OFS_DELTA: jarak mundur ke objek dasar di dalam pack yang sama.
      var c = readByte('offset delta');
      var distance = c & 0x7f;
      while ((c & 0x80) != 0) {
        c = readByte('offset delta');
        distance = ((distance + 1) << 7) | (c & 0x7f);
        if (distance <= 0 || distance > entryOffset) {
          throw const GitRemoteException('Data pack Git rusak: {detail}', {
            'detail': 'offset delta tidak valid',
          });
        }
      }
      final baseOffset = entryOffset - distance;
      final baseIndex = indexByOffset[baseOffset];
      if (distance <= 0 || baseIndex == null) {
        throw const GitRemoteException('Data pack Git rusak: {detail}', {
          'detail': 'objek dasar OFS_DELTA tidak ditemukan',
        });
      }
      final inflated = _inflateZlibEntry(bytes, offset, size, payloadEnd);
      offset += inflated.consumed;
      entries.add(
        _RawPackEntry(
          offset: entryOffset,
          typeCode: typeCode,
          data: inflated.data,
          baseIndex: baseIndex,
        ),
      );
    } else if (typeCode == 7) {
      // REF_DELTA: basis ditunjuk hash (bisa objek lokal pada thin pack).
      if (offset + 20 > payloadEnd) {
        throw const GitRemoteException('Data pack Git rusak: {detail}', {
          'detail': 'hash REF_DELTA terpotong',
        });
      }
      final baseHash = _hex(bytes.sublist(offset, offset + 20));
      offset += 20;
      final inflated = _inflateZlibEntry(bytes, offset, size, payloadEnd);
      offset += inflated.consumed;
      entries.add(
        _RawPackEntry(
          offset: entryOffset,
          typeCode: typeCode,
          data: inflated.data,
          baseHash: baseHash,
        ),
      );
    } else if (_kPackTypeNames.containsKey(typeCode)) {
      final inflated = _inflateZlibEntry(bytes, offset, size, payloadEnd);
      offset += inflated.consumed;
      entries.add(
        _RawPackEntry(
          offset: entryOffset,
          typeCode: typeCode,
          data: inflated.data,
        ),
      );
    } else {
      throw GitRemoteException('Data pack Git rusak: {detail}', {
        'detail': 'tipe objek $typeCode tidak dikenal',
      });
    }
    indexByOffset[entryOffset] = entries.length - 1;
  }

  if (offset != payloadEnd) {
    throw const GitRemoteException('Data pack Git rusak: {detail}', {
      'detail': 'ada data berlebih setelah objek terakhir',
    });
  }

  final resolvedByIndex = <int, GitRawObject>{};
  final byHash = <String, GitRawObject>{};
  final resolving = <int>{};

  Future<GitRawObject> resolveIndex(int index) async {
    final cached = resolvedByIndex[index];
    if (cached != null) {
      return cached;
    }
    if (!resolving.add(index)) {
      throw const GitRemoteException('Data pack Git rusak: {detail}', {
        'detail': 'delta melingkar',
      });
    }
    try {
      final entry = entries[index];
      GitRawObject object;
      if (entry.typeCode == 6) {
        final base = await resolveIndex(entry.baseIndex!);
        final data = applyGitDelta(base.data, entry.data);
        object = GitRawObject(type: base.type, data: data);
      } else if (entry.typeCode == 7) {
        var base = byHash[entry.baseHash!];
        if (base == null && readLocalObject != null) {
          base = await readLocalObject(entry.baseHash!);
          if (base != null) {
            byHash[base.hash] = base;
          }
        }
        if (base == null) {
          // Beberapa pack menaruh basis REF_DELTA sesudah delta-nya.
          for (var other = 0; other < entries.length; other++) {
            if (resolvedByIndex.containsKey(other) ||
                other == index ||
                resolving.contains(other)) {
              continue;
            }
            await resolveIndex(other);
            base = byHash[entry.baseHash!];
            if (base != null) {
              break;
            }
          }
        }
        if (base == null) {
          throw GitRemoteException(
            'Data pack Git rusak: {detail}',
            {'detail': 'objek dasar ${entry.baseHash} tidak ditemukan'},
          );
        }
        final data = applyGitDelta(base.data, entry.data);
        object = GitRawObject(type: base.type, data: data);
      } else {
        object = GitRawObject(
          type: _kPackTypeNames[entry.typeCode]!,
          data: entry.data,
        );
      }
      resolvedByIndex[index] = object;
      byHash[object.hash] = object;
      return object;
    } finally {
      resolving.remove(index);
    }
  }

  final result = <GitRawObject>[];
  for (var index = 0; index < entries.length; index++) {
    result.add(await resolveIndex(index));
  }
  return result;
}

/// Mengubah objek-objek menjadi packfile versi 2 tanpa delta.
///
/// Pack ini mandiri (tidak thin) sehingga bisa langsung dikirim ke
/// `git-receive-pack` atau dibaca Git biasa.
Uint8List encodePackfile(Iterable<GitRawObject> objects) {
  final list = objects.toList(growable: false);
  final builder = BytesBuilder(copy: false);
  final header = Uint8List(12)
    ..setRange(0, 4, ascii.encode('PACK'))
    ..buffer.asByteData().setUint32(4, 2)
    ..buffer.asByteData().setUint32(8, list.length);
  builder.add(header);
  final deflater = ZLibCodec(level: 6);
  for (final object in list) {
    final typeCode = _kPackTypeCodes[object.type];
    if (typeCode == null) {
      throw GitRemoteException('Tipe objek Git tidak dikenal: {type}', {
        'type': object.type,
      });
    }
    final size = object.data.length;
    var remaining = size >> 4;
    var first = (typeCode << 4) | (size & 0x0f);
    if (remaining > 0) {
      first |= 0x80;
    }
    builder.addByte(first);
    while (remaining > 0) {
      var byte = remaining & 0x7f;
      remaining >>= 7;
      if (remaining > 0) {
        byte |= 0x80;
      }
      builder.addByte(byte);
    }
    builder.add(deflater.encode(object.data));
  }
  final content = builder.takeBytes();
  final checksum = sha1.convert(content).bytes;
  final output = Uint8List(content.length + 20)
    ..setRange(0, content.length, content)
    ..setRange(content.length, content.length + 20, checksum);
  return output;
}

/// Menerapkan instruksi delta Git pada [base].
Uint8List applyGitDelta(Uint8List base, Uint8List delta) {
  var cursor = 0;

  int readSize() {
    var value = 0;
    var shift = 0;
    while (true) {
      if (cursor >= delta.length) {
        throw const GitRemoteException('Objek delta Git rusak: {detail}', {
          'detail': 'ukuran delta terpotong',
        });
      }
      final byte = delta[cursor++];
      value |= (byte & 0x7f) << shift;
      if ((byte & 0x80) == 0) {
        break;
      }
      shift += 7;
      if (shift > 56) {
        throw const GitRemoteException('Objek delta Git rusak: {detail}', {
          'detail': 'ukuran delta terlalu besar',
        });
      }
    }
    return value;
  }

  final baseSize = readSize();
  if (baseSize != base.length) {
    throw GitRemoteException('Objek delta Git rusak: {detail}', {
      'detail': 'ukuran basis $baseSize tidak cocok dengan ${base.length}',
    });
  }
  final resultSize = readSize();
  if (resultSize < 0 || resultSize > kMaxGitObjectBytes) {
    throw GitRemoteException('Objek delta Git rusak: {detail}', {
      'detail': 'ukuran hasil $resultSize terlalu besar',
    });
  }
  final output = Uint8List(resultSize);
  var written = 0;

  int readDeltaByte() {
    if (cursor >= delta.length) {
      throw const GitRemoteException('Objek delta Git rusak: {detail}', {
        'detail': 'instruksi delta terpotong',
      });
    }
    return delta[cursor++];
  }

  while (cursor < delta.length) {
    final command = delta[cursor++];
    if ((command & 0x80) != 0) {
      var copyOffset = 0;
      var copySize = 0;
      if ((command & 0x01) != 0) copyOffset |= readDeltaByte();
      if ((command & 0x02) != 0) copyOffset |= readDeltaByte() << 8;
      if ((command & 0x04) != 0) copyOffset |= readDeltaByte() << 16;
      if ((command & 0x08) != 0) copyOffset |= readDeltaByte() << 24;
      if ((command & 0x10) != 0) copySize |= readDeltaByte();
      if ((command & 0x20) != 0) copySize |= readDeltaByte() << 8;
      if ((command & 0x40) != 0) copySize |= readDeltaByte() << 16;
      if (copySize == 0) {
        copySize = 0x10000;
      }
      if (copyOffset < 0 ||
          copySize < 0 ||
          copyOffset + copySize > base.length ||
          written + copySize > resultSize) {
        throw const GitRemoteException('Objek delta Git rusak: {detail}', {
          'detail': 'salinan delta di luar batas',
        });
      }
      output.setRange(written, written + copySize, base, copyOffset);
      written += copySize;
    } else if (command != 0) {
      final length = command;
      if (cursor + length > delta.length || written + length > resultSize) {
        throw const GitRemoteException('Objek delta Git rusak: {detail}', {
          'detail': 'sisipan delta di luar batas',
        });
      }
      output.setRange(written, written + length, delta, cursor);
      cursor += length;
      written += length;
    } else {
      throw const GitRemoteException('Objek delta Git rusak: {detail}', {
        'detail': 'opcode delta 0 tidak valid',
      });
    }
  }
  if (written != resultSize) {
    throw GitRemoteException('Objek delta Git rusak: {detail}', {
      'detail': 'hasil delta $written byte, seharusnya $resultSize',
    });
  }
  return output;
}

class _InflatedEntry {
  const _InflatedEntry({required this.data, required this.consumed});

  final Uint8List data;
  final int consumed;
}

_InflatedEntry _inflateZlibEntry(
  Uint8List pack,
  int offset,
  int expectedSize,
  int limit,
) {
  if (offset + 2 > limit) {
    throw const GitRemoteException('Data pack Git rusak: {detail}', {
      'detail': 'header zlib terpotong',
    });
  }
  final cmf = pack[offset];
  final flg = pack[offset + 1];
  if ((cmf & 0x0f) != 8 || (((cmf << 8) | flg) % 31) != 0) {
    throw const GitRemoteException('Data pack Git rusak: {detail}', {
      'detail': 'header zlib tidak valid',
    });
  }
  if ((flg & 0x20) != 0) {
    throw const GitRemoteException(
      'Data pack Git rusak: {detail}',
      {'detail': 'zlib dengan kamus tidak didukung'},
    );
  }
  final start = offset + 2;
  if (start >= limit) {
    throw const GitRemoteException('Data pack Git rusak: {detail}', {
      'detail': 'data zlib kosong',
    });
  }
  final input = InputStream(Uint8List.sublistView(pack, start, limit));
  final inflater = Inflate.buffer(input, expectedSize);
  final bytes = inflater.getBytes();
  if (bytes.length != expectedSize) {
    throw GitRemoteException('Data pack Git rusak: {detail}', {
      'detail': 'ukuran objek ${bytes.length} tidak cocok dengan $expectedSize',
    });
  }
  final consumedDeflate = input.position;
  final end = start + consumedDeflate + 4;
  if (consumedDeflate <= 0 || end > limit) {
    throw const GitRemoteException('Data pack Git rusak: {detail}', {
      'detail': 'stream zlib terpotong',
    });
  }
  return _InflatedEntry(
    data: Uint8List.fromList(bytes),
    consumed: end - offset,
  );
}

class _RawPackEntry {
  const _RawPackEntry({
    required this.offset,
    required this.typeCode,
    required this.data,
    this.baseIndex,
    this.baseHash,
  });

  final int offset;
  final int typeCode;
  final Uint8List data;
  final int? baseIndex;
  final String? baseHash;
}

String _hex(List<int> bytes) {
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
