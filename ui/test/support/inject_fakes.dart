import 'package:egeon_deck/core/adapters/app_windows.dart';
import 'package:egeon_deck/core/adapters/chrome_logins.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/adapters/clipboard_writer.dart';
import 'package:egeon_deck/core/adapters/path_picker.dart';
import 'package:egeon_deck/features/assistant/domain/repository/assistant_repository.dart';
import 'package:egeon_deck/features/duo/domain/repository/duo_repository.dart';
import 'package:egeon_deck/features/remote/domain/repository/remote_repository.dart';
import 'package:egeon_deck/features/goto/domain/repository/goto_repository.dart';
import 'package:egeon_deck/features/home/domain/repository/menu_repository.dart';
import 'package:egeon_client/features/library/domain/repository/library_repository.dart';
import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import 'package:egeon_deck/features/chat/domain/repository/chat_repository.dart';
import 'package:egeon_deck/features/home/domain/repository/shell_repository.dart';
import 'package:egeon_deck/features/home/domain/repository/ui_request_repository.dart';
import 'package:egeon_deck/features/node/agent/domain/repository/agent_repository.dart';
import 'package:egeon_client/features/node/agent/domain/repository/node_form_repository.dart';
import 'package:egeon_deck/features/node/queue/domain/repository/queue_repository.dart';
import 'package:egeon_deck/features/node/terminal/domain/repository/terminal_repository.dart';
import 'package:egeon_deck/features/node/web/domain/repository/web_repository.dart';
import 'package:egeon_deck/features/node/web/presentation/cubit/web_cubit.dart';
import 'package:egeon_client/features/processes/domain/repository/processes_repository.dart';
import 'package:egeon_deck/features/sidebar/domain/repository/sidebar_repository.dart';
import 'package:egeon_deck/features/preview/domain/repository/preview_repository.dart';
import 'package:egeon_deck/features/files/domain/repository/files_repository.dart';
import 'package:egeon_client/features/skills/domain/repository/skills_repository.dart';
import 'package:egeon_deck/features/tabs/domain/repository/tabs_repository.dart';
import 'package:egeon_deck/features/template/domain/repository/template_repository.dart';
import 'package:egeon_deck/features/update/domain/repository/app_repository.dart';
import 'package:egeon_client/features/usage/domain/repository/usage_repository.dart';
import 'package:egeon_client/features/workbench/domain/repository/workbench_repository.dart';
import 'package:egeon_deck/features/chat/domain/repository/dictation_repository.dart';
import 'package:egeon_deck/features/voice/domain/repository/voice_repository.dart';
import 'package:egeon_deck/features/voice/domain/repository/voice_words_repository.dart';
import 'package:egeon_deck/features/workspace/domain/repository/workspace_repository.dart';
import 'package:egeon_deck/core/di/injection.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_chat_repository.dart';
import 'fake_chrome_logins.dart';
import 'fake_duo_repository.dart';
import 'fake_goto_repository.dart';
import 'fake_library_repository.dart';
import 'fake_menu.dart';
import 'fake_node_form_repository.dart';
import 'fake_files_repository.dart';
import 'fake_remote_repository.dart';
import 'fake_skills_repository.dart';
import 'fake_template_repository.dart';
import 'fake_usage_repository.dart';
import 'in_memory_canvas_repository.dart';
import 'fake_dictation_repository.dart';
import 'fake_voice_repository.dart';
import 'fake_voice_words_repository.dart';
import 'in_memory_queue_repository.dart';

