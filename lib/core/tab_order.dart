/// Menggeser satu item dalam daftar ke indeks tujuan.
///
/// [newIndex] mengikuti konvensi `ReorderableListView` (posisi sebelum item
/// yang digeser dilepas), sehingga geser ke kanan perlu dikurangi satu.
List<T> reorderList<T>(List<T> items, int oldIndex, int newIndex) {
  if (items.isEmpty || oldIndex < 0 || oldIndex >= items.length) {
    return List<T>.of(items);
  }
  var target = newIndex;
  if (target < 0) {
    target = 0;
  }
  if (target > items.length) {
    target = items.length;
  }
  if (oldIndex < target) {
    target -= 1;
  }
  if (target == oldIndex) {
    return List<T>.of(items);
  }
  final copy = List<T>.of(items);
  final moved = copy.removeAt(oldIndex);
  copy.insert(target, moved);
  return copy;
}
