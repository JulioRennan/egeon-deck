import 'dart:io';

import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:egeon_client/core/adapters/organization_feed.dart';
import 'package:egeon_client/core/domain/repository/composer_focus.dart';
import 'package:egeon_client/core/domain/repository/preview_reviews.dart';
import 'package:egeon_client/features/chat/domain/repository/socket_chat_repository.dart';
import 'package:egeon_client/features/node/agent/domain/repository/socket_agent_repository.dart';
import 'package:egeon_client/features/node/queue/domain/repository/socket_queue_repository.dart';
import 'package:egeon_client/features/node/terminal/domain/repository/socket_terminal_repository.dart';
import 'package:egeon_client/features/chat/domain/repository/chat_repository.dart';
import 'package:egeon_client/features/duo/domain/repository/duo_repository.dart';
import 'package:egeon_client/features/duo/domain/repository/socket_duo_repository.dart';
import 'package:egeon_client/features/duo/domain/usecase/watch_duos.dart';
import 'package:egeon_client/features/usage/domain/repository/usage_repository.dart';
import 'package:egeon_client/features/usage/domain/repository/socket_usage_repository.dart';
import 'package:egeon_client/features/library/domain/repository/library_repository.dart';
import 'package:egeon_client/features/library/domain/repository/socket_library_repository.dart';
import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import 'package:egeon_client/features/canvas/domain/repository/socket_canvas_repository.dart';
import 'package:egeon_client/features/skills/domain/repository/skills_repository.dart';
import 'package:egeon_client/features/skills/domain/repository/socket_skills_repository.dart';
import 'package:egeon_client/features/preview/domain/repository/preview_repository.dart';
import 'package:egeon_client/features/preview/domain/repository/socket_preview_repository.dart';
import 'package:egeon_client/features/preview/domain/usecase/follow_reviews.dart';
import 'package:egeon_client/features/preview/domain/usecase/review_preview.dart';
import 'package:egeon_client/features/preview/domain/usecase/watch_preview.dart';
import 'package:egeon_client/features/processes/domain/repository/processes_repository.dart';
import 'package:egeon_client/features/processes/domain/repository/socket_processes_repository.dart';
import 'package:egeon_client/features/workbench/domain/repository/workbench_repository.dart';
import 'package:egeon_client/features/workbench/domain/repository/socket_workbench_repository.dart';
import 'package:egeon_client/features/node/terminal/domain/repository/terminal_repository.dart';
import 'package:egeon_client/features/node/agent/domain/repository/agent_repository.dart';
import 'package:egeon_client/features/node/agent/domain/repository/node_form_repository.dart';
import 'package:egeon_client/features/node/agent/domain/repository/socket_node_form_repository.dart';
import 'package:egeon_ds/commons/widgets/web_preview/web_page.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/foundation.dart';

import '../../features/access/presentation/cubit/access_cubit.dart';
import '../../features/benches/presentation/cubit/bench_cast_cubit.dart';
import '../../features/chat/presentation/cubit/chat_cubit.dart';
import '../../features/pairing/domain/pair_with_computer.dart';
import '../../features/pairing/presentation/cubit/pairing_cubit.dart';
import '../../features/terminal/presentation/cubit/screen_cubit.dart';
import '../../features/access/presentation/cubit/guard_cubit.dart';
import '../../features/agent/presentation/cubit/agent_cubit.dart';
import '../../features/preview/presentation/cubit/document_cubit.dart';
import '../../features/preview/presentation/cubit/page_cubit.dart';
import '../../features/preview/presentation/cubit/preview_cubit.dart';
import '../../features/preview/presentation/cubit/review_cubit.dart';
import '../../features/queue/presentation/cubit/queues_cubit.dart';
import '../cubits/duos_cubit.dart';
import '../cubits/session_cubit.dart';
import '../cubits/tab_cubit.dart';
import '../cubits/team_cubit.dart';
import 'node_settings.dart';
import '../domain/repository/computer_pages.dart';
import '../domain/repository/device_vault.dart';
import '../domain/repository/owner_check.dart';
import 'injector.dart';
import 'relay_transport.dart';
import 'tunnel_pages.dart';
import 'web_tunnel.dart';
import 'secure_device_vault.dart';
import 'system_owner_check.dart';

