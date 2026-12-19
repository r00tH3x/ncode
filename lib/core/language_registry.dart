import 'package:highlight/highlight_core.dart';
import 'package:highlight/languages/bash.dart';
import 'package:highlight/languages/cpp.dart';
import 'package:highlight/languages/cs.dart';
import 'package:highlight/languages/css.dart';
import 'package:highlight/languages/dart.dart';
import 'package:highlight/languages/go.dart';
import 'package:highlight/languages/java.dart';
import 'package:highlight/languages/javascript.dart';
import 'package:highlight/languages/json.dart';
import 'package:highlight/languages/kotlin.dart';
import 'package:highlight/languages/markdown.dart';
import 'package:highlight/languages/php.dart';
import 'package:highlight/languages/plaintext.dart';
import 'package:highlight/languages/python.dart';
import 'package:highlight/languages/ruby.dart';
import 'package:highlight/languages/rust.dart';
import 'package:highlight/languages/scss.dart';
import 'package:highlight/languages/shell.dart';
import 'package:highlight/languages/sql.dart';
import 'package:highlight/languages/swift.dart';
import 'package:highlight/languages/typescript.dart';
import 'package:highlight/languages/xml.dart';
import 'package:highlight/languages/yaml.dart';

import '../autocomplete/models.dart';
import '../autocomplete/specs.dart';
import 'jsx_highlight.dart';

/// Definisi satu bahasa: label, ekstensi, mode highlight, dan data autocomplete.
class LanguageDefinition {
  LanguageDefinition({
    required this.id,
    required this.label,
    required this.extensions,
    required this.mode,
    required this.spec,
  });

  final String id;
  final String label;
  final List<String> extensions;
  final Mode mode;
  final LanguageSpec spec;
}

final LanguageDefinition kPlaintextLanguage = LanguageDefinition(
  id: 'plaintext',
  label: 'Teks',
  extensions: const [
    'txt',
    'log',
    'env',
    'conf',
    'ini',
    'gitignore',
    'lock',
    'http',
    'rest'
  ],
  mode: plaintext,
  spec: plaintextSpec,
);

