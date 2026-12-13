/// Tingkat keparahan satu pesan console dari WebView.
enum ConsoleSeverity { log, warning, error }

/// Filter yang bisa dipilih di panel console.
enum ConsoleFilter { all, warning, error }

extension ConsoleFilterInfo on ConsoleFilter {
  String get label => switch (this) {
        ConsoleFilter.all => 'Semua',
        ConsoleFilter.warning => 'Peringatan',
        ConsoleFilter.error => 'Error',
      };
}

/// Apakah pesan dengan [severity] lolos filter yang dipilih.
///
/// Filter `warning` menampilkan peringatan dan error, sedangkan `error`
/// hanya menampilkan error.
bool matchesConsoleFilter(ConsoleSeverity severity, ConsoleFilter filter) {
  return switch (filter) {
    ConsoleFilter.all => true,
    ConsoleFilter.warning => severity != ConsoleSeverity.log,
    ConsoleFilter.error => severity == ConsoleSeverity.error,
  };
}

List<ConsoleEntry> filterConsoleEntries(
  List<ConsoleEntry> entries,
  ConsoleFilter filter,
) {
  if (filter == ConsoleFilter.all) {
    return entries;
  }
  return entries
      .where((entry) => matchesConsoleFilter(entry.severity, filter))
      .toList(growable: false);
}

/// Menambahkan [entry] ke [entries] sambil mempertahankan maksimal [max]
/// pesan terbaru. Entri lama dibuang dari depan supaya memori tetap kecil.
void appendConsoleEntry(
  List<ConsoleEntry> entries,
  ConsoleEntry entry, {
  int max = 200,
}) {
  entries.add(entry);
  if (max <= 0) {
    entries.clear();
    return;
  }
  final overflow = entries.length - max;
  if (overflow > 0) {
    entries.removeRange(0, overflow);
  }
}

int countConsoleSeverity(List<ConsoleEntry> entries, ConsoleSeverity severity) {
  var total = 0;
  for (final entry in entries) {
    if (entry.severity == severity) {
      total++;
    }
  }
  return total;
}

class ConsoleEntry {
  const ConsoleEntry({
    required this.severity,
    required this.message,
    required this.time,
  });

  final ConsoleSeverity severity;
  final String message;
  final DateTime time;
}
