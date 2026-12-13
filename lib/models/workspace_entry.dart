class WorkspaceEntry {
  const WorkspaceEntry({
    required this.name,
    required this.path,
    required this.relativePath,
    required this.isDirectory,
    required this.size,
    required this.children,
  });

  final String name;
  final String path;
  final String relativePath;
  final bool isDirectory;
  final int size;
  final List<WorkspaceEntry> children;

  String get extension {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) {
      return '';
    }
    return name.substring(dot + 1).toLowerCase();
  }
}
