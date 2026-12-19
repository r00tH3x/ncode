import 'package:flutter_test/flutter_test.dart';
import 'package:ncode/core/git_graph.dart';
import 'package:ncode/core/git_repository.dart';

GitCommitInfo _commit(
  String hash, {
  List<String> parents = const <String>[],
  int seconds = 0,
}) {
  return GitCommitInfo(
    hash: hash,
    tree: 'tree',
    message: 'pesan $hash',
    author: 'Tester',
    email: 'tester@example.com',
    time: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
    parent: parents.isEmpty ? null : parents.first,
    parents: parents,
  );
}

void main() {
  group('GitGraphLayout', () {
    test('riwayat linear memakai satu jalur', () {
      final layout = GitGraphLayout.fromCommits(<GitCommitInfo>[
        _commit('c', parents: const <String>['b'], seconds: 3),
        _commit('b', parents: const <String>['a'], seconds: 2),
        _commit('a', seconds: 1),
      ]);
      expect(layout.laneCount, 1);
      expect(layout.rows.map((row) => row.lane), <int>[0, 0, 0]);
      for (final row in layout.rows) {
        expect(row.activeLanes, <int>[0]);
        expect(row.edges.every((edge) => edge.fromLane == 0), isTrue);
      }
      expect(layout.rows.last.nextLanes, isEmpty);
    });

    test('merge membuka jalur branch samping lalu menutupnya', () {
      final layout = GitGraphLayout.fromCommits(<GitCommitInfo>[
        _commit('m', parents: const <String>['b', 'a'], seconds: 4),
        _commit('a', parents: const <String>['base'], seconds: 3),
        _commit('b', parents: const <String>['base'], seconds: 2),
        _commit('base', seconds: 1),
      ]);
      expect(layout.laneCount, 2);
      final merge = layout.rows.first;
      expect(merge.lane, 0);
      expect(merge.edges.map((e) => e.toLane).toSet(), <int>{0, 1});
      expect(layout.rows[1].lane, 1);
      // Cabang samping (b) menyatu ke jalur base yang sudah dipegang a.
      final baseRow = layout.rows.firstWhere((row) => row.hash == 'base');
      final mainRow = layout.rows.firstWhere((row) => row.hash == 'b');
      expect(mainRow.edges.single.toLane, baseRow.lane);
      expect(baseRow.edges, isEmpty);
      expect(layout.rows.last.nextLanes, isEmpty);
    });

    test('commit yang belum punya induk menutup jalurnya', () {
      final layout = GitGraphLayout.fromCommits(<GitCommitInfo>[
        _commit('b', seconds: 2),
        _commit('a', seconds: 1),
      ]);
      expect(layout.rows.first.lane, 0);
      expect(layout.rows.first.nextLanes, isEmpty);
      expect(layout.rows[1].lane, 0);
      expect(layout.laneCount, 1);
    });

    test('menerima daftar kosong', () {
      final layout = GitGraphLayout.fromCommits(const <GitCommitInfo>[]);
      expect(layout.rows, isEmpty);
      expect(layout.laneCount, 1);
    });
  });
}
