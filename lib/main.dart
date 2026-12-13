import 'package:flutter/material.dart';

import 'app.dart';
import 'services/editor_session.dart';
import 'services/local_history_service.dart';
import 'services/settings_service.dart';
import 'services/snippet_service.dart';
import 'services/workspace_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = SettingsService();
  await settings.load();

  final workspace = WorkspaceService();
  await workspace.initialize();

  final history = LocalHistoryService();
  await history.initialize();

  final snippets = SnippetService();
  await snippets.load();

  final session = EditorSession(workspace: workspace, history: history);

  runApp(
    NcodeApp(
      settings: settings,
      workspace: workspace,
      session: session,
      snippets: snippets,
      history: history,
    ),
  );
}
