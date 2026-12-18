import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/tab_order.dart';

void main() {
  group('urutan tab', () {
    test('menggeser ke kanan mengikuti indeks ReorderableListView', () {
      final items = <String>['A', 'B', 'C', 'D'];
      expect(reorderList(items, 0, 3), <String>['B', 'C', 'A', 'D']);
      expect(reorderList(items, 0, 4), <String>['B', 'C', 'D', 'A']);
      expect(items, <String>['A', 'B', 'C', 'D']);
    });

    test('menggeser ke kiri dan ke posisi sama', () {
      final items = <String>['A', 'B', 'C', 'D'];
      expect(reorderList(items, 3, 1), <String>['A', 'D', 'B', 'C']);
      expect(reorderList(items, 2, 0), <String>['C', 'A', 'B', 'D']);
      expect(reorderList(items, 1, 1), <String>['A', 'B', 'C', 'D']);
      expect(reorderList(items, 1, 2), <String>['A', 'B', 'C', 'D']);
    });

    test('indeks di luar batas diamankan', () {
      final items = <String>['A', 'B', 'C'];
      expect(reorderList(items, -1, 2), <String>['A', 'B', 'C']);
      expect(reorderList(items, 5, 0), <String>['A', 'B', 'C']);
      expect(reorderList(items, 0, -5), <String>['A', 'B', 'C']);
      expect(reorderList(items, 0, 99), <String>['B', 'C', 'A']);
      expect(reorderList(const <String>[], 0, 0), isEmpty);
    });

    test('daftar hasil selalu permutasi dari masukan', () {
      final items = List<int>.generate(6, (index) => index);
      for (var oldIndex = 0; oldIndex < items.length; oldIndex++) {
        for (var newIndex = 0; newIndex <= items.length; newIndex++) {
          final result = reorderList(items, oldIndex, newIndex);
          expect(result.length, items.length);
          expect(result.toSet(), items.toSet());
        }
      }
    });
  });
}