/// Registra o domínio do app (usecases, cubits, registros da casca) sobre os
/// repositórios falsos dados, e zera o registro no fim do teste. Os de
/// bancada vêm por fábrica: recebem o id da bancada.
void injectFakes({
  TerminalRepository? terminals,
  SidebarRepository? sidebar,
  TabsRepository? tabs,
  ShellRepository? shell,
  WorkbenchRepository? workbenches,
  WorkspaceRepository? workspaces,
  PathPicker? paths,
  CanvasRepository? canvas,
  ChatRepository? chat,
  GotoRepository? goto,
  UiRequestRepository? uiRequests,
  AppRepository? app,
  UsageRepository? usage,
  ProcessesRepository? processes,
  SkillsRepository? skills,
  LibraryRepository? library,
  TemplateRepository? templates,
  FilesRepository? files,
  AgentRepository Function(String workbenchId)? agent,
  QueueRepository Function(String workbenchId)? queue,
  WebRepository Function(String workbenchId)? web,
  WebControllerFactory? createWebController,
  NodeFormRepository? nodeForms,
  MenuRepository? menu,
  ClipboardWriter? clipboard,
  AppWindows? windows,
  ChromeLogins? chrome,
  VoiceRepository? voice,
  DictationRepository? dictation,
  VoiceWordsRepository? voiceWords,
  AssistantRepository? assistant,
  DuoRepository? duo,
  RemoteRepository? remote,
}) {
  registerDomain();
  // A casca sempre o lê: sem falso dado, o acesso remoto desligado.
  final remoteRepo = remote ?? FakeRemoteRepository();
  Injector.factory<RemoteRepository>(() => remoteRepo);
  if (assistant != null) {
    Injector.factory<AssistantRepository>(() => assistant);
  }
  void put<T extends Object>(T? fake) {
    if (fake != null) Injector.singleton<T>(fake);
  }

  put(terminals);
  put(sidebar);
  put(tabs);
  put(shell);
  put(workbenches);
  put(workspaces);
  put(paths);
  // O painel do terminal do chat e dos arquivos lê os nós da bancada: sem
  // falso dado, um canvas vazio.
  put<CanvasRepository>(
    canvas ?? InMemoryCanvasRepository(cards: const [], links: const []),
  );
  put<ChatRepository>(chat ?? FakeChatRepository());
  put<GotoRepository>(goto ?? FakeGotoRepository());
  put(uiRequests);
  put(app);
  // Toda linha da barra lateral assina o consumo da sua bancada: sem falso
  // dado, um que nunca entrega nada.
  put<UsageRepository>(usage ?? FakeUsageRepository());
  put(processes);
  // Todo canvas assina as skills da bancada: sem falso dado, um sem quadro.
  put<SkillsRepository>(skills ?? FakeSkillsRepository());
  put<LibraryRepository>(library ?? FakeLibraryRepository());
  put<TemplateRepository>(templates ?? FakeTemplateRepository());
  // O canvas e o chat assinam os arquivos da bancada: sem falso dado, um sem
  // quadro.
  final filesRepo = files ?? FakeFilesRepository();
  put<FilesRepository>(filesRepo);
  // A prévia lê os mesmos tópicos: o falso dos arquivos serve aos dois.
  if (filesRepo is PreviewRepository) {
    put<PreviewRepository>(filesRepo as PreviewRepository);
  } else {
    put<PreviewRepository>(FakeFilesRepository());
  }
  // A casca sempre os assina: sem falso dado, nenhum Duo.
  put<DuoRepository>(duo ?? FakeDuoRepository());
  // A casca sempre o assina: sem falso dado, o modo voz fica fechado.
  put<VoiceRepository>(voice ?? FakeVoiceRepository());
  // Todo composer o assina: sem falso dado, não há microfone.
  put<DictationRepository>(dictation ?? FakeDictationRepository());
  // As Configurações o assinam: sem falso dado, não há voz.
  put<VoiceWordsRepository>(voiceWords ?? FakeVoiceWordsRepository());
  put(createWebController);
  // O + do painel do terminal cria nós: sem falso dado, um em memória.
  put<NodeFormRepository>(nodeForms ?? FakeNodeFormRepository());
  // A casca sempre os pede (⇧⌘T): sem falso dado, um que não copia nada.
  put<MenuRepository>(menu ?? FakeMenuRepository());
  put<ClipboardWriter>(clipboard ?? FakeClipboard());
  // Nenhum teste abre janela do sistema (ver teste-sem-janela).
  put<AppWindows>(windows ?? FakeAppWindows());
  put<ChromeLogins>(chrome ?? FakeChromeLogins());
  if (agent != null) Injector.factoryParam<AgentRepository, String>(agent);
  // O chat segue a fila da bancada: sem falso dado, uma fila em memória vazia.
  Injector.factoryParam<QueueRepository, String>(
    queue ?? (_) => InMemoryQueueRepository(),
  );
  if (web != null) Injector.factoryParam<WebRepository, String>(web);
  addTearDown(Injector.reset);
}