final List<LanguageDefinition> kLanguages = <LanguageDefinition>[
  LanguageDefinition(
    id: 'html',
    label: 'HTML',
    extensions: const ['html', 'htm', 'xhtml', 'vue'],
    mode: xml,
    spec: htmlSpec,
  ),
  LanguageDefinition(
    id: 'css',
    label: 'CSS',
    extensions: const ['css'],
    mode: css,
    spec: cssSpec,
  ),
  LanguageDefinition(
    id: 'scss',
    label: 'SCSS',
    extensions: const ['scss', 'sass'],
    mode: scss,
    spec: cssSpec,
  ),
  LanguageDefinition(
    id: 'js',
    label: 'JavaScript',
    extensions: const ['js', 'mjs', 'cjs'],
    mode: javascript,
    spec: jsSpec,
  ),
  LanguageDefinition(
    id: 'jsx',
    label: 'JSX',
    extensions: const ['jsx'],
    mode: jsxHighlightMode,
    spec: jsxSpec,
  ),
  LanguageDefinition(
    id: 'ts',
    label: 'TypeScript',
    extensions: const ['ts'],
    mode: typescript,
    spec: tsSpec,
  ),
  LanguageDefinition(
    id: 'tsx',
    label: 'TSX',
    extensions: const ['tsx'],
    mode: tsxHighlightMode,
    spec: tsxSpec,
  ),
  LanguageDefinition(
    id: 'json',
    label: 'JSON',
    extensions: const ['json', 'jsonc'],
    mode: json,
    spec: jsonSpec,
  ),
  LanguageDefinition(
    id: 'dart',
    label: 'Dart',
    extensions: const ['dart'],
    mode: dart,
    spec: dartSpec,
  ),
  LanguageDefinition(
    id: 'python',
    label: 'Python',
    extensions: const ['py', 'pyw'],
    mode: python,
    spec: pythonSpec,
  ),
  LanguageDefinition(
    id: 'java',
    label: 'Java',
    extensions: const ['java'],
    mode: java,
    spec: javaSpec,
  ),
  LanguageDefinition(
    id: 'kotlin',
    label: 'Kotlin',
    extensions: const ['kt', 'kts'],
    mode: kotlin,
    spec: kotlinSpec,
  ),
  LanguageDefinition(
    id: 'cs',
    label: 'C#',
    extensions: const ['cs'],
    mode: cs,
    spec: csSpec,
  ),
  LanguageDefinition(
    id: 'cpp',
    label: 'C / C++',
    extensions: const ['c', 'h', 'cpp', 'cc', 'cxx', 'hpp', 'hxx'],
    mode: cpp,
    spec: cppSpec,
  ),
  LanguageDefinition(
    id: 'php',
    label: 'PHP',
    extensions: const ['php', 'phtml'],
    mode: php,
    spec: phpSpec,
  ),
  LanguageDefinition(
    id: 'sql',
    label: 'SQL',
    extensions: const ['sql'],
    mode: sql,
    spec: sqlSpec,
  ),
  LanguageDefinition(
    id: 'bash',
    label: 'Shell',
    extensions: const ['sh', 'bash', 'zsh'],
    mode: bash,
    spec: bashSpec,
  ),
  LanguageDefinition(
    id: 'shell',
    label: 'Shell',
    extensions: const ['command'],
    mode: shell,
    spec: bashSpec,
  ),
  LanguageDefinition(
    id: 'markdown',
    label: 'Markdown',
    extensions: const ['md', 'markdown', 'mdx'],
    mode: markdown,
    spec: markdownSpec,
  ),
  LanguageDefinition(
    id: 'yaml',
    label: 'YAML',
    extensions: const ['yml', 'yaml'],
    mode: yaml,
    spec: yamlSpec,
  ),
  LanguageDefinition(
    id: 'go',
    label: 'Go',
    extensions: const ['go'],
    mode: go,
    spec: goSpec,
  ),
  LanguageDefinition(
    id: 'rust',
    label: 'Rust',
    extensions: const ['rs'],
    mode: rust,
    spec: rustSpec,
  ),
  LanguageDefinition(
    id: 'swift',
    label: 'Swift',
    extensions: const ['swift'],
    mode: swift,
    spec: swiftSpec,
  ),
  LanguageDefinition(
    id: 'ruby',
    label: 'Ruby',
    extensions: const ['rb', 'erb'],
    mode: ruby,
    spec: rubySpec,
  ),
];

/// Ekstensi yang kemungkinan besar berupa file biner.
const Set<String> kBinaryExtensions = {
  'png',
  'jpg',
  'jpeg',
  'jfif',
  'gif',
  'webp',
  'bmp',
  'ico',
  'avif',
  'heic',
  'heif',
  'svgz',
  'mp3',
  'wav',
  'ogg',
  'm4a',
  'flac',
  'mp4',
  'mkv',
  'mov',
  'webm',
  'avi',
  '3gp',
  'zip',
  'rar',
  '7z',
  'tar',
  'gz',
  'bz2',
  'xz',
  'apk',
  'aab',
  'jar',
  'dex',
  'wasm',
  'class',
  'so',
  'dll',
  'dylib',
  'exe',
  'o',
  'a',
  'pyc',
  'pdf',
  'doc',
  'docx',
  'xls',
  'xlsx',
  'ppt',
  'pptx',
  'psd',
  'ttf',
  'otf',
  'woff',
  'woff2',
  'db',
  'sqlite',
  'sqlite3',
  'bin',
};

String extensionOf(String path) {
  final name = path.split(RegExp(r'[/\\]')).last;
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) {
    return '';
  }
  return name.substring(dot + 1).toLowerCase();
}

/// Label bahasa berdasarkan id (mis. `js` → `JavaScript`).
String languageLabelForId(String id) {
  for (final language in kLanguages) {
    if (language.id == id) {
      return language.label;
    }
  }
  return kPlaintextLanguage.label;
}

LanguageDefinition languageForPath(String path) {
  final ext = extensionOf(path);
  for (final language in kLanguages) {
    if (language.extensions.contains(ext)) {
      return language;
    }
  }
  return kPlaintextLanguage;
}

bool isBinaryFile(String path) => kBinaryExtensions.contains(extensionOf(path));
