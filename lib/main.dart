import 'package:flutter/material.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

import 'app.dart';
import 'services/dev_server_service.dart';
import 'services/editor_session.dart';
import 'services/http_environment_service.dart';
import 'services/http_history_service.dart';
import 'services/local_history_service.dart';
import 'services/plugin_service.dart';
import 'services/project_index_service.dart';
import 'services/recent_files_service.dart';
import 'services/remote_storage_service.dart';
import 'services/saf_folder_service.dart';
import 'services/remote_edit_service.dart';
import 'services/settings_service.dart';
import 'services/snippet_service.dart';
import 'services/ssh_service.dart';
import 'services/workspace_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Di Android lama, muat libsqlite3 lewat platform channel sebelum isolasi
  // SQLite Studio memakainya. Kegagalan di sini tidak boleh menggagalkan
  // startup; SQLite Studio akan menampilkan error saat dibuka.
  try {
    await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
  } catch (error) {
    debugPrint('Gagal menyiapkan libsqlite3 lama: $error');
  }

  final settings = SettingsService();
  await settings.load();

  final workspace = WorkspaceService();
  await workspace.initialize();

  final history = LocalHistoryService();
  await history.initialize();

  final safFolders = SafFolderService();
  await safFolders.initialize();

  final snippets = SnippetService();
  await snippets.load();

  final plugins = PluginService();
  await plugins.initialize();

  final recentFiles = RecentFilesService();
  await recentFiles.load();

  final httpEnvironments = HttpEnvironmentService();
  await httpEnvironments.load();

  final httpHistory = HttpHistoryService();
  await httpHistory.load();

  final devServer = DevServerService();
  await devServer.load();

  final ssh = SshService();
  await ssh.load();

  final remoteEdit = RemoteEditService(profiles: ssh);
  await remoteEdit.initialize();

  final remoteStorage = RemoteStorageService();
  await remoteStorage.load();

  final projectIndex = ProjectIndexService(workspace: workspace);
  final session = EditorSession(
    workspace: workspace,
    history: history,
    remoteEdit: remoteEdit,
    safFolders: safFolders,
    onSaved: projectIndex.updateFromText,
  );
  // Pulihkan tab terakhir supaya pengguna tidak kehilangan konteks setelah
  // aplikasi ditutup sistem.
  await session.restoreTabs();
  projectIndex.start();

  runApp(
    NcodeApp(
      settings: settings,
      workspace: workspace,
      session: session,
      snippets: snippets,
      plugins: plugins,
      history: history,
      recentFiles: recentFiles,
      httpEnvironments: httpEnvironments,
      httpHistory: httpHistory,
      devServer: devServer,
      ssh: ssh,
      remoteEdit: remoteEdit,
      remoteStorage: remoteStorage,
      safFolders: safFolders,
      projectIndex: projectIndex,
    ),
  );
}
