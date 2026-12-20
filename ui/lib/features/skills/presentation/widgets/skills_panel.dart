import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/skill_entry.dart';
import '../../domain/entities/skills_board.dart';
import '../cubit/skill_drag_cubit.dart';
import '../cubit/skills_cubit.dart';
import '../cubit/skills_panel_cubit.dart';
import 'skill_detail_view.dart';
import 'skill_editor_dialog.dart';
import 'skills_bench_view.dart';
import 'skills_library_view.dart';

/// O painel de skills da bancada em foco, na coluna à esquerda das bancadas:
/// as abas "Nesta bancada" e "Biblioteca", ou o detalhe de uma skill. Vale
/// para o canvas, o chat e o editor. Esc fecha.
class SkillsPanel extends StatelessWidget {
  const SkillsPanel({
    required this.panel,
    required this.benchName,
    this.benchColor,
    this.projectName,
    this.agentStatus,
    super.key,
  });

  /// O ponto de estado de cada agente no detalhe (do canvas, pela casca).
  final Widget Function(String node)? agentStatus;

  static const width = 380.0;

  final SkillsPanelState panel;
  final String benchName;
  final Color? benchColor;
  final String? projectName;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): context
            .read<SkillsPanelCubit>()
            .hide,
      },
      child: Focus(
        // Aberto pelo botão, o foco vem para cá: o Esc fecha sem um clique
        // antes dentro do painel.
        autofocus: true,
        child: SizedBox(
          width: width,
          // Fixo ao lado das bancadas: superfície sólida, como elas.
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.eg.graphite,
              borderRadius: BorderRadius.circular(EgeonRadius.lg),
              border: Border.all(color: context.eg.lineSubtle),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(EgeonRadius.lg),
              child: BlocBuilder<SkillsCubit, SkillsState>(
                builder: (context, skills) => switch (skills) {
                  SkillsWaiting() => const Center(child: Spinner()),
                  SkillsShown(:final board) => _content(context, board),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, SkillsBoard board) {
    final panelCubit = context.read<SkillsPanelCubit>();
    void edit(String name) =>
        unawaited(showSkillEditor(context, name: name, benchName: benchName));
    return switch (panel) {
      SkillsPanelDetail(:final name) => SkillDetailView(
        board: board,
        name: name,
        benchName: benchName,
        benchColor: benchColor,
        agentStatus: agentStatus,
        onBack: panelCubit.showBench,
        onEdit: edit,
      ),
      SkillsPanelBench() ||
      SkillsPanelLibrary() ||
      SkillsPanelClosed() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Tabs(
            bench: panel is SkillsPanelBench,
            benchCount: BenchSkills(board).count,
            libraryCount: board.library.length,
            onBench: panelCubit.showBench,
            onLibrary: panelCubit.showLibrary,
            // Com uma skill no ar, o painel só mostra para onde ela vai.
            onClose: context.watch<SkillDragCubit>().state is SkillDragging
                ? null
                : panelCubit.hide,
          ),
          Expanded(
            child: panel is SkillsPanelBench
                ? SkillsBenchView(
                    board: board,
                    benchName: benchName,
                    benchColor: benchColor,
                    onOpen: panelCubit.showDetail,
                  )
                : SkillsLibraryView(
                    board: board,
                    benchColor: benchColor,
                    projectName: projectName,
                    onNew: () => unawaited(
                      showSkillEditor(context, benchName: benchName),
                    ),
                    onOpen: (SkillEntry s) => s.editable
                        ? edit(s.name)
                        : unawaited(showSkillInfo(context, s)),
                  ),
          ),
        ],
      ),
    };
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.bench,
    required this.benchCount,
    required this.libraryCount,
    required this.onBench,
    required this.onLibrary,
    required this.onClose,
  });

  final bool bench;
  final int benchCount;
  final int libraryCount;
  final VoidCallback onBench;
  final VoidCallback onLibrary;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: EgeonColors.overlay6)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s4,
        EgeonSpace.s3 + 2,
        EgeonSpace.s3,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _Tab(
            key: const ValueKey('skills-tab-bench'),
            label: 'Nesta bancada',
            count: benchCount,
            selected: bench,
            onPressed: onBench,
          ),
          const SizedBox(width: EgeonSpace.s5),
          _Tab(
            key: const ValueKey('skills-tab-library'),
            label: 'Biblioteca',
            count: libraryCount,
            selected: !bench,
            onPressed: onLibrary,
          ),
          const Spacer(),
          if (onClose != null)
            Padding(
              padding: const EdgeInsets.only(bottom: EgeonSpace.s1),
              child: IconButton(
                key: const ValueKey('skills-close'),
                icon: EgIcons.x,
                tooltip: 'Fechar',
                compact: true,
                onPressed: onClose!,
              ),
            ),
        ],
      ),
    ),
  );
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.count,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onPressed,
      builder: (context, state) => DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? c.accent : EgeonColors.clear,
              width: EgeonBorder.focus,
            ),
          ),
        ),
        child: Padding(
          // A linha de baixo da aba escolhida come 1 do respiro.
          padding: EdgeInsets.only(
            bottom: selected ? EgeonSpace.s2 + 1 : EgeonSpace.s3 - 2,
          ),
          child: Text.rich(
            TextSpan(
              style: EgeonType.label.copyWith(
                color: selected || state.hovered
                    ? c.textPrimary
                    : c.textSecondary,
              ),
              children: [
                TextSpan(text: '$label '),
                TextSpan(
                  text: '$count',
                  style: EgeonType.monoMeta.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Importada ou do repositório: o core só lê a skill do Egeon, então a janela
/// mostra o que o quadro já traz — nome, descrição e de onde ela vem.
Future<void> showSkillInfo(BuildContext context, SkillEntry skill) {
  final origin = switch (skill.source) {
    SkillSource.imported =>
      'Importada${skill.config == null ? '' : ' de ${skill.config}'}: o CLI '
          'do terminal já a carrega sozinho.',
    SkillSource.repo =>
      'Do repositório da bancada (.claude/skills): o CLI já a carrega '
          'sozinho.',
    SkillSource.egeon => 'Da biblioteca do Egeon.',
  };
  return messageDialog(
    context,
    title: skill.name,
    message: [
      if (skill.description.isNotEmpty) skill.description,
      origin,
      'Só leitura: não se edita, vincula nem desliga pelo Egeon.',
    ].join('\n\n'),
  );
}
