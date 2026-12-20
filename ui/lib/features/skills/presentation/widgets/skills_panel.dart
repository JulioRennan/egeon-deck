import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../commons/widgets/side_header.dart';
import '../../../../theme/egeon_tokens.dart';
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
          // O fundo e a moldura são de quem o põe ao lado das bancadas.
          child: BlocBuilder<SkillsCubit, SkillsState>(
            builder: (context, skills) => switch (skills) {
              SkillsWaiting() => const Center(child: Spinner()),
              SkillsShown(:final board) => _content(context, board),
            },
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
      SkillsPanelClosed() => _Tabbed(
        board: board,
        bench: panel is SkillsPanelBench,
        benchName: benchName,
        benchColor: benchColor,
        projectName: projectName,
        onEdit: edit,
      ),
    };
  }
}

/// As abas e o conteúdo delas, com o cabeçalho das barras ao lado do trilho
/// (o mesmo da de bancadas): as abas, buscar (na Biblioteca), nova skill e
/// recolher.
class _Tabbed extends StatefulWidget {
  const _Tabbed({
    required this.board,
    required this.bench,
    required this.benchName,
    required this.onEdit,
    this.benchColor,
    this.projectName,
  });

  final SkillsBoard board;
  final bool bench;
  final String benchName;
  final Color? benchColor;
  final String? projectName;
  final ValueChanged<String> onEdit;

  @override
  State<_Tabbed> createState() => _TabbedState();
}

class _TabbedState extends State<_Tabbed> {
  final _query = TextEditingController();
  var _searching = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _toggleSearch() => setState(() {
    _searching = !_searching;
    if (!_searching) _query.clear();
  });

  @override
  Widget build(BuildContext context) {
    final panelCubit = context.read<SkillsPanelCubit>();
    final board = widget.board;
    // A busca é da Biblioteca: na outra aba ela some.
    final searching = _searching && !widget.bench;
    // Com uma skill no ar, o painel só mostra para onde ela vai.
    final dragging = context.watch<SkillDragCubit>().state is SkillDragging;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SideHeaderBar(
          children: [
            Expanded(
              child: searching
                  ? SideSearchField(
                      key: const ValueKey('skills-search'),
                      query: _query,
                      placeholder: 'Buscar skills',
                      onQuery: (_) => setState(() {}),
                      onClose: _toggleSearch,
                    )
                  : SideTabs(
                      semanticLabel: 'Skills',
                      width: 116,
                      selected: widget.bench ? 0 : 1,
                      onSelect: (i) => i == 0
                          ? panelCubit.showBench()
                          : panelCubit.showLibrary(),
                      tabs: [
                        SideTab(
                          key: const ValueKey('skills-tab-bench'),
                          label: 'Nesta bancada',
                          count: BenchSkills(board).count,
                        ),
                        SideTab(
                          key: const ValueKey('skills-tab-library'),
                          label: 'Biblioteca',
                          count: board.library.length,
                        ),
                      ],
                    ),
            ),
            const SizedBox(width: EgeonSpace.s1),
            if (!widget.bench && !searching) ...[
              SideHeaderButton(
                key: const ValueKey('skills-search-toggle'),
                icon: EgIcons.search,
                tooltip: 'Buscar skills',
                onPressed: _toggleSearch,
              ),
              const SizedBox(width: EgeonSpace.s1),
            ],
            SideHeaderButton(
              key: const ValueKey('skills-new'),
              icon: EgIcons.plus,
              iconSize: 14,
              tooltip: 'Nova skill',
              onPressed: () => unawaited(
                showSkillEditor(context, benchName: widget.benchName),
              ),
            ),
            if (!dragging) ...[
              const SizedBox(width: EgeonSpace.s1),
              SideHeaderButton(
                key: const ValueKey('skills-close'),
                icon: sideCollapseIcon,
                tooltip: 'Recolher skills',
                onPressed: panelCubit.hide,
              ),
            ],
          ],
        ),
        Expanded(
          child: widget.bench
              ? SkillsBenchView(
                  board: board,
                  benchName: widget.benchName,
                  benchColor: widget.benchColor,
                  onOpen: panelCubit.showDetail,
                )
              : SkillsLibraryView(
                  board: board,
                  query: searching ? _query.text : '',
                  benchColor: widget.benchColor,
                  projectName: widget.projectName,
                  onOpen: (SkillEntry s) => s.editable
                      ? widget.onEdit(s.name)
                      : unawaited(showSkillInfo(context, s)),
                ),
        ),
      ],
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
