import '../../../../commons/widgets/preview_slot.dart';
import '../../../skills/presentation/widgets/agent_faces.dart';
import '../../../skills/presentation/widgets/skills_panel.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/utils/bench_identity.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/failure_toasts.dart';
import '../../../../commons/widgets/screen_captures.dart';
import '../../../../commons/widgets/shell_layers.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/adapters/png_file.dart' as png_file;
import '../../../../core/adapters/window_chrome.dart';
import '../../../../core/adapters/window_frame.dart';
import '../../../../core/domain/entities/bench_panels.dart';
import '../../../../core/domain/entities/view_mode.dart';
import '../../../../core/domain/entities/workbench.dart';
import '../../../../theme/egeon_colors.dart';

import 'package:egeon_client/features/canvas/domain/entities/canvas_probe.dart';

import '../../../canvas/presentation/cubit/canvas_commands.dart';
import '../../../canvas/presentation/page/node_face.dart';
import '../../../canvas/presentation/page/node_status_dot.dart';
import '../../../files/presentation/page/files_scope.dart';
import '../../../files/presentation/cubit/files_cubit.dart';
import '../../../goto/presentation/page/goto_page.dart';
import '../../../duo/domain/errors/duo_error.dart';
import '../../../duo/presentation/cubit/duo_presence_cubit.dart';
import '../../../duo/presentation/cubit/duo_screen_cubit.dart';
import '../../../duo/presentation/cubit/duos_cubit.dart';
import '../../../duo/presentation/page/duo_page.dart';
import '../../../duo/presentation/widgets/duo_bench_face.dart';
import '../../../duo/presentation/widgets/duo_form.dart';
import '../../../duo/presentation/widgets/duo_menu_section.dart';
import '../../../duo/presentation/widgets/duo_strip.dart';

import 'package:egeon_client/features/library/domain/entities/library.dart';

import '../../../library/presentation/cubit/library_panel_cubit.dart';
import '../../../library/presentation/page/library_panel_page.dart';
import '../../../library/presentation/widgets/library_panel.dart';
import '../../../processes/presentation/widgets/processes_panel.dart';
import '../../../remote/presentation/cubit/remote_cubit.dart';
import '../../../remote/presentation/widgets/remote_presence.dart';
import '../../../sidebar/domain/usecase/copy_project_path.dart';
import '../../../sidebar/presentation/cubit/sidebar_cubit.dart';
import '../../../sidebar/domain/entities/sidebar_bench.dart';
import '../../../sidebar/presentation/page/sidebar_page.dart';
import '../../../sidebar/presentation/widgets/sidebar_commands.dart';
import '../../../skills/presentation/cubit/skill_drag_cubit.dart';
import '../../../skills/presentation/cubit/skills_panel_cubit.dart';
import '../../../skills/presentation/page/skills_panel_page.dart';
import '../../../tabs/domain/entities/workbench_tab.dart';
import '../../../tabs/presentation/cubit/tabs_cubit.dart';
import '../../../usage/presentation/cubit/limits_cubit.dart';
import '../../../template/domain/entities/template_board.dart';
import '../../../template/presentation/cubit/template_cubit.dart';
import '../../../template/presentation/page/template_page.dart';
import '../../../template/presentation/widgets/template_actions.dart';
import '../../../template/presentation/widgets/template_failures.dart';
import '../../../update/presentation/cubit/update_cubit.dart';
import '../../../update/presentation/widgets/update_host.dart';
import '../../domain/entities/shell_snapshot.dart';
import '../cubit/navigation_cubit.dart';
import '../cubit/panel_drag_cubit.dart';
import '../cubit/panel_reveal_cubit.dart';
import '../cubit/shell_cubit.dart';
import '../cubit/ui_request_cubit.dart';
import '../forms/app_forms.dart';
import '../forms/form_request.dart';
import '../widgets/bench_preview.dart';
import '../../../voice/domain/entities/voice_conversation.dart';
import '../../../voice/presentation/cubit/voice_cubit.dart';
import '../../../voice/presentation/widgets/voice_float.dart';
import '../widgets/app_menu.dart';
import '../widgets/app_overflow_menu.dart';
import '../widgets/bench_division.dart';
import '../widgets/app_corner.dart';
import '../widgets/bench_rail.dart';
import '../widgets/duo_rail.dart';
import '../widgets/duo_voice_host.dart';
import '../widgets/menu_tools.dart';
import '../widgets/settings_dialog.dart';
import '../widgets/panel_row.dart';
import '../widgets/panel_toggles.dart';
import '../widgets/root_layout.dart';
import '../widgets/shell_curtains.dart';
import '../widgets/shell_shortcuts.dart';
import '../widgets/split_row.dart';
import '../widgets/terminal_dock_scope.dart';
import '../widgets/top_bar.dart';
import '../widgets/usage_corner.dart';
import 'shell_screen_control.dart';

/// Atende um pedido de formulário. [context] está abaixo do `Overlay` da casca,
/// que é onde as janelas se abrem.
typedef FormsHandler = FutureOr<void> Function(
  BuildContext context,
  FormRequest request,
);