/// Só no desenvolvimento: abre sem pedir a biometria.
const _noLock = kDebugMode && bool.fromEnvironment('EGEON_NO_LOCK');

/// O que o computador reconhece se chegar duas vezes. Tecla de terminal fica
/// de fora: ele não a guarda, e repetida ela entra de novo.
const resentCommands = {
  'chat_send',
  'chat_send_now',
  'chat_new_queue',
  'permission_answer',
  'queue_add',
};

/// O teste passa o computador, o cofre, o dono e as páginas de mentira.
void setUpDependencies({
  EgeonSocketClient? client,
  DeviceVault? vault,
  OwnerCheck? owner,
  ComputerPages? pages,
}) {
  // O nome que a pessoa deu ao aparelho o iOS não conta a apps.
  final deviceName = Platform.isIOS ? 'iPhone' : 'Android';
  Injector.lazySingleton<DeviceVault>(() => vault ?? SecureDeviceVault());
  Injector.lazySingleton<OwnerCheck>(
    () =>
        owner ?? (_noLock ? const OpenOwnerCheck() : const SystemOwnerCheck()),
  );
  Injector.lazySingleton<RelayTransport>(
    () => RelayTransport(inject<DeviceVault>(), deviceName: deviceName),
  );
  Injector.lazySingleton<EgeonSocketClient>(
    () =>
        client ??
        EgeonSocketClient(
          inject<RelayTransport>(),
          backoff: RelayTransport.backoff,
          upgrades: false,
          resends: resentCommands,
        ),
    dispose: (client) => client.dispose(),
  );
  Injector.lazySingleton<OrganizationFeed>(
    () => OrganizationFeed(inject<EgeonSocketClient>()),
  );
  Injector.factory<AccessCubit>(() => AccessCubit(inject<OwnerCheck>()));
  Injector.factory<SessionCubit>(
    () => SessionCubit(
      inject<DeviceVault>(),
      inject<RelayTransport>(),
      inject<EgeonSocketClient>(),
    ),
  );
  Injector.factory<PairingCubit>(
    () => PairingCubit(
      PairWithComputer(inject<DeviceVault>(), deviceName: deviceName),
    ),
  );
  _repositories();
  Injector.lazySingleton<ComputerPages>(
    () =>
        pages ??
        TunnelPages(
          inject<PreviewRepository>(),
          WebTunnel(inject<RelayTransport>()),
          inject<EgeonSocketClient>(),
        ),
  );
  Injector.factoryParam<PageCubit, ({String bench, String tab})>(
    (p) => PageCubit(
      bench: p.bench,
      tab: p.tab,
      pages: inject<ComputerPages>(),
      watch: WatchPreviewBench(inject<PreviewRepository>()),
      script: webPreviewScript(EgeonColors.dark),
    ),
  );
  Injector.factory<GuardCubit>(
    () => GuardCubit(inject<DeviceVault>(), inject<OwnerCheck>()),
  );
  Injector.factory<TabCubit>(TabCubit.new);
  Injector.factory<TeamCubit>(
    () => TeamCubit(
      inject<OrganizationFeed>().watch(),
      inject<ChatRepository>(),
      inject<UsageRepository>(),
    ),
  );
  Injector.factory<DuosCubit>(
    () => DuosCubit(WatchDuos(inject<DuoRepository>())()),
  );
  Injector.factoryParam<BenchCastCubit, String>(
    (bench) => BenchCastCubit(inject<EgeonSocketClient>(), bench),
  );
  Injector.factoryParam<ChatCubit, ({String bench, String? to})>(
    (p) =>
        ChatCubit(benchId: p.bench, chat: inject<ChatRepository>(), to: p.to),
  );
  Injector.factoryParam<QueuesCubit, String>(
    (bench) => QueuesCubit(
      bench,
      SocketQueueRepository(inject<EgeonSocketClient>(), bench),
      inject<ChatRepository>(),
    ),
  );
  Injector.factoryParam<AgentCubit, ({String bench, String agent})>(
    (p) => AgentCubit(
      bench: p.bench,
      agent: p.agent,
      agents: inject<AgentRepository>(p.bench),
      skills: inject<SkillsRepository>(),
      usage: inject<UsageRepository>(),
      canvas: inject<CanvasRepository>(),
    ),
  );
  Injector.factoryParam<ScreenCubit, String>(
    (screen) => ScreenCubit(inject<TerminalRepository>(), screen),
  );
  Injector.factoryParam<PreviewCubit, String>(
    (bench) => PreviewCubit(
      bench,
      inject<OrganizationFeed>().watch(),
      inject<PreviewRepository>(),
    ),
  );
  Injector.factoryParam<
    DocumentCubit,
    ({String bench, String path, bool prose})
  >(
    (p) => DocumentCubit(
      WatchPreviewFile(inject<PreviewRepository>())(p.bench, p.path),
      prose: p.prose,
    ),
  );
  // Únicos: a revisão e os pedidos em aberto sobrevivem à tela.
  Injector.lazySingleton(PreviewReviews.new);
  Injector.lazySingleton(ComposerFocus.new);
  Injector.lazySingleton(
    () => FollowReviews(inject<PreviewRepository>(), inject<PreviewReviews>()),
  );
  Injector.factoryParam<ReviewCubit, ({String bench, String path})>(
    (p) => ReviewCubit(
      path: p.path,
      review: ReviewPreview(
        inject<PreviewRepository>(),
        inject<PreviewReviews>(),
        inject<ComposerFocus>(),
        inject<FollowReviews>(),
        p.bench,
      ),
    ),
  );
}

