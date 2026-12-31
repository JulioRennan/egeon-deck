import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/bench_identity.dart';
import '../../../../core/domain/entities/workbench.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../canvas/presentation/page/node_face.dart';
import '../../../canvas/presentation/page/node_status_dot.dart';
import '../../../library/presentation/cubit/library_panel_cubit.dart';
import '../../../library/presentation/page/library_panel_page.dart';
import '../../../library/presentation/widgets/library_panel.dart';
import '../../../skills/presentation/cubit/skills_panel_cubit.dart';
import '../../../skills/presentation/page/skills_panel_page.dart';
import '../../../skills/presentation/widgets/agent_faces.dart';
import '../../../skills/presentation/widgets/skills_panel.dart';
import '../../../template/domain/entities/template_board.dart';
import '../../../template/presentation/widgets/template_actions.dart';
import '../widgets/bench_division.dart';

/// O painel ao lado do trilho: a biblioteca ou as skills da bancada à vista.
/// Quem garante que é um por vez são as `ShellRules`.
sealed class ShellSide {
  const ShellSide(this.width);

  final double width;

  /// Nulo, nenhum aberto. As skills são de uma bancada: sem [bench] à vista,
  /// não aparecem.
  static ShellSide? watch(BuildContext context, Workbench? bench) {
    final skills = context.select<SkillsPanelCubit, bool>(
      (p) => p.state is! SkillsPanelClosed,
    );
    final library = context.select<LibraryPanelCubit, bool>(
      (p) => p.state is! LibraryPanelClosed,
    );
    if (library) return const _LibrarySide();
    return skills && bench != null ? _SkillsSide(bench) : null;
  }

  /// [overlay] é onde se abre a pergunta de trocar de template.
  Widget build(BuildContext overlay, {required String? project}) => _SideFrame(
    child: switch (this) {
      _LibrarySide() => LibraryPanelPage(
        project: project,
        onTemplate: (name) => unawaited(
          openTemplate(
            overlay,
            name == null ? const BlankTemplate() : SavedTemplate(name),
          ),
        ),
      ),
      _SkillsSide(:final bench) => _BenchSkills(bench),
    },
  );
}

class _LibrarySide extends ShellSide {
  const _LibrarySide() : super(LibraryPanel.width);
}

class _SkillsSide extends ShellSide {
  const _SkillsSide(this.bench) : super(SkillsPanel.width);

  final Workbench bench;
}

class _BenchSkills extends StatelessWidget {
  const _BenchSkills(this.bench);

  final Workbench bench;

  @override
  Widget build(BuildContext context) => SkillsPanelPage(
    key: ValueKey('skills-${bench.id}'),
    workbenchId: bench.id,
    benchName: bench.name,
    faces: AgentFaces(
      portraitOf: (node, size) =>
          NodePortrait(workbenchId: bench.id, nodeId: node, size: size),
      role: (node) => NodeRole(workbenchId: bench.id, nodeId: node),
      status: (node) => NodeStatusDot(workbenchId: bench.id, nodeId: node),
    ),
    benchColor: bench.color == null
        ? null
        : BenchIdentity.of(bench.color).color(context.eg),
  );
}

/// O fundo e a moldura das bancadas: o `obsidian`, raio 10 e o fio discreto.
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