/// A casca do app: barra lateral, barra de cima, faixa de abas e o conteúdo da
/// bancada — canvas ou chat. Só compõe; as janelas se abrem por [onForm].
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

  /// A paleta "Ir para…" aberta: o atalho repetido (ou o item do menu) não
  /// empilha uma segunda.
  Layer? _goto;

  /// O último painel montado de cada bancada, com o que o montou. A árvore
  /// chega a cada mudança de qualquer bancada (e o arrasto da divisória
  /// reconstrói a fila a cada quadro): devolver a mesma instância faz o
  /// Flutter pular o painel inteiro, que só se refaz quando a bancada muda.
  final _panels = <(String, PanelKind), (Object?, Widget)>{};

  /// A barra lateral só lê comandos fixos: montada uma vez por `Overlay` e por
  /// conjunto de bancadas dos Duos.
  (BuildContext, String, Widget)? _sidebar;

  @override
  void didUpdateWidget(HomeShellPage old) {
    super.didUpdateWidget(old);
    _panels.clear();
    _sidebar = null;
    _entry.markNeedsBuild();
  }

  Widget _kept(
    String benchId,
    PanelKind kind,
    Object? deps,
    Widget Function() build,
  ) {
    final hit = _panels[(benchId, kind)];
    if (hit != null && hit.$1 == deps) return hit.$2;
    final built = build();
    _panels[(benchId, kind)] = (deps, built);
    return built;
  }

  @override
  void dispose() {
    _goto?.close();
    _entry.remove();
    super.dispose();
  }

  // Os cubits da casca nascem com ela, não quando alguém os lê: as assinaturas
  // e os pedidos de tela do core precisam estar abertos desde o começo.
  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(lazy: false, create: (_) => inject<ShellCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<TabsCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<SidebarCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<NavigationCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<VoiceCubit>()),
      BlocProvider(create: (_) => PanelDragCubit()),
      BlocProvider(create: (_) => PanelRevealCubit()),
      // O painel de skills e o arrasto de uma skill são um só: o botão da
      // barra, o painel e os cards os leem (decisão 93).
      BlocProvider(create: (_) => inject<SkillsPanelCubit>()),
      BlocProvider(create: (_) => inject<SkillDragCubit>()),
      BlocProvider(create: (_) => inject<LibraryPanelCubit>()),
      BlocProvider(create: (_) => inject<TemplateCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<DuosCubit>()),
      BlocProvider(create: (_) => inject<DuoScreenCubit>()),
      BlocProvider(create: (_) => inject<DuoPresenceCubit>()),
      BlocProvider(lazy: false, create: (_) => inject<RemoteCubit>()),
      BlocProvider(
        lazy: false,
        create: (context) => inject<UiRequestCubit>((
          screen: ShellScreenControl(
            shell: context.read<ShellCubit>(),
            sidebar: context.read<SidebarCubit>(),
            captures: _captures,
            window: widget.window,
            writePng: widget.writePng,
            canvas: () => inject<CanvasProbeRegistry>().active,
          ),
          activate: widget.activator.activate,
          openDuo: _openCalledDuo,
        )),
      ),
    ],
    // Ao lado do trilho cabe um painel por vez: abrir a barra lateral, as
    // skills ou a biblioteca fecha os outros dois.
    child: Builder(
      builder: (context) => MultiBlocListener(
        listeners: [
          BlocListener<ShellCubit, ShellState>(
            listenWhen: (a, b) => a is ShellCollapsed && b is! ShellCollapsed,
            listener: (context, _) {
              context.read<SkillsPanelCubit>().hide();
              context.read<LibraryPanelCubit>().hide();
            },
          ),
          BlocListener<SkillsPanelCubit, SkillsPanelState>(
            listenWhen: (a, b) =>
                a is SkillsPanelClosed && b is! SkillsPanelClosed,
            listener: (context, _) {
              context.read<ShellCubit>().setCollapsed(true);
              context.read<LibraryPanelCubit>().hide();
            },
          ),
          BlocListener<LibraryPanelCubit, LibraryPanelState>(
            listenWhen: (a, b) =>
                a is LibraryPanelClosed && b is! LibraryPanelClosed,
            listener: (context, _) {
              context.read<ShellCubit>().setCollapsed(true);
              context.read<SkillsPanelCubit>().hide();
            },
          ),
          // Monta-se um template com os componentes ao lado; salvo, ele
          // aparece na lista dos templates.
          BlocListener<TemplateCubit, TemplateState>(
            listenWhen: (a, b) => a.runtimeType != b.runtimeType,
            listener: (context, template) {
              final library = context.read<LibraryPanelCubit>();
              if (template is TemplateOnScreen) {
                context.read<DuoScreenCubit>().hide();
              }
              switch (template) {
                case TemplateEditing():
                  library.show(LibrarySection.components);
                case TemplateReading(:final board):
                  library.show(LibrarySection.templates, highlight: board.name);
                case TemplateClosed() || TemplateOpening():
                  break;
              }
            },
          ),
          // Apagado, o Duo não deixa uma tela vazia para trás.
          BlocListener<DuosCubit, DuosState>(
            listener: (context, duos) {
              final screen = context.read<DuoScreenCubit>();
              if (screen.state.duo case final duo?
                  when duos.board.duo(duo) == null) {
                screen.hide();
              }
            },
          ),
        ],
        child: Overlay(initialEntries: [_entry]),
      ),
    ),
  );

  /// A pergunta de sair do template, enquanto está na tela: um segundo pedido
  /// não abre outra.
  Future<bool>? _leaving;

  /// Uma bancada vai à frente: o modo do template sai antes. Falso, a pessoa
  /// preferiu ficar nele.
  Future<bool> _leaveTemplate(BuildContext context) {
    final cubit = context.read<TemplateCubit>();
    if (cubit.state is TemplateClosed) return Future.value(true);
    return _leaving ??= leaveTemplate(context)
        .whenComplete(() => _leaving = null);
  }

  /// A bancada volta à frente: sai o template, e a tela do Duo com ele.
  Future<bool> _toFront(BuildContext context) async {
    final duo = context.read<DuoScreenCubit>();
    if (!await _leaveTemplate(context)) return false;
    duo.hide();
    return true;
  }

  /// O Duo toma o lugar da bancada, que continua rodando atrás.
  Future<void> _openDuo(BuildContext context, String duo, {String? job}) async {
    final screen = context.read<DuoScreenCubit>();
    if (await _leaveTemplate(context)) screen.show(duo, job: job);
  }

  /// O contexto abaixo do `Overlay`, para o que chega do core sem gesto: sair de
  /// um template pode abrir uma pergunta.
  BuildContext? _inOverlay;

  /// O clique na notificação de um Duo. O que foi dispensado nesse meio-tempo
  /// não deixa uma tela vazia.
  void _openCalledDuo(String duo) {
    final context = _inOverlay;
    if (context == null || !context.mounted) return;
    if (context.read<DuosCubit>().state.board.duo(duo) == null) return;
    unawaited(_openDuo(context, duo));
  }

  /// Todos os Duos, no lugar da bancada.
  Future<void> _showDuos(BuildContext context) async {
    final screen = context.read<DuoScreenCubit>();
    if (await _leaveTemplate(context)) screen.showAll();
  }

  Future<void> _createDuo(BuildContext context) async {
    final duos = context.read<DuosCubit>();
    final name = await showDuoForm(context);
    if (name == null) return;
    final born = await duos.named(name);
    if (born != null && context.mounted) await _openDuo(context, born.id);
  }

  /// ⌘K, a trilha e o menu: a paleta "Ir para…".
  void _openGoto(BuildContext context) {
    if (_goto?.isOpen ?? false) return;
    _goto = showGotoPalette(
      context,
      onPicked: () => unawaited(_toFront(context)),
      onClosed: () => _goto = null,
    );
  }

  /// O Duo cuja conversa está à vista: a esfera da voz fica nela.
  final _duoTalk = ValueNotifier<String?>(null);

  /// O cubit do app nasce abaixo do contexto que abre as janelas.
  UpdateCubit? _updates;
  bool _settingsOpen = false;

  /// Uma por vez: o ⌘, também chega com ela aberta.
  Future<void> _openSettings(
    BuildContext overlayContext, {
    SettingsSection section = SettingsSection.accounts,
  }) async {
    final updates = _updates;
    if (_settingsOpen || updates == null) return;
    _settingsOpen = true;
    await showSettings(
      overlayContext,
      updates,
      overlayContext.read<RemoteCubit>(),
      section: section,
    );
    _settingsOpen = false;
  }

  /// Roda abaixo do `Overlay`: é este `context` que as janelas usam.
  Widget _build(BuildContext overlayContext) {
    _inOverlay = overlayContext;
    final shell = overlayContext.read<ShellCubit>();
    final tabs = overlayContext.read<TabsCubit>();
    final navigation = overlayContext.read<NavigationCubit>();
    void goTo() => _openGoto(overlayContext);
    // Um template ou um Duo no lugar da bancada.
    bool covered() =>
        overlayContext.read<TemplateCubit>().state is TemplateOnScreen ||
        overlayContext.read<DuoScreenCubit>().state.isOpen;
    // Com um deles na tela, trocar de bancada sai dele antes…
    Future<void> toBench(VoidCallback go) async {
      if (await _toFront(overlayContext)) go();
    }

    // …e o que é da bancada de trás não faz nada.
    void onBench(VoidCallback act) {
      if (!covered()) act();
    }

    Set<String> duoBenches() =>
        overlayContext.read<DuosCubit>().state.board.benches;
    void openDuo(String duo, {String? job}) =>
        unawaited(_openDuo(overlayContext, duo, job: job));
    void createDuo() => unawaited(_createDuo(overlayContext));
    void showDuos() => unawaited(_showDuos(overlayContext));
    void closeTab() =>
        covered() ? unawaited(_toFront(overlayContext)) : tabs.closeActive();
    void showPanel(PanelKind panel) => onBench(() => shell.togglePanel(panel));
    void showProcesses() =>
        unawaited(showProcessesWindow(appName: widget.title));
    void openSettings() => unawaited(_openSettings(overlayContext));
    void openVoiceWords() => unawaited(
      overlayContext.read<VoiceCubit>().pausedDuring(
        () => _openSettings(overlayContext, section: SettingsSection.voice),
      ),
    );
    final menuActions = AppMenuActions(
      showCanvas: () => showPanel(PanelKind.canvas),
      showChat: () => showPanel(PanelKind.chat),
      showFiles: () => showPanel(PanelKind.files),
      toggleSidebar: shell.toggleCollapsed,
      goTo: goTo,
      nextTab: () => toBench(() => tabs.next(skip: duoBenches())),
      previousTab: () => toBench(() => tabs.previous(skip: duoBenches())),
      back: () => toBench(navigation.back),
      forward: () => toBench(navigation.forward),
      closeTab: closeTab,
      pickTab: (n) => toBench(() => tabs.selectNumber(n, skip: duoBenches())),
      showProcesses: showProcesses,
      canvas: inject<CanvasCommands>(),
      copyTargets: shell.copyTargets,
      openSettings: openSettings,
    );
    return RemoteDoor(
      child: FailureToasts<DuoError>(
        failures: overlayContext.read<DuosCubit>().failures,
        refusal: (error) => switch (error) {
          DuoRefused(:final message) => message,
          DuoOffline() => null,
        },
        child: TemplateFailures(
          child: UpdateHost(
            dialogContext: () => overlayContext,
            onShowProcesses: showProcesses,
            child: AppMenu(
              name: widget.appName,
              actions: menuActions,
              child: BlocConsumer<ShellCubit, ShellState>(
                // A barra lateral, a paleta e o próprio core também põem uma
                // bancada à frente, sem passar por aqui.
                listenWhen: (a, b) => a.snapshot.focusId != b.snapshot.focusId,
                listener: (context, _) => unawaited(_toFront(overlayContext)),
                builder: (context, view) {
                  _updates = context.read<UpdateCubit>();
                  final template = context.select<TemplateCubit, String?>(
                    (t) => switch (t.state) {
                      TemplateOnScreen(:final draft) => draft,
                      TemplateClosed() || TemplateOpening() => null,
                    },
                  );
                  final duo = context.select<DuoScreenCubit, bool>(
                    (d) => d.state.isOpen,
                  );
                  // As bancadas dos Duos moram na seção deles: saem de "Suas
                  // bancadas" e do trilho. Em texto, para só mudar com o conjunto.
                  final taken = context.select<DuosCubit, String>(
                    (d) => d.state.board.benches.join(' '),
                  );
                  final theirs = {...taken.split(' ')};
                  final hidden = template != null || duo;
                  final snapshot = view.snapshot;
                  final divisions = snapshot.divisions;
                  final focused = snapshot.focused;
                  final split = snapshot.split && !hidden;
                  // O que é da bancada na casca some com outra coisa na tela.
                  final onView = hidden ? null : focused;
                  final collapsed = view is ShellCollapsed;
                  final drag = context.read<PanelDragCubit>();
                  void ask(FormRequest request) =>
                      widget.onForm(overlayContext, request);
                  final kept = _sidebar;
                  final sidebar =
                      kept != null &&
                          kept.$1 == overlayContext &&
                          kept.$2 == taken
                      ? kept.$3
                      : (_sidebar = (
                          overlayContext,
                          taken,
                          RepaintBoundary(
                            key: _captures.keyFor('sidebar'),
                            child: SidebarPage(
                              commands: _commands(shell, ask),
                              onSearch: goTo,
                              tools: const MenuTools(wide: true),
                              duos: DuoMenuSection(
                                onOpen: openDuo,
                                onBench: (id) => toBench(
                                  () => overlayContext
                                      .read<SidebarCubit>()
                                      .select(id),
                                ),
                                onCreate: createDuo,
                                onAll: showDuos,
                              ),
                              taken: theirs,
                              ownerOf: DuoBenchFace.new,
                              wrapBench: _dragToDivision,
                              onSelect: (id) => toBench(
                                () => overlayContext
                                    .read<SidebarCubit>()
                                    .select(id),
                              ),
                              onCollapse: () => shell.setCollapsed(true),
                              // Sem barra de menus fora do macOS: o ☰ leva o menu
                              // do app.
                              onAppMenu: usesCommandKey
                                  ? null
                                  : (menuContext, anchor) =>
                                        showAppOverflowMenu(
                                          menuContext,
                                          anchor,
                                          menuActions,
                                        ),
                            ),
                          ),
                        )).$3;
                  final open = {for (final d in divisions) d.bench.id};
                  _panels.removeWhere((k, _) => !open.contains(k.$1));
                  Widget cost(ShellDivision d, {bool flat = true}) =>
                      UsageCorner(
                        workbenchId: d.bench.id,
                        clock: d.clock,
                        flat: flat,
                      );
                  // Cada divisão pede ~440: a largura da janela diz quantas cabem.
                  final skillsOpen = context.select<SkillsPanelCubit, bool>(
                    (p) => p.state is! SkillsPanelClosed,
                  );
                  final libraryOpen = context.select<LibraryPanelCubit, bool>(
                    (p) => p.state is! LibraryPanelClosed,
                  );
                  final room =
                      MediaQuery.sizeOf(context).width -
                      RootLayout.leftColumn(collapsed: collapsed) -
                      (libraryOpen
                          ? LibraryPanel.width
                          : skillsOpen && onView != null
                          ? SkillsPanel.width
                          : 0);

                  final fits = (room / _ShellLimits.division).floor().clamp(
                    1,
                    _ShellLimits.maxDivisions,
                  );
                  final splitBlocked = divisions.length >= fits
                      ? divisions.length >= _ShellLimits.maxDivisions
                            ? 'No máximo ${_ShellLimits.maxDivisions} bancadas lado a lado'
                            : 'A janela não comporta mais uma bancada (cada uma pede ~${_ShellLimits.division.round()} px)'
                      : null;
                  final body = Builder(
                    builder: (context) {
                      if (template != null) {
                        return DivisionFrame(
                          colorName: null,
                          split: false,
                          focused: true,
                          beside: !collapsed,
                          child: TemplatePage(
                            key: ValueKey(template),
                            draft: template,
                            commands: inject<CanvasCommands>(),
                          ),
                        );
                      }
                      if (duo) {
                        return DivisionFrame(
                          colorName: null,
                          split: false,
                          focused: true,
                          beside: !collapsed,
                          child: PreviewSlot(
                            builder: benchPreviewView,
                            child: DuoPage(
                              voice: (duo, builder) => DuoVoiceHost(
                                duo: duo,
                                shown: _duoTalk,
                                builder: builder,
                              ),
                              onCreate: createDuo,
                              onRemoveBench: (id, name) =>
                                  ask(RemoveBench(id, name)),
                              onBench: (id) => toBench(
                                () => overlayContext
                                    .read<SidebarCubit>()
                                    .select(id),
                              ),
                            ),
                          ),
                        );
                      }
                      if (divisions.isEmpty) {
                        return widget.canvas(context, null);
                      }
                      if (!split) {
                        return _division(
                          context,
                          divisions.single,
                          0,
                          false,
                          true,
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(
                          0,
                          _ShellLimits.gap,
                          _ShellLimits.gap,
                          _ShellLimits.gap,
                        ),
                        child: SplitRow(
                          ids: [for (final d in divisions) d.bench.id],
                          gap: _ShellLimits.gap,
                          builder: (context, i) => _division(
                            context,
                            divisions[i],
                            i,
                            true,
                            divisions[i].bench.id == focused?.bench.id,
                          ),
                        ),
                      );
                    },
                  );
                  final layout = RootLayout(
                    collapsed: collapsed,
                    headerHeight: split ? TopBar.splitHeight : TopBar.height,
                    // Fora da janela dividida, o cabeçalho da janela mostra os
                    // cabeçalhos dos painéis da bancada (na dividida, a barra de
                    // cada divisão).
                    header: _revealOn(
                      context,
                      split ? null : onView?.bench.id,
                      TopBar(
                        bench: onView?.bench,
                        projectName: onView?.projectName,
                        chrome: widget.chrome,
                        onPickBench: goTo,
                        splitCount: hidden ? 1 : divisions.length,
                        onSplit: onView == null ? null : shell.splitOpen,
                        splitBlocked: splitBlocked,
                        panels: onView == null
                            ? null
                            : PanelToggles(
                                panels: onView.bench.panels,
                                attention: onView.attention > 0,
                                onToggle: (panel, {required solo}) =>
                                    shell.togglePanel(panel, solo: solo),
                                onDragStart: (panel) =>
                                    drag.start(onView.bench.id, panel),
                                onDragEnd: drag.end,
                              ),
                        presence: const RemotePresence(),
                        trailing: onView == null || split ? null : cost(onView),
                      ),
                    ),
                    rail: BlocBuilder<TabsCubit, TabsState>(
                      builder: (context, tabsState) => BenchRail(
                        tabs: [
                          for (final tab in tabsState.tabs)
                            if (!theirs.contains(tab.id)) tab,
                        ],
                        inset: RootLayout.canvasInset,
                        slots: {
                          if (split)
                            for (final (i, d) in divisions.indexed)
                              d.bench.id: i + 1,
                        },
                        workspaces: [
                          for (final w
                              in context
                                  .watch<SidebarCubit>()
                                  .state
                                  .tree
                                  .workspaces)
                            (id: w.id, name: w.name, icon: w.icon),
                        ],
                        // Reflexo de "Suas bancadas": a ordem e quem entra são do
                        // core, então o trilho não reordena nem fecha.
                        onPick: (id) => toBench(() => tabs.select(id)),
                        onOpen: shell.toggleCollapsed,
                        onSearch: goTo,
                        tools: const MenuTools(wide: false),
                        duos: DuoRail(
                          onOpen: openDuo,
                          onBench: (id) => toBench(
                            () =>
                                overlayContext.read<SidebarCubit>().select(id),
                          ),
                          onCreate: createDuo,
                        ),
                      ),
                    ),
                    column: sidebar,
                    side: libraryOpen
                        ? _SideFrame(
                            child: LibraryPanelPage(
                              project: snapshot.projectName,
                              onTemplate: (name) => unawaited(
                                openTemplate(
                                  overlayContext,
                                  name == null
                                      ? const BlankTemplate()
                                      : SavedTemplate(name),
                                ),
                              ),
                            ),
                          )
                        : onView == null || !skillsOpen
                        ? null
                        : _SideFrame(
                            child: SkillsPanelPage(
                              key: ValueKey('skills-${onView.bench.id}'),
                              workbenchId: onView.bench.id,
                              benchName: onView.bench.name,
                              faces: AgentFaces(
                                portraitOf: (node, size) => NodePortrait(
                                  workbenchId: onView.bench.id,
                                  nodeId: node,
                                  size: size,
                                ),
                                role: (node) => NodeRole(
                                  workbenchId: onView.bench.id,
                                  nodeId: node,
                                ),
                                status: (node) => NodeStatusDot(
                                  workbenchId: onView.bench.id,
                                  nodeId: node,
                                ),
                              ),
                              benchColor: onView.bench.color == null
                                  ? null
                                  : BenchIdentity.of(onView.bench.color)
                                        .color(context.eg),
                            ),
                          ),
                    body: Stack(
                      fit: StackFit.expand,
                      children: [
                        NotificationListener<VoiceWordsRequested>(
                          onNotification: (_) {
                            openVoiceWords();
                            return true;
                          },
                          child: body,
                        ),
                        ValueListenableBuilder(
                          valueListenable: _duoTalk,
                          builder: (context, duoTalk, _) => VoiceFloat(
                            onWords: openVoiceWords,
                            hidden: (talk) => switch (talk.partner) {
                              VoiceWithAgent(:final workbenchId) =>
                                !hidden &&
                                    divisions.any(
                                      (d) =>
                                          d.bench.id == workbenchId &&
                                          d.bench.panels.isOpen(PanelKind.chat),
                                    ),
                              VoiceWithDuo(:final id) => duoTalk == id,
                            },
                          ),
                        ),
                      ],
                    ),
                    corner: BlocProvider(
                      create: (_) => inject<LimitsCubit>(),
                      child: AppCorner(
                        wide: !collapsed,
                        onSettings: openSettings,
                        onProcesses: showProcesses,
                      ),
                    ),
                  );
                  // Com o foco na casca (o terminal, o composer…) os atalhos chegam
                  // aqui primeiro — o terminal deixa passar tudo o que tem ⌘. Sem foco
                  // na Flutter (o nó web) quem atende é o mesmo atalho no menu.
                  return ShellShortcuts(
                    actions: ShellShortcutActions(
                      toggleSidebar: shell.toggleCollapsed,
                      goTo: goTo,
                      showView: (mode) => showPanel(_panelOf(mode)),
                      nextTab: menuActions.nextTab,
                      previousTab: menuActions.previousTab,
                      back: menuActions.back,
                      forward: menuActions.forward,
                      closeTab: closeTab,
                      pickTab: menuActions.pickTab!,
                      copyTargets: shell.copyTargets,
                      splitWindow:
                          !hidden &&
                              splitBlocked == null &&
                              divisions.isNotEmpty
                          ? shell.splitOpen
                          : null,
                      nextWaiting: () => _nextWaiting(
                        overlayContext,
                        tabs,
                        onBench: (id) => toBench(
                          () => overlayContext.read<SidebarCubit>().select(id),
                        ),
                        onDuo: openDuo,
                        inView: !covered(),
                      ),
                      showProcesses: showProcesses,
                      openSettings: openSettings,
                      zoomIn: inject<CanvasCommands>().zoomIn,
                      zoomOut: inject<CanvasCommands>().zoomOut,
                      resetZoom: inject<CanvasCommands>().resetZoom,
                    ),
                    child: RepaintBoundary(
                      key: _captures.keyFor('window'),
                      child: !split && onView != null
                          ? _scoped(context, onView.bench, layout)
                          : layout,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  static PanelKind _panelOf(ViewMode mode) => switch (mode) {
    ViewMode.canvas => PanelKind.canvas,
    ViewMode.chat => PanelKind.chat,
    ViewMode.files => PanelKind.files,
  };

  /// ⌘J: a próxima das suas bancadas que espera você, a partir da da frente;
  /// sem nenhuma, o Duo que espera. Nas dele quem chama é ele. [inView] diz se
  /// a da frente está à vista, e não atrás de um Duo ou de um template.
  void _nextWaiting(
    BuildContext context,
    TabsCubit tabs, {
    required ValueChanged<String> onBench,
    required ValueChanged<String> onDuo,
    required bool inView,
  }) {
    final board = context.read<DuosCubit>().state.board;
    final theirs = board.benches;
    final list = tabs.state.tabs;
    final at = list.indexWhere((t) => t.isActive);
    for (var k = 1; k <= list.length; k++) {
      final t = list[(at + k) % list.length];
      // A que já se está vendo não é a próxima: prenderia o atalho nela.
      if (inView && t.isActive) continue;
      if (t.summary.attention > 0 && !theirs.contains(t.id)) {
        return onBench(t.id);
      }
    }
    final duo = board.duos.where((d) => d.waiting > 0).firstOrNull;
    if (duo != null) onDuo(duo.id);
  }

  /// O cabeçalho que, com o ponteiro em cima, mostra os cabeçalhos dos
  /// painéis da bancada [benchId]; nula, não mostra nada.
  Widget _revealOn(BuildContext context, String? benchId, Widget bar) {
    if (benchId == null) return bar;
    final reveal = context.read<PanelRevealCubit>();
    return MouseRegion(
      opaque: false,
      onEnter: (_) => reveal.enterBar(benchId),
      onExit: (_) => reveal.leaveBar(),
      child: bar,
    );
  }

  /// Uma bancada à vista: os arquivos dela (o mesmo grupo de editores nos
  /// três painéis e os atalhos ⌘⇧E e ⌘P), o painel do terminal, a moldura
  /// e os painéis lado a lado. Clicar nela a põe em foco.
  Widget _division(
    BuildContext context,
    ShellDivision division,
    int index,
    bool split,
    bool focused,
  ) {
    final shell = context.read<ShellCubit>();
    final drag = context.read<PanelDragCubit>();
    final bench = division.bench;
    final panels = bench.panels;
    final banner = division.banner;
    final busy = division.busy;
    final lock = division.lock;
    // O `context` entra na chave: os painéis guardam o dele em callbacks.
    Widget panel(BuildContext context, PanelKind kind) => _kept(
      bench.id,
      kind,
      (context, bench, kind == PanelKind.canvas ? division.projectName : null),
      () => _panel(context, division, kind),
    );
    final row = BlocBuilder<PanelDragCubit, PanelDragState>(
      builder: (context, dragState) {
        final mine = dragState is PanelDragging && dragState.benchId == bench.id
            ? dragState
            : null;
        final swap = dragState is PanelSwapping && dragState.benchId == bench.id
            ? dragState
            : null;
        final reveal = context.read<PanelRevealCubit>();
        return BlocBuilder<PanelRevealCubit, PanelRevealState>(
          builder: (context, shown) => PanelRow(
            revealed: shown.shows(bench.id),
            onHeader: (inside) =>
                inside ? reveal.enterHeaders(bench.id) : reveal.leaveHeaders(),
            panels: panels,
            filesWidth: context.select((FilesCubit f) => f.layout.sideWidth),
            builder: panel,
            onDragStart: (p) {
              reveal.hide();
              drag.startSwap(bench.id, p);
            },
            onDragEnd: drag.end,
            onClose: (p) => shell.togglePanel(p, benchId: bench.id),
            swapping: swap?.panel,
            swapTarget: swap?.target,
            onHoverPanel: drag.hoverPanel,
            onSwap: (a, b) {
              drag.end();
              shell.swapPanels(bench.id, a, b);
            },
            onResize: ({chat, files}) =>
                shell.resizePanels(bench.id, chat: chat, files: files),
            dragging: mine?.panel,
            dragSlot: mine?.slot,
            onHoverSlot: drag.hover,
            onCancelDrag: drag.end,
            onDrop: (p, slot) {
              drag.end();
              shell.placePanel(bench.id, p, slot);
            },
          ),
        );
      },
    );
    final framed = DivisionFrame(
      colorName: bench.color,
      split: split,
      focused: focused,
      beside: !shell.collapsed,
      header: split
          ? _revealOn(
              context,
              bench.id,
              DivisionBar(
                division: division,
                shortcuts: focused,
                onPickBench: () {
                  shell.focus(bench.id);
                  _openGoto(context);
                },
                onToggle: (p, {required solo}) =>
                    shell.togglePanel(p, benchId: bench.id, solo: solo),
                onDragStart: (p) => drag.start(bench.id, p),
                onDragEnd: drag.end,
                onClose: () => shell.splitClose(bench.id),
                cost: UsageCorner(
                  workbenchId: bench.id,
                  clock: division.clock,
                  flat: true,
                ),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DuoStrip(
            workbench: bench.id,
            onJob: (duo, job) => unawaited(_openDuo(context, duo, job: job)),
          ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // A prévia do agente fica à direita dos painéis, fora deles:
                // trocar de painel não a fecha (decisão 101).
                BenchPreview(
                  child: KeyedSubtree(
                    key: const ValueKey('shell-content'),
                    child: row,
                  ),
                ),
                if (banner != null)
                  ShellBanner(banner, top: ShellBanner.belowCanvasBars),
                if (busy != null) BusyCurtain(busy),
                if (lock != null)
                  AccessCurtain(
                    lock: lock,
                    onOpenSettings: shell.openSettings,
                    onAskAgain: shell.askAccessAgain,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    final target = Listener(
      // Clicar numa divisão a põe em foco: a bancada dela vai à frente.
      onPointerDown: split ? (_) => shell.focus(bench.id) : null,
      // O tile do trilho abre a bancada dele aqui; a barra de outra divisão
      // troca as duas de lugar.
      child: DragTarget<Object>(
        onWillAcceptWithDetails: (d) => switch (d.data) {
          WorkbenchTab() => true,
          DivisionDrag(:final benchId) => benchId != bench.id,
          _ => false,
        },
        onAcceptWithDetails: (d) => switch (d.data) {
          WorkbenchTab(:final String id) ||
          DivisionDrag(benchId: final String id) => shell.splitPlace(id, index),
          _ => null,
        },
        builder: (context, over, _) => Stack(
          fit: StackFit.expand,
          children: [framed, if (over.isNotEmpty) const _DropHere()],
        ),
      ),
    );
    // Sozinha na janela, quem dá os escopos é a casca inteira: o cabeçalho
    // também os lê (o botão do terminal).
    return split ? _scoped(context, bench, target) : target;
  }

  /// O conteúdo de um painel da bancada de [division].
  Widget _panel(BuildContext context, ShellDivision division, PanelKind kind) {
    final bench = division.bench;
    return switch (kind) {
      PanelKind.canvas => Stack(
        fit: StackFit.expand,
        children: [
          widget.canvas(context, bench),
          const ShellLayers(inset: ShellLayers.canvasMargin),
        ],
      ),
      PanelKind.chat => widget.chat(context, bench),
      PanelKind.files => widget.files(context, bench),
    };
  }

  /// Os arquivos da bancada (o mesmo grupo de editores nos três painéis e os
  /// atalhos ⌘⇧E e ⌘P) e o painel do terminal dela, para [child].
  Widget _scoped(BuildContext context, Workbench bench, Widget child) {
    final shell = context.read<ShellCubit>();
    final panels = bench.panels;
    return PreviewSlot(
      builder: benchPreviewView,
      child: TerminalDockScope(
        workbenchId: bench.id,
        enabled:
            panels.isOpen(PanelKind.chat) || panels.isOpen(PanelKind.files),
        child: FilesScope(
          workbenchId: bench.id,
          full: panels.isOpen(PanelKind.files),
          onShowChat: () => shell.showPanel(PanelKind.chat, benchId: bench.id),
          child: child,
        ),
      ),
    );
  }

  SidebarCommands _commands(
    ShellCubit cubit,
    void Function(FormRequest) onForm,
  ) => SidebarCommands(
    onCreateWorkspace: () => onForm(const NewWorkspace()),
    onCreateBench: () => onForm(const NewBench()),
    onCreateBenchIn: (p) => onForm(NewBench(projectId: p.id)),
    onEditWorkspace: (ws) => onForm(EditWorkspace(ws.id, ws.name)),
    onCreateProject: (ws) => onForm(NewProject(ws.id, ws.name)),
    onRemoveWorkspace: (ws) => onForm(RemoveWorkspace(ws.id, ws.name)),
    onRemoveProject: (ws, project) => onForm(
      RemoveProject(
        workspaceId: ws.id,
        workspaceName: ws.name,
        projectId: project.id,
        projectName: project.name,
        projectPath: project.path,
      ),
    ),
    onRename: (b) => onForm(RenameBench(b.id, b.name)),
    onAutoName: (b) => onForm(AutoNameBench(b.id, b.name, on: !b.autoName)),
    onDuplicateAsWorktree: (b) => onForm(DuplicateBench(b.id, b.name)),
    onEditRules: (b) => onForm(EditBenchRules(b.id, b.name)),
    onRecolor: (b) => onForm(RecolorBench(b.id, b.name, current: b.color)),
    onClear: (b) => onForm(ClearBench(b.id, b.name)),
    onRemove: (b) => onForm(RemoveBench(b.id, b.name)),
    onSaveAsTemplate: (b) => onForm(SaveAsTemplate(b.id, b.name)),
    onCopyPath: (p) => unawaited(inject<CopyProjectPath>()(p.path)),
  );
}

/// Os limites da janela dividida (decisão 102).
/// O painel ao lado do trilho com o fundo e a moldura das bancadas: o
/// `obsidian`, raio 10 e o fio discreto.
class _SideFrame extends StatelessWidget {
  const _SideFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(DivisionFrame.radius));
    return ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: context.eg.obsidian)),
          child,
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: context.eg.line),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// O cartão de "Suas bancadas" arrastado para o lado abre a bancada na divisão
/// em que for solto, como a tecla do menu recolhido (decisão 102).
Widget _dragToDivision(SidebarBench bench, Widget child) {
  final tab = WorkbenchTab(
    id: bench.id,
    name: bench.name,
    isActive: bench.selected,
    color: bench.color,
    summary: bench.activity,
  );
  return Draggable<WorkbenchTab>(
    data: tab,
    affinity: Axis.horizontal,
    feedback: RailBench(tab: tab, onPressed: () {}),
    childWhenDragging: Opacity(opacity: 0.4, child: child),
    child: child,
  );
}

abstract final class _ShellLimits {
  /// A largura que cada divisão pede.
  static const division = 440.0;
  static const maxDivisions = 3;

  /// O vão entre as divisões.
  static const gap = 6.0;
}

/// O realce "solte aqui" de uma divisão com um tile da barra por cima.
class _DropHere extends StatelessWidget {
  const _DropHere();

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return IgnorePointer(
      child: DecoratedBox(
        key: const ValueKey('division-drop'),
        decoration: BoxDecoration(
          color: c.accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(DivisionFrame.radius),
          border: Border.all(color: c.accent, width: 2),
        ),
      ),
    );
  }
}