void _repositories() {
  Injector.lazySingleton<ChatRepository>(
    () => SocketChatRepository(inject<EgeonSocketClient>()),
  );
  Injector.lazySingleton<DuoRepository>(
    () => SocketDuoRepository(
      inject<EgeonSocketClient>(),
      inject<OrganizationFeed>(),
    ),
  );
  Injector.lazySingleton<UsageRepository>(
    () => SocketUsageRepository(inject<EgeonSocketClient>()),
  );
  Injector.lazySingleton<LibraryRepository>(
    () => SocketLibraryRepository(inject<EgeonSocketClient>()),
  );
  Injector.lazySingleton<CanvasRepository>(
    () => SocketCanvasRepository(inject<EgeonSocketClient>()),
  );
  Injector.lazySingleton<SkillsRepository>(
    () => SocketSkillsRepository(inject<EgeonSocketClient>()),
  );
  Injector.lazySingleton<PreviewRepository>(
    () => SocketPreviewRepository(inject<EgeonSocketClient>()),
  );
  Injector.lazySingleton<ProcessesRepository>(
    () => SocketProcessesRepository(inject<EgeonSocketClient>()),
  );
  Injector.lazySingleton<WorkbenchRepository>(
    () => SocketWorkbenchRepository(inject<OrganizationFeed>()),
  );
  Injector.lazySingleton<NodeFormRepository>(
    () => SocketNodeFormRepository(inject<EgeonSocketClient>()),
  );
  Injector.lazySingleton<NodeSettings>(
    () => NodeSettings(inject<EgeonSocketClient>()),
  );
  Injector.lazySingleton<TerminalRepository>(
    () => SocketTerminalRepository(inject<EgeonSocketClient>()),
  );
  Injector.factoryParam<AgentRepository, String>(
    (bench) => SocketAgentRepository(inject<EgeonSocketClient>(), bench),
  );
}
