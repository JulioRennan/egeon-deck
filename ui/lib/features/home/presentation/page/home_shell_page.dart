import 'dart:async';
import 'dart:typed_data';

import 'package:egeon_client/features/canvas/domain/entities/canvas_probe.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/failure_toasts.dart';
import '../../../../commons/widgets/screen_captures.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/adapters/png_file.dart' as png_file;
import '../../../../core/adapters/window_chrome.dart';
import '../../../../core/adapters/window_frame.dart';
import '../../../../core/domain/entities/workbench.dart';
import '../../../duo/domain/errors/duo_error.dart';
import '../../../duo/presentation/cubit/duos_cubit.dart';
import '../../../remote/presentation/widgets/remote_presence.dart';
import '../../../sidebar/presentation/cubit/sidebar_cubit.dart';
import '../../../template/presentation/widgets/template_failures.dart';
import '../../../update/presentation/cubit/update_cubit.dart';
import '../../../update/presentation/widgets/update_host.dart';
import '../cubit/shell_cubit.dart';
import '../cubit/ui_request_cubit.dart';
import '../forms/app_forms.dart';
import '../forms/form_request.dart';
import '../shell/shell_actions.dart';
import '../shell/shell_division_view.dart';
import '../shell/shell_frame.dart';
import '../shell/shell_providers.dart';
import '../shell/shell_rules.dart';
import '../shell/shell_sidebar.dart';
import '../widgets/app_menu.dart';
import 'shell_screen_control.dart';

/// Atende um pedido de formulário. [context] está abaixo do `Overlay` da casca,
/// que é onde as janelas se abrem.
typedef FormsHandler = FutureOr<void> Function(
  BuildContext context,
  FormRequest request,
);

/// A casca do app: barra lateral, barra de cima e o conteúdo da bancada. Só
/// monta as peças de `shell/`; as janelas se abrem por [onForm].
class HomeShellPage extends StatefulWidget {
  const HomeShellPage({
    required this.canvas,
    required this.chat,
    required this.files,
    this.onForm = handleForm,
    this.appName = 'EgeonDeck',
    this.title = 'Egeon Deck',
    this.window = const ChannelWindowFrame(),
    this.chrome = const ChannelWindowChrome(),
    this.activator = const ChannelWindowFrame(),
    this.writePng = png_file.writePng,
    super.key,
  });

  /// O conteúdo de cada painel (decisão 102). Quem é dono de cada um é a
  /// feature dele; sem bancada, o canvas mostra o começo.
  final Widget Function(BuildContext context, Workbench? bench) canvas;
  final Widget Function(BuildContext context, Workbench bench) chat;
  final Widget Function(BuildContext context, Workbench bench) files;
  final FormsHandler onForm;

  /// O título do menu do app.
  final String appName;

  /// O nome do flavor, para os títulos que dizem de qual app é (Processos).
  final String title;

  /// De onde vem a posição da janela, e como o PNG vai ao disco: o teste troca.
  final WindowFrameSource window;
  final WindowChrome chrome;
  final WindowActivator activator;
  final Future<void> Function(String path, Uint8List png) writePng;

  @override
  State<HomeShellPage> createState() => _HomeShellPageState();
}

class _HomeShellPageState extends State<HomeShellPage> {
  late final OverlayEntry _entry = OverlayEntry(builder: _build);
  final _captures = ScreenCaptures();

  /// O Duo cuja conversa está à vista: a esfera da voz fica nela.
  final _duoTalk = ValueNotifier<String?>(null);

  late final _actions = ShellActions(
    title: widget.title,
    onForm: (context, request) => widget.onForm(context, request),
  );

  late ShellPanels _panels = _readPanels();

  /// A mesma instância sempre: a barra lateral só se refaz pelo que ela mesma
  /// observa, e não a cada mudança da casca.
  late final _sidebar = RepaintBoundary(
    key: _captures.keyFor('sidebar'),
    child: ShellSidebar(actions: _actions),
  );

  ShellPanels _readPanels() => ShellPanels(
    canvas: widget.canvas,
    chat: widget.chat,
    files: widget.files,
  );

  @override
  void didUpdateWidget(HomeShellPage old) {
    super.didUpdateWidget(old);
    _panels = _readPanels();
    _entry.markNeedsBuild();
  }

  @override
  void dispose() {
    _actions.dispose();
    _entry.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ShellProviders(
    uiRequests: (context) => inject<UiRequestCubit>((
      screen: ShellScreenControl(
        shell: context.read<ShellCubit>(),
        sidebar: context.read<SidebarCubit>(),
        captures: _captures,
        window: widget.window,
        writePng: widget.writePng,
        canvas: () => inject<CanvasProbeRegistry>().active,
      ),
      activate: widget.activator.activate,
      openDuo: _actions.openCalledDuo,
    )),
    child: ShellRules(child: Overlay(initialEntries: [_entry])),
  );

  /// Roda abaixo do `Overlay`: é este `context` que as janelas usam.
  Widget _build(BuildContext overlay) {
    _actions.attach(overlay);
    return RemoteDoor(
      child: FailureToasts<DuoError>(
        failures: overlay.read<DuosCubit>().failures,
        refusal: (error) => switch (error) {
          DuoRefused(:final message) => message,
          DuoOffline() => null,
        },
        child: TemplateFailures(
          child: UpdateHost(
            dialogContext: () => overlay,
            onShowProcesses: _actions.showProcesses,
            child: AppMenu(
              name: widget.appName,
              actions: _actions.menu,
              child: BlocConsumer<ShellCubit, ShellState>(
                // A barra lateral, a paleta e o próprio core também põem uma
                // bancada à frente, sem passar por aqui.
                listenWhen: (a, b) => a.snapshot.focusId != b.snapshot.focusId,
                listener: (_, _) => unawaited(_actions.toFront()),
                builder: (context, view) {
                  _actions.useUpdates(context.read<UpdateCubit>());
                  return ShellFrame(
                    view: view,
                    overlay: overlay,
                    sidebar: _sidebar,
                    panels: _panels,
                    actions: _actions,
                    chrome: widget.chrome,
                    captures: _captures,
                    duoTalk: _duoTalk,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
