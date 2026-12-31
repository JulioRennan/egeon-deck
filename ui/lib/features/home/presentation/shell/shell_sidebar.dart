import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../core/adapters/injector.dart';
import '../../../duo/presentation/cubit/duos_cubit.dart';
import '../../../duo/presentation/widgets/duo_bench_face.dart';
import '../../../duo/presentation/widgets/duo_menu_section.dart';
import '../../../sidebar/domain/entities/sidebar_bench.dart';
import '../../../sidebar/domain/usecase/copy_project_path.dart';
import '../../../sidebar/presentation/cubit/sidebar_cubit.dart';
import '../../../sidebar/presentation/page/sidebar_page.dart';
import '../../../sidebar/presentation/widgets/sidebar_commands.dart';
import '../../../tabs/domain/entities/workbench_tab.dart';
import '../../../tabs/presentation/cubit/tabs_cubit.dart';
import '../cubit/shell_cubit.dart';
import '../forms/form_request.dart';
import '../widgets/app_overflow_menu.dart';
import '../widgets/bench_rail.dart';
import '../widgets/duo_rail.dart';
import '../widgets/menu_tools.dart';
import '../widgets/root_layout.dart';
import 'shell_actions.dart';

/// As bancadas dos Duos moram na seção deles: saem de "Suas bancadas" e do
/// trilho. Comparadas em texto, para refazer só quando o conjunto muda.
Set<String> _watchDuoBenches(BuildContext context) => {
  ...context
      .select<DuosCubit, String>((d) => d.state.board.benches.join(' '))
      .split(' '),
};

/// A barra lateral aberta.
class ShellSidebar extends StatelessWidget {
  const ShellSidebar({required this.actions, super.key});

  final ShellActions actions;

  @override
  Widget build(BuildContext context) => SidebarPage(
    commands: _commands(actions.ask),
    onSearch: actions.goTo,
    tools: const MenuTools(wide: true),
    duos: DuoMenuSection(
      onOpen: actions.openDuo,
      onBench: actions.openBench,
      onCreate: actions.createDuo,
      onAll: actions.showDuos,
    ),
    taken: _watchDuoBenches(context),
    ownerOf: DuoBenchFace.new,
    wrapBench: _dragToDivision,
    onSelect: actions.openBench,
    onCollapse: () => context.read<ShellCubit>().setCollapsed(true),
    // Sem barra de menus fora do macOS: o ☰ leva o menu do app.
    onAppMenu: usesCommandKey
        ? null
        : (menuContext, anchor) =>
              showAppOverflowMenu(menuContext, anchor, actions.menu),
  );

  static SidebarCommands _commands(void Function(FormRequest) ask) =>
      SidebarCommands(
        onCreateWorkspace: () => ask(const NewWorkspace()),
        onCreateBench: () => ask(const NewBench()),
        onCreateBenchIn: (p) => ask(NewBench(projectId: p.id)),
        onEditWorkspace: (ws) => ask(EditWorkspace(ws.id, ws.name)),
        onCreateProject: (ws) => ask(NewProject(ws.id, ws.name)),
        onRemoveWorkspace: (ws) => ask(RemoveWorkspace(ws.id, ws.name)),
        onRemoveProject: (ws, project) => ask(
          RemoveProject(
            workspaceId: ws.id,
            workspaceName: ws.name,
            projectId: project.id,
            projectName: project.name,
            projectPath: project.path,
          ),
        ),
        onRename: (b) => ask(RenameBench(b.id, b.name)),
        onAutoName: (b) => ask(AutoNameBench(b.id, b.name, on: !b.autoName)),
        onDuplicateAsWorktree: (b) => ask(DuplicateBench(b.id, b.name)),
        onEditRules: (b) => ask(EditBenchRules(b.id, b.name)),
        onRecolor: (b) => ask(RecolorBench(b.id, b.name, current: b.color)),
        onClear: (b) => ask(ClearBench(b.id, b.name)),
        onRemove: (b) => ask(RemoveBench(b.id, b.name)),
        onSaveAsTemplate: (b) => ask(SaveAsTemplate(b.id, b.name)),
        onCopyPath: (p) => unawaited(inject<CopyProjectPath>()(p.path)),
      );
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

/// A barra lateral recolhida. Reflexo de "Suas bancadas": a ordem e quem entra
/// são do core, então o trilho não reordena nem fecha.
class ShellRail extends StatelessWidget {
  const ShellRail({required this.actions, required this.slots, super.key});

  final ShellActions actions;

  /// O número da divisão de cada bancada à vista; vazio sem divisão.
  final Map<String, int> slots;

  @override
  Widget build(BuildContext context) {
    final theirs = _watchDuoBenches(context);
    final tabs = context.watch<TabsCubit>().state.tabs;
    final tree = context.watch<SidebarCubit>().state.tree;
    return BenchRail(
      tabs: [
        for (final tab in tabs)
          if (!theirs.contains(tab.id)) tab,
      ],
      inset: RootLayout.canvasInset,
      slots: slots,
      workspaces: [
        for (final w in tree.workspaces) (id: w.id, name: w.name, icon: w.icon),
      ],
      onPick: actions.pickTab,
      onOpen: context.read<ShellCubit>().toggleCollapsed,
      onSearch: actions.goTo,
      tools: const MenuTools(wide: false),
      duos: DuoRail(
        onOpen: actions.openDuo,
        onBench: actions.openBench,
        onCreate: actions.createDuo,
      ),
    );
  }
}
