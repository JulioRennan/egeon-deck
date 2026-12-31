import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/screen_captures.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/adapters/window_chrome.dart';
import '../../../../core/domain/entities/bench_panels.dart';
import '../../../../core/domain/entities/view_mode.dart';
import '../../../canvas/presentation/cubit/canvas_commands.dart';
import '../../../remote/presentation/widgets/remote_presence.dart';
import '../../../usage/presentation/cubit/limits_cubit.dart';
import '../../domain/entities/shell_snapshot.dart';
import '../cubit/panel_drag_cubit.dart';
import '../cubit/shell_cubit.dart';
import '../widgets/app_corner.dart';
import '../widgets/panel_toggles.dart';
import '../widgets/root_layout.dart';
import '../widgets/shell_shortcuts.dart';
import '../widgets/top_bar.dart';
import '../widgets/usage_corner.dart';
import 'panel_reveal.dart';
import 'shell_actions.dart';
import 'shell_body.dart';
import 'shell_cover.dart';
import 'shell_division_view.dart';
import 'shell_limits.dart';
import 'shell_side.dart';
import 'shell_sidebar.dart';

/// A janela montada: a barra de cima, o trilho, a barra lateral, o painel ao
/// lado e o meio. Só reparte o espaço; cada região é um widget da pasta.
class ShellFrame extends StatelessWidget {
  const ShellFrame({
    required this.view,
    required this.overlay,
    required this.sidebar,
    required this.panels,
    required this.actions,
    required this.chrome,
    required this.captures,
    required this.duoTalk,
    super.key,
  });

  final ShellState view;

  /// Onde as janelas se abrem.
  final BuildContext overlay;
  final Widget sidebar;
  final ShellPanels panels;
  final ShellActions actions;
  final WindowChrome chrome;
  final ScreenCaptures captures;
  final ValueNotifier<String?> duoTalk;

  @override
  Widget build(BuildContext context) {
    final shell = context.read<ShellCubit>();
    final covered = ShellCover.watch(context);
    final snapshot = view.snapshot;
    final divisions = snapshot.divisions;
    final split = snapshot.split && !covered;
    // O que é da bancada na casca some com outra coisa na tela.
    final onView = covered ? null : snapshot.focused;
    final collapsed = view is ShellCollapsed;
    final side = ShellSide.watch(context, onView?.bench);
    final splitBlocked = ShellLimits.blocked(
      divisions.length,
      room:
          MediaQuery.sizeOf(context).width -
          RootLayout.leftColumn(collapsed: collapsed) -
          (side?.width ?? 0),
    );
    final layout = RootLayout(
      collapsed: collapsed,
      headerHeight: split ? TopBar.splitHeight : TopBar.height,
      // Fora da janela dividida, o cabeçalho da janela mostra os cabeçalhos dos
      // painéis da bancada (na dividida, a barra de cada divisão).
      header: PanelReveal(
        benchId: split ? null : onView?.bench.id,
        child: TopBar(
          bench: onView?.bench,
          projectName: onView?.projectName,
          chrome: chrome,
          onPickBench: actions.goTo,
          splitCount: covered ? 1 : divisions.length,
          onSplit: onView == null ? null : shell.splitOpen,
          splitBlocked: splitBlocked,
          panels: onView == null ? null : _toggles(context, onView),
          presence: const RemotePresence(),
          trailing: onView == null || split
              ? null
              : UsageCorner(
                  workbenchId: onView.bench.id,
                  clock: onView.clock,
                  flat: true,
                ),
        ),
      ),
      rail: ShellRail(
        actions: actions,
        slots: {
          if (split)
            for (final (i, d) in divisions.indexed) d.bench.id: i + 1,
        },
      ),
      column: sidebar,
      side: side?.build(overlay, project: snapshot.projectName),
      body: ShellBody(
        snapshot: snapshot,
        covered: covered,
        collapsed: collapsed,
        panels: panels,
        actions: actions,
        duoTalk: duoTalk,
      ),
      corner: BlocProvider(
        create: (_) => inject<LimitsCubit>(),
        child: AppCorner(
          wide: !collapsed,
          onSettings: actions.openSettings,
          onProcesses: actions.showProcesses,
        ),
      ),
    );
    return ShellShortcuts(
      actions: _shortcuts(
        shell,
        canSplit: !covered && splitBlocked == null && divisions.isNotEmpty,
      ),
      child: RepaintBoundary(
        key: captures.keyFor('window'),
        child: !split && onView != null
            ? BenchScope(bench: onView.bench, child: layout)
            : layout,
      ),
    );
  }

  Widget _toggles(BuildContext context, ShellDivision onView) {
    final drag = context.read<PanelDragCubit>();
    return PanelToggles(
      panels: onView.bench.panels,
      attention: onView.attention > 0,
      onToggle: (panel, {required solo}) =>
          context.read<ShellCubit>().togglePanel(panel, solo: solo),
      onDragStart: (panel) => drag.start(onView.bench.id, panel),
      onDragEnd: drag.end,
    );
  }

  // Com o foco na casca (o terminal, o composer…) os atalhos chegam aqui
  // primeiro — o terminal deixa passar tudo o que tem ⌘. Sem foco na Flutter
  // (o nó web) quem atende é o mesmo atalho no menu.
  ShellShortcutActions _shortcuts(ShellCubit shell, {required bool canSplit}) {
    final menu = actions.menu;
    final canvas = inject<CanvasCommands>();
    return ShellShortcutActions(
      toggleSidebar: menu.toggleSidebar,
      goTo: menu.goTo,
      showView: (mode) => actions.togglePanel(switch (mode) {
        ViewMode.canvas => PanelKind.canvas,
        ViewMode.chat => PanelKind.chat,
        ViewMode.files => PanelKind.files,
      }),
      nextTab: menu.nextTab,
      previousTab: menu.previousTab,
      back: menu.back,
      forward: menu.forward,
      closeTab: menu.closeTab,
      pickTab: menu.pickTab!,
      copyTargets: menu.copyTargets,
      splitWindow: canSplit ? shell.splitOpen : null,
      nextWaiting: actions.nextWaiting,
      showProcesses: menu.showProcesses,
      openSettings: menu.openSettings,
      zoomIn: canvas.zoomIn,
      zoomOut: canvas.zoomOut,
      resetZoom: canvas.resetZoom,
    );
  }
}
