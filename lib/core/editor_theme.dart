import 'package:flutter/material.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';
import 'package:flutter_highlight/themes/atom-one-light.dart';
import 'package:flutter_highlight/themes/dracula.dart';
import 'package:flutter_highlight/themes/github.dart';
import 'package:flutter_highlight/themes/monokai-sublime.dart';
import 'package:flutter_highlight/themes/night-owl.dart';
import 'package:flutter_highlight/themes/nord.dart';
import 'package:flutter_highlight/themes/solarized-dark.dart';
import 'package:flutter_highlight/themes/tomorrow-night.dart';
import 'package:flutter_highlight/themes/vs2015.dart';

class EditorThemeOption {
  const EditorThemeOption({
    required this.id,
    required this.label,
    required this.styles,
    required this.isDark,
  });

  final String id;
  final String label;
  final Map<String, TextStyle> styles;
  final bool isDark;

  Color get background {
    final root = styles['root'];
    final background = root?.backgroundColor;
    if (background != null) {
      return background;
    }
    return isDark ? const Color(0xFF1E1E1E) : const Color(0xFFFFFFFF);
  }

  Color get foreground {
    final root = styles['root'];
    return root?.color ??
        (isDark ? const Color(0xFFF8F8F2) : const Color(0xFF24292E));
  }
}

const List<EditorThemeOption> kEditorThemes = <EditorThemeOption>[
  EditorThemeOption(
    id: 'monokai-sublime',
    label: 'Monokai Sublime',
    styles: monokaiSublimeTheme,
    isDark: true,
  ),
  EditorThemeOption(
    id: 'atom-one-dark',
    label: 'Atom One Dark',
    styles: atomOneDarkTheme,
    isDark: true,
  ),
  EditorThemeOption(
    id: 'vs2015',
    label: 'VS 2015',
    styles: vs2015Theme,
    isDark: true,
  ),
  EditorThemeOption(
    id: 'dracula',
    label: 'Dracula',
    styles: draculaTheme,
    isDark: true,
  ),
  EditorThemeOption(id: 'nord', label: 'Nord', styles: nordTheme, isDark: true),
  EditorThemeOption(
    id: 'night-owl',
    label: 'Night Owl',
    styles: nightOwlTheme,
    isDark: true,
  ),
  EditorThemeOption(
    id: 'tomorrow-night',
    label: 'Tomorrow Night',
    styles: tomorrowNightTheme,
    isDark: true,
  ),
  EditorThemeOption(
    id: 'solarized-dark',
    label: 'Solarized Dark',
    styles: solarizedDarkTheme,
    isDark: true,
  ),
  EditorThemeOption(
    id: 'github',
    label: 'GitHub Light',
    styles: githubTheme,
    isDark: false,
  ),
  EditorThemeOption(
    id: 'atom-one-light',
    label: 'Atom One Light',
    styles: atomOneLightTheme,
    isDark: false,
  ),
];

/// Semua tema bawaan ditambah tema dari plugin.
List<EditorThemeOption> allEditorThemes({
  List<EditorThemeOption> extra = const <EditorThemeOption>[],
}) {
  return <EditorThemeOption>[...kEditorThemes, ...extra];
}

EditorThemeOption editorThemeById(
  String id, {
  List<EditorThemeOption> extra = const <EditorThemeOption>[],
}) {
  for (final theme in kEditorThemes) {
    if (theme.id == id) {
      return theme;
    }
  }
  for (final theme in extra) {
    if (theme.id == id) {
      return theme;
    }
  }
  return kEditorThemes.first;
}
