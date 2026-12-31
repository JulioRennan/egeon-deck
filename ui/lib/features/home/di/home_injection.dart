import '../../../core/adapters/injector.dart';
import '../domain/repository/menu_repository.dart';
import '../domain/repository/screen_control.dart';
import '../domain/repository/shell_repository.dart';
import '../domain/repository/socket_menu_repository.dart';
import '../domain/repository/socket_shell_repository.dart';
import '../domain/repository/socket_ui_request_repository.dart';
import '../domain/repository/ui_request_repository.dart';
import '../domain/usecase/answer_ui_request.dart';
import '../domain/usecase/copy_dispatch_targets.dart';
import '../domain/usecase/edit_panels.dart';
import '../domain/usecase/go_to_bench.dart';
import '../domain/usecase/reply_ui_request.dart';
import '../domain/usecase/resolve_access_lock.dart';
import '../domain/usecase/show_badge.dart';
import '../domain/usecase/split_window.dart';
import '../domain/usecase/watch_shell.dart';
import '../domain/usecase/watch_ui_requests.dart';
import '../presentation/cubit/navigation_cubit.dart';
import '../presentation/cubit/shell_cubit.dart';
import '../presentation/cubit/terminal_dock_cubit.dart';
import '../presentation/cubit/terminal_dock_memory.dart';
import '../presentation/cubit/ui_request_cubit.dart';

/// O que a casca entrega ao cubit dos pedidos de tela: quem os atende e como
/// trazer a janela para a frente.
typedef UiRequestHost = ({
  ScreenControl screen,
  Future<void> Function() activate,
  void Function(String duo) openDuo,
});

/// A casca falando com o core Rust: a vista da bancada e os pedidos de tela.
void registerHomeRepositories() {
  Injector.factory<ShellRepository>(
    () => SocketShellRepository(inject(), inject()),
  );
  Injector.factory<MenuRepository>(() => SocketMenuRepository(inject()));
  Injector.factory<UiRequestRepository>(
    () => SocketUiRequestRepository(inject()),
  );
}

void registerHomeDomain() {
  Injector.factory(() => WatchShell(inject()));
  Injector.factory(() => CopyDispatchTargets(inject(), inject()));
  Injector.factory(() => EditPanels(inject()));
  Injector.factory(() => SplitWindow(inject()));
  Injector.factory(() => ResolveAccessLock(inject()));
  Injector.factory(() => ShowBadge(inject()));
  Injector.factory(
    () => ShellCubit(
      watch: inject(),
      panels: inject(),
      split: inject(),
      access: inject(),
      copyTargets: inject(),
      showBadge: inject(),
    ),
  );

  Injector.factory(() => GoToBench(inject()));
  Injector.factory(() => NavigationCubit(watch: inject(), goTo: inject()));

  Injector.factory(() => WatchUiRequests(inject()));
  Injector.factory(() => ReplyUiRequest(inject()));
  // Quem atende o pedido é a tela da casca, que só existe montada.
  Injector.factoryParam<AnswerUiRequest, ScreenControl>(AnswerUiRequest.new);
  Injector.factoryParam<UiRequestCubit, UiRequestHost>(
    (host) => UiRequestCubit(
      watch: inject(),
      answer: inject(host.screen),
      reply: inject(),
      activate: host.activate,
      activations: inject<UiRequestRepository>().activations(),
      openDuo: host.openDuo,
      duoOpenings: inject<UiRequestRepository>().duoOpenings(),
    ),
  );

  // Única: o painel do terminal de cada bancada sobrevive à troca de aba.
  Injector.lazySingleton(TerminalDockMemory.new);
  Injector.factoryParam<TerminalDockCubit, String>(
    (workbenchId) => TerminalDockCubit(
      workbenchId: workbenchId,
      watch: inject(),
      place: inject(),
      memory: inject(),
      canvas: inject(),
    ),
  );
}
