import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'file_utils.dart';

/// Ikon dan warna untuk satu tipe file.
class FileTypeIcon {
  const FileTypeIcon(this.icon, this.color);

  final IconData icon;
  final Color color;
}

/// Menentukan ikon file berdasarkan nama/ekstensi.
///
/// Ikon merek (Python, JavaScript, HTML, dst.) memakai Font Awesome Brands
/// supaya langsung dikenali seperti di VS Code/Acode. Ekstensi yang tidak punya
/// ikon merek memakai ikon Material dengan warna khas bahasanya.
FileTypeIcon fileTypeIconForPath(
  String path, {
  Color? fallbackColor,
}) {
  final name = baseNameOf(path).toLowerCase();
  final dot = name.lastIndexOf('.');
  final extension = dot > 0 ? name.substring(dot + 1) : '';
  final fallback = fallbackColor ?? const Color(0xFF90A4AE);

  final special = _specialFileIcons[name];
  if (special != null) {
    return special;
  }

  final known = _extensionIcons[extension];
  if (known != null) {
    return known;
  }

  return FileTypeIcon(FontAwesomeIcons.fileCode, fallback);
}

/// Ikon folder (terbuka/tertutup).
FileTypeIcon folderTypeIcon({required bool expanded}) => FileTypeIcon(
      expanded ? Icons.folder_open_rounded : Icons.folder_rounded,
      const Color(0xFFFBBF24),
    );

const Map<String, FileTypeIcon> _specialFileIcons = <String, FileTypeIcon>{
  'pubspec.yaml': FileTypeIcon(FontAwesomeIcons.dartLang, Color(0xFF40C4FF)),
  'pubspec.lock': FileTypeIcon(FontAwesomeIcons.dartLang, Color(0xFF40C4FF)),
  'package.json': FileTypeIcon(FontAwesomeIcons.nodeJs, Color(0xFF8CC84B)),
  'package-lock.json': FileTypeIcon(
    FontAwesomeIcons.nodeJs,
    Color(0xFF8CC84B),
  ),
  'requirements.txt': FileTypeIcon(FontAwesomeIcons.python, Color(0xFF4B8BBE)),
  'cargo.toml': FileTypeIcon(FontAwesomeIcons.rust, Color(0xFFDEA584)),
  'cargo.lock': FileTypeIcon(FontAwesomeIcons.rust, Color(0xFFDEA584)),
  'go.mod': FileTypeIcon(FontAwesomeIcons.golang, Color(0xFF00ADD8)),
  'go.sum': FileTypeIcon(FontAwesomeIcons.golang, Color(0xFF00ADD8)),
  'dockerfile': FileTypeIcon(FontAwesomeIcons.docker, Color(0xFF2496ED)),
  'makefile': FileTypeIcon(Icons.build_outlined, Color(0xFF6D8086)),
  'license': FileTypeIcon(Icons.gavel_outlined, Color(0xFF9E9E9E)),
  'license.md': FileTypeIcon(Icons.gavel_outlined, Color(0xFF9E9E9E)),
  '.gitignore': FileTypeIcon(FontAwesomeIcons.git, Color(0xFFF14E32)),
  '.gitattributes': FileTypeIcon(FontAwesomeIcons.git, Color(0xFFF14E32)),
  '.env': FileTypeIcon(Icons.key_outlined, Color(0xFFFFB300)),
};

