import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/app_info.dart';
import 'core/i18n.dart';
import 'screens/home_screen.dart';
import 'services/dev_server_service.dart';
import 'services/editor_session.dart';
import 'services/http_environment_service.dart';
import 'services/http_history_service.dart';
import 'services/local_history_service.dart';
import 'services/plugin_service.dart';
import 'services/project_index_service.dart';
import 'services/recent_files_service.dart';
import 'services/remote_edit_service.dart';
import 'services/remote_storage_service.dart';
import 'services/saf_folder_service.dart';
import 'services/settings_service.dart';
import 'services/snippet_service.dart';
import 'services/ssh_service.dart';
import 'services/workspace_service.dart';
import 'theme/app_theme.dart';

class NcodeApp extends StatelessWidget {
  const NcodeApp({
    super.key,
    required this.settings,
    required this.workspace,
    required this.session,
    required this.snippets,
    required this.plugins,
    required this.history,
    required this.recentFiles,
    required this.httpEnvironments,
    required this.httpHistory,
    required this.devServer,
    required this.ssh,
    required this.remoteEdit,
    required this.remoteStorage,
    required this.safFolders,
    required this.projectIndex,
  });

  final SettingsService settings;
  final WorkspaceService workspace;
  final EditorSession session;
  final SnippetService snippets;
  final PluginService plugins;
  final LocalHistoryService history;
  final RecentFilesService recentFiles;
  final HttpEnvironmentService httpEnvironments;
  final HttpHistoryService httpHistory;
  final DevServerService devServer;
  final SshService ssh;
  final RemoteEditService remoteEdit;
  final RemoteStorageService remoteStorage;
  final SafFolderService safFolders;
  final ProjectIndexService projectIndex;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsService>.value(value: settings),
        ChangeNotifierProvider<WorkspaceService>.value(value: workspace),
        ChangeNotifierProvider<EditorSession>.value(value: session),
        ChangeNotifierProvider<SnippetService>.value(value: snippets),
        ChangeNotifierProvider<PluginService>.value(value: plugins),
        Provider<LocalHistoryService>.value(value: history),
        ChangeNotifierProvider<RecentFilesService>.value(value: recentFiles),
        ChangeNotifierProvider<HttpEnvironmentService>.value(
          value: httpEnvironments,
        ),
        ChangeNotifierProvider<HttpHistoryService>.value(
          value: httpHistory,
        ),
        ChangeNotifierProvider<DevServerService>.value(value: devServer),
        ChangeNotifierProvider<SshService>.value(value: ssh),
        ChangeNotifierProvider<RemoteEditService>.value(value: remoteEdit),
        ChangeNotifierProvider<RemoteStorageService>.value(
          value: remoteStorage,
        ),
        ChangeNotifierProvider<SafFolderService>.value(value: safFolders),
        ChangeNotifierProvider<ProjectIndexService>.value(value: projectIndex),
      ],
      child: Consumer<SettingsService>(
        builder: (context, settingsService, _) {
          final strings = AppStrings(
            resolveLanguageCode(
              settingsService.language,
              WidgetsBinding.instance.platformDispatcher.locale,
            ),
          );
          AppStrings.use(strings);
          return AppStringsScope(
            strings: strings,
            child: MaterialApp(
              title: kAppName,
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: settingsService.themeMode,
              // Jangan set `locale`/`supportedLocales` di sini: Flutter hanya
              // membawa MaterialLocalizations bawaan untuk bahasa Inggris.
              // Kalau locale dipaksa ke `id`, widget Material gagal menemukan
              // terjemahan dan layar bisa kosong/error. Teks aplikasi tetap
              // mengikuti AppStringsScope di atas.
              home: const HomeScreen(),
            ),
          );
        },
      ),
    );
  }
}
