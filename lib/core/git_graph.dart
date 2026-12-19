import 'git_repository.dart';

/// Garis penghubung dari commit ke salah satu induknya di grafik riwayat.
class GitGraphEdge {
  const GitGraphEdge({required this.fromLane, required this.toLane});

  final int fromLane;
  final int toLane;
}

/// Satu baris commit pada grafik riwayat (posisi jalur + sambungan induk).
class GitGraphRow {
  const GitGraphRow({
    required this.hash,
    required this.lane,
    required this.activeLanes,
    required this.nextLanes,
    required this.edges,
  });

  final String hash;

  /// Jalur tempat titik commit ini berada.
  final int lane;

  /// Jalur yang aktif di bagian atas baris.
  final List<int> activeLanes;

  /// Jalur yang aktif di bagian bawah baris.
  final List<int> nextLanes;

  /// Sambungan dari commit ini ke jalur induk-induknya.
  final List<GitGraphEdge> edges;
}

/// Tata letak grafik riwayat commit (jalur untuk branch dan merge).
///
/// Murni Dart tanpa Flutter supaya mudah diuji dan dipakai di isolate.
class GitGraphLayout {
  const GitGraphLayout({required this.rows, required this.laneCount});

  final List<GitGraphRow> rows;
  final int laneCount;

  /// Menghitung jalur dari daftar commit terbaru lebih dulu.
  static GitGraphLayout fromCommits(List<GitCommitInfo> commits) {
    final lanes = <String?>[];
    final rows = <GitGraphRow>[];
    var laneCount = 1;

    void growLaneCount(int value) {
      if (value > laneCount) {
        laneCount = value;
      }
    }

    for (final commit in commits) {
      var lane = lanes.indexOf(commit.hash);
      if (lane < 0) {
        lane = lanes.indexOf(null);
        if (lane < 0) {
          lane = lanes.length;
          lanes.add(commit.hash);
        } else {
          lanes[lane] = commit.hash;
        }
      }
      final activeLanes = <int>[
        for (var i = 0; i < lanes.length; i++)
          if (lanes[i] != null) i,
      ];
      growLaneCount(lanes.length);

      final next = List<String?>.from(lanes);
      next[lane] = null;
      final parents = commit.parents.isNotEmpty
          ? commit.parents
          : <String>[if (commit.parent != null) commit.parent!];
      final edges = <GitGraphEdge>[];
      final seenParents = <String>{};

      void connect(String parent, {required bool preferCurrentLane}) {
        if (!seenParents.add(parent)) {
          return;
        }
        var target = next.indexOf(parent);
        if (target < 0) {
          if (preferCurrentLane && next[lane] == null) {
            target = lane;
            next[lane] = parent;
          } else {
            target = next.indexOf(null);
            if (target < 0) {
              target = next.length;
              next.add(parent);
            } else {
              next[target] = parent;
            }
          }
        }
        edges.add(GitGraphEdge(fromLane: lane, toLane: target));
      }

      for (var i = 0; i < parents.length; i++) {
        connect(parents[i], preferCurrentLane: i == 0);
      }
      while (next.isNotEmpty && next.last == null) {
        next.removeLast();
      }
      final nextLanes = <int>[
        for (var i = 0; i < next.length; i++)
          if (next[i] != null) i,
      ];
      growLaneCount(next.length);

      rows.add(
        GitGraphRow(
          hash: commit.hash,
          lane: lane,
          activeLanes: activeLanes,
          nextLanes: nextLanes,
          edges: edges,
        ),
      );
      lanes
        ..clear()
        ..addAll(next);
    }
    return GitGraphLayout(rows: rows, laneCount: laneCount);
  }
}
