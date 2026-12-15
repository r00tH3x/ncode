import 'dart:io';

import 'file_utils.dart';

/// Menyalin isi sebuah folder secara rekursif ke [target].
///
/// Nama di [ignoredNames] dilewati (mis. `.git`, `node_modules`, `build`).
/// Symbolic link dilewati supaya tidak ada risiko loop. Mengembalikan jumlah
/// file yang disalin.
Future<int> copyDirectoryContents(
  Directory source,
  Directory target, {
  Set<String> ignoredNames = const <String>{},
}) async {
  await target.create(recursive: true);
  var count = 0;

  await for (final entity in source.list(followLinks: false)) {
    final name = baseNameOf(entity.path);
    if (name.isEmpty || ignoredNames.contains(name)) {
      continue;
    }
    final type = await FileSystemEntity.type(entity.path, followLinks: false);
    final destination = '${target.path}/$name';
    if (type == FileSystemEntityType.directory) {
      count += await copyDirectoryContents(
        Directory(entity.path),
        Directory(destination),
        ignoredNames: ignoredNames,
      );
    } else if (type == FileSystemEntityType.file) {
      await File(entity.path).copy(destination);
      count++;
    }
  }

  return count;
}
