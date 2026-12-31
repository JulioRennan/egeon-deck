import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/sidebar_tab.dart';
import '../cubit/sidebar_cubit.dart';
import '../widgets/bench_actions.dart';
import '../widgets/group_actions.dart';
import '../widgets/sidebar_commands.dart';
import '../widgets/sidebar_drop.dart';
import '../widgets/sidebar_item.dart';
import '../widgets/sidebar_panel.dart';

/// A barra lateral. Escolher, recolher e guardar vão ao core; o que abre
/// formulário volta para a casca por [commands]. Precisa de um [SidebarCubit]
/// acima, que a casca provê: ela também muda a aba quando o core pede de fora.
class SidebarPage extends StatelessWidget {
  const SidebarPage({
    required this.commands,
    this.onSelect,
    this.onCollapse,
    this.onAppMenu,
    required this.onSearch,
    this.tools,
    this.duos,
    this.taken = const {},
    this.ownerOf,
    this.wrapBench,
    super.key,
  });

  /// "Procurar": a paleta "Ir para…".
  final VoidCallback onSearch;

  /// Skills, Componentes e Templates, montados por quem compõe a casca.
  final Widget? tools;

  /// A seção dos Duos, montada por quem compõe a casca.
  final Widget? duos;

  /// As bancadas que já aparecem na seção dos Duos: saem de "Suas bancadas".
  final Set<String> taken;

  /// O rosto de quem trabalha na bancada, na linha dela em "Workspaces".
  final BenchFace? ownerOf;

  /// Envolve o cartão de "Suas bancadas" (arrastar até uma divisão).
  final BenchWrap? wrapBench;

  final SidebarCommands commands;

  /// Clicar numa bancada, quando a casca tem algo a fazer antes de ir; sem
  /// isso, vai direto.
  final ValueChanged<String>? onSelect;

  /// Recolher o menu: o último botão da linha de cima.
  final VoidCallback? onCollapse;

  /// O menu ☰ do app, fora do macOS (decisão 55).
  final void Function(BuildContext context, Rect anchor)? onAppMenu;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SidebarCubit, SidebarState>(
      builder: (context, state) {
        final cubit = context.read<SidebarCubit>();
        return SidebarPanel(
          tree: state.tree,
          tab: switch (state) {
            SidebarAll() => SidebarTab.all,
            SidebarActive() => SidebarTab.active,
          },
          onTab: cubit.showTab,
          commands: commands,
          onCollapse: onCollapse,
          onAppMenu: onAppMenu,
          onSearch: onSearch,
          tools: tools,
          duos: duos,
          taken: taken,
          ownerOf: ownerOf,
          wrapBench: wrapBench,
          onDrop: (item, target) => _drop(cubit, item, target),
          onPlan: cubit.planMove,
          groups: GroupActions(
            onToggleWorkspace: cubit.toggleWorkspace,
            onToggleProject: cubit.toggleProject,
            onCreateBench: commands.onCreateBenchIn,
            onEditWorkspace: commands.onEditWorkspace,
            onCreateProject: commands.onCreateProject,
            onRemoveWorkspace: commands.onRemoveWorkspace,
            onRemoveProject: commands.onRemoveProject,
            onSetStored: cubit.setStored,
            onToggleDrawer: cubit.toggleDrawer,
          ),
          benches: BenchActions(
            onSelect: onSelect ?? cubit.select,
            onRename: commands.onRename,
            onDuplicateAsWorktree: commands.onDuplicateAsWorktree,
            onEditRules: commands.onEditRules,
            onRecolor: commands.onRecolor,
            onClear: commands.onClear,
            onRemove: commands.onRemove,
          ),
        );
      },
    );
  }

  void _drop(SidebarCubit cubit, DragItem item, Drop target) {
    switch ((item, target)) {
      case (DragWorkspace(:final id), DropWorkspace(:final position)):
        cubit.moveWorkspace(id, position);
      case (
        DragProject(:final id),
        DropProject(:final workspaceId, :final position, :final stored),
      ):
        cubit.moveProject(id, workspaceId, position, stored: stored);
      case (DragBench(:final id), DropBench(:final projectId, :final position)):
        cubit.moveBench(id, projectId, position);
      default:
        break;
    }
  }
}