const Map<String, FileTypeIcon> _extensionIcons = <String, FileTypeIcon>{
  // Web
  'html': FileTypeIcon(FontAwesomeIcons.html5, Color(0xFFE44D26)),
  'htm': FileTypeIcon(FontAwesomeIcons.html5, Color(0xFFE44D26)),
  'xhtml': FileTypeIcon(FontAwesomeIcons.html5, Color(0xFFE44D26)),
  'css': FileTypeIcon(FontAwesomeIcons.css3, Color(0xFF42A5F5)),
  'scss': FileTypeIcon(FontAwesomeIcons.sass, Color(0xFFCF649A)),
  'sass': FileTypeIcon(FontAwesomeIcons.sass, Color(0xFFCF649A)),
  'less': FileTypeIcon(FontAwesomeIcons.less, Color(0xFF1D365D)),
  'js': FileTypeIcon(FontAwesomeIcons.js, Color(0xFFF0DB4F)),
  'mjs': FileTypeIcon(FontAwesomeIcons.js, Color(0xFFF0DB4F)),
  'cjs': FileTypeIcon(FontAwesomeIcons.js, Color(0xFFF0DB4F)),
  'jsx': FileTypeIcon(FontAwesomeIcons.react, Color(0xFF61DAFB)),
  'ts': FileTypeIcon(Icons.code, Color(0xFF3178C6)),
  'tsx': FileTypeIcon(FontAwesomeIcons.react, Color(0xFF61DAFB)),
  'vue': FileTypeIcon(FontAwesomeIcons.vuejs, Color(0xFF41B883)),
  'svelte': FileTypeIcon(Icons.code, Color(0xFFFF3E00)),

  // Backend & bahasa
  'py': FileTypeIcon(FontAwesomeIcons.python, Color(0xFFFFD43B)),
  'pyw': FileTypeIcon(FontAwesomeIcons.python, Color(0xFFFFD43B)),
  'dart': FileTypeIcon(FontAwesomeIcons.dartLang, Color(0xFF40C4FF)),
  'java': FileTypeIcon(FontAwesomeIcons.java, Color(0xFFF89820)),
  'kt': FileTypeIcon(Icons.code, Color(0xFFA97BFF)),
  'kts': FileTypeIcon(Icons.code, Color(0xFFA97BFF)),
  'php': FileTypeIcon(FontAwesomeIcons.php, Color(0xFF8892BF)),
  'rb': FileTypeIcon(Icons.code, Color(0xFFCC342D)),
  'go': FileTypeIcon(FontAwesomeIcons.golang, Color(0xFF00ADD8)),
  'rs': FileTypeIcon(FontAwesomeIcons.rust, Color(0xFFDEA584)),
  'swift': FileTypeIcon(FontAwesomeIcons.swift, Color(0xFFFA7343)),
  'c': FileTypeIcon(Icons.code, Color(0xFF659AD2)),
  'h': FileTypeIcon(Icons.code, Color(0xFF659AD2)),
  'cc': FileTypeIcon(Icons.code, Color(0xFF00599C)),
  'cpp': FileTypeIcon(Icons.code, Color(0xFF00599C)),
  'cxx': FileTypeIcon(Icons.code, Color(0xFF00599C)),
  'hpp': FileTypeIcon(Icons.code, Color(0xFF00599C)),
  'cs': FileTypeIcon(Icons.code, Color(0xFF239120)),
  'sh': FileTypeIcon(FontAwesomeIcons.terminal, Color(0xFF4EAA25)),
  'bash': FileTypeIcon(FontAwesomeIcons.terminal, Color(0xFF4EAA25)),
  'zsh': FileTypeIcon(FontAwesomeIcons.terminal, Color(0xFF4EAA25)),

  // Data & konfigurasi
  'json': FileTypeIcon(Icons.data_object, Color(0xFFFBC02D)),
  'jsonc': FileTypeIcon(Icons.data_object, Color(0xFFFBC02D)),
  'yaml': FileTypeIcon(Icons.tune, Color(0xFFCB171E)),
  'yml': FileTypeIcon(Icons.tune, Color(0xFFCB171E)),
  'toml': FileTypeIcon(Icons.tune, Color(0xFF9C4221)),
  'xml': FileTypeIcon(Icons.code, Color(0xFFFF6600)),
  'sql': FileTypeIcon(FontAwesomeIcons.database, Color(0xFFE38C00)),
  'db': FileTypeIcon(FontAwesomeIcons.database, Color(0xFFE38C00)),
  'sqlite': FileTypeIcon(FontAwesomeIcons.database, Color(0xFFE38C00)),
  'csv': FileTypeIcon(Icons.table_chart_outlined, Color(0xFF4CAF50)),

  // Dokumentasi
  'md': FileTypeIcon(FontAwesomeIcons.markdown, Color(0xFF60A5FA)),
  'markdown': FileTypeIcon(FontAwesomeIcons.markdown, Color(0xFF60A5FA)),
  'txt': FileTypeIcon(FontAwesomeIcons.fileLines, Color(0xFF9E9E9E)),
  'pdf': FileTypeIcon(Icons.picture_as_pdf_outlined, Color(0xFFE53935)),

  // Media & arsip
  'png': FileTypeIcon(Icons.image_outlined, Color(0xFF26A69A)),
  'jpg': FileTypeIcon(Icons.image_outlined, Color(0xFF26A69A)),
  'jpeg': FileTypeIcon(Icons.image_outlined, Color(0xFF26A69A)),
  'gif': FileTypeIcon(Icons.image_outlined, Color(0xFF26A69A)),
  'webp': FileTypeIcon(Icons.image_outlined, Color(0xFF26A69A)),
  'svg': FileTypeIcon(Icons.image_outlined, Color(0xFFFFB74D)),
  'ico': FileTypeIcon(Icons.image_outlined, Color(0xFFFFB74D)),
  'mp3': FileTypeIcon(Icons.audio_file_outlined, Color(0xFFAB47BC)),
  'wav': FileTypeIcon(Icons.audio_file_outlined, Color(0xFFAB47BC)),
  'mp4': FileTypeIcon(Icons.video_file_outlined, Color(0xFFEF5350)),
  'webm': FileTypeIcon(Icons.video_file_outlined, Color(0xFFEF5350)),
  'zip': FileTypeIcon(Icons.folder_zip_outlined, Color(0xFFFFA000)),
  'rar': FileTypeIcon(Icons.folder_zip_outlined, Color(0xFFFFA000)),
  '7z': FileTypeIcon(Icons.folder_zip_outlined, Color(0xFFFFA000)),
  'tar': FileTypeIcon(Icons.folder_zip_outlined, Color(0xFFFFA000)),
  'gz': FileTypeIcon(Icons.folder_zip_outlined, Color(0xFFFFA000)),
};
