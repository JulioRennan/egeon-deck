import '../../features/assistant/di/assistant_injection.dart';
import '../../features/remote/di/remote_injection.dart';
import '../../features/canvas/di/canvas_injection.dart';
import '../../features/chat/di/chat_injection.dart';
import '../../features/duo/di/duo_injection.dart';
import '../../features/files/di/files_injection.dart';
import '../../features/preview/di/preview_injection.dart';
import '../../features/goto/di/goto_injection.dart';
import '../../features/home/di/home_injection.dart';
import '../../features/library/di/library_injection.dart';
import '../../features/template/di/template_injection.dart';
import '../../features/node/agent/di/agent_injection.dart';
import '../../features/node/queue/di/queue_injection.dart';
import '../../features/node/terminal/di/terminal_injection.dart';
import '../../features/node/web/di/web_injection.dart';
import '../../features/processes/di/processes_injection.dart';
import '../../features/sidebar/di/sidebar_injection.dart';
import '../../features/skills/di/skills_injection.dart';
import '../../features/tabs/di/tabs_injection.dart';
import '../../features/update/di/update_injection.dart';
import '../../features/usage/di/usage_injection.dart';
import '../../features/voice/di/voice_injection.dart';
import '../../features/workbench/di/workbench_injection.dart';
import '../../features/workspace/di/workspace_injection.dart';
import '../adapters/app_windows.dart';
import '../adapters/clipboard_writer.dart';
import '../adapters/chrome_logins.dart';
import '../adapters/dock_badge.dart';
import '../adapters/egeon_app_launcher.dart';
import '../adapters/egeon_paths.dart';
import '../adapters/egeon_socket_client.dart';
import '../adapters/egeon_transport.dart';
import '../adapters/injector.dart';
import '../adapters/organization_feed.dart';
import '../adapters/path_picker.dart';
import '../cubits/connection_cubit.dart';
import '../domain/repository/conversation_requests.dart';
import '../domain/repository/core_repository.dart';
import '../domain/repository/composer_focus.dart';
import '../domain/repository/file_quotes.dart';
import '../domain/repository/message_reveals.dart';
import '../domain/repository/preview_reviews.dart';
import '../domain/repository/web_previews.dart';
import '../domain/repository/socket_core_repository.dart';
import '../domain/usecase/join_core.dart';
import '../domain/usecase/relaunch_core.dart';
import '../domain/usecase/start_core.dart';
import '../domain/usecase/stop_core.dart';
import '../domain/usecase/watch_core_link.dart';

/// O que fala com o mundo: o do core do front (socket, lançador do core Rust,
/// escolha de pasta) e os repositórios reais de cada módulo. Os testes não
/// chamam esta; registram os falsos.
///
/// Únicos: o caminho, o transport e o cliente do socket (uma conexão só); o
/// lançador (guarda o processo do core que lançou); e o [OrganizationFeed]
/// (uma assinatura de `organization` repartida por todos).
void registerInfrastructure(Map<String, String> environment) {
  final paths = EgeonPaths(environment);
  Injector.singleton(paths);
  Injector.singleton<EgeonTransport>(UnixSocketTransport(paths.socket));
  Injector.lazySingleton(() => EgeonSocketClient(inject<EgeonTransport>()));
  Injector.lazySingleton(
    () => EgeonAppLauncher(
      paths: inject(),
      probe: inject<EgeonTransport>(),
      environment: environment,
    ),
  );
  Injector.lazySingleton(() => OrganizationFeed(inject()));
  Injector.factory<CoreRepository>(
    () => SocketCoreRepository(launcher: inject(), client: inject()),
  );
  Injector.factory<PathPicker>(SystemPathPicker.new);
  Injector.factory<ClipboardWriter>(SystemClipboard.new);
  Injector.factory<AppWindows>(MultiWindowAppWindows.new);
  Injector.factory<CurrentWindow>(ChannelCurrentWindow.new);
  Injector.factory<DockBadge>(ChannelDockBadge.new);
  // Único: o canal tem um ouvinte só, repartido entre as prévias abertas.
  Injector.lazySingleton<ChromeLogins>(ChannelChromeLogins.new);

  registerHomeRepositories();
  registerGotoRepositories();
  registerTabsRepositories();
  registerSidebarRepositories();
  registerWorkbenchRepositories();
  registerWorkspaceRepositories();
  registerAssistantRepositories();
  registerRemoteRepositories();
  registerCanvasRepositories();
  registerChatRepositories();
  registerUsageRepositories();
  registerProcessesRepositories();
  registerUpdateRepositories();
  registerVoiceRepositories();
  registerTerminalRepositories();
  registerAgentRepositories();
  registerQueueRepositories();
  registerWebRepositories();
  registerSkillsRepositories();
  registerLibraryRepositories();
  registerTemplateRepositories();
  registerFilesRepositories();
  registerPreviewRepositories();
  registerDuoRepositories();
}

/// Usecases, cubits e registros de cada módulo, sobre os repositórios que
/// estiverem registrados — os reais ou os falsos dos testes.
///
/// Único aqui: o [ConnectionCubit] — a conexão com o core Rust é uma só, e a
/// raiz a fecha ao sair.
void registerDomain() {
  // Únicas e repartidas entre módulos: quem pede a conversa (goto, editor),
  // as citações de arquivo e o "Ver turno" saem de uma tela e o chat, outra,
  // atende.
  Injector.lazySingleton(ConversationRequests.new);
  Injector.lazySingleton(FileQuotes.new);
  Injector.lazySingleton(MessageReveals.new);
  Injector.lazySingleton(PreviewReviews.new);
  Injector.lazySingleton(ComposerFocus.new);
  Injector.lazySingleton(WebPreviews.new);
  Injector.factory(() => StartCore(inject()));
  Injector.factory(() => JoinCore(inject()));
  Injector.factory(() => WatchCoreLink(inject()));
  Injector.factory(() => RelaunchCore(inject()));
  Injector.factory(() => StopCore(inject()));
  Injector.lazySingleton(
    () => ConnectionCubit(
      startCore: inject(),
      watchLink: inject(),
      relaunchCore: inject(),
      stopCore: inject(),
    ),
  );

  registerHomeDomain();
  registerGotoDomain();
  registerTabsDomain();
  registerSidebarDomain();
  registerWorkbenchDomain();
  registerWorkspaceDomain();
  registerAssistantDomain();
  registerRemoteDomain();
  registerCanvasDomain();
  registerChatDomain();
  registerUsageDomain();
  registerProcessesDomain();
  registerUpdateDomain();
  registerVoiceDomain();
  registerTerminalDomain();
  registerAgentDomain();
  registerQueueDomain();
  registerWebDomain();
  registerSkillsDomain();
  registerLibraryDomain();
  registerTemplateDomain();
  registerFilesDomain();
  registerPreviewDomain();
  registerDuoDomain();
}
