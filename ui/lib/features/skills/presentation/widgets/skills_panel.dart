import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/library_row.dart';
import '../../../../commons/widgets/side_header.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import '../cubit/skill_drag_cubit.dart';
import '../cubit/skills_cubit.dart';
import '../cubit/skills_panel_cubit.dart';
import 'agent_faces.dart';
import 'bench_skills.dart';
import 'bench_skills_dialog.dart';
import 'skill_detail_view.dart';
import 'skill_editor_dialog.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'skill_open.dart';
import 'skill_tiles.dart';
import 'skills_library_view.dart';

/// O painel de skills da bancada em foco, na coluna à esquerda das bancadas: a
/// porta para as skills da bancada e a biblioteca, ou o detalhe de uma skill.
/// Vale para o canvas, o chat e o editor. Esc fecha.
class SkillsPanel extends StatelessWidget {
  const SkillsPanel({
    required this.panel,
    required this.benchName,
    this.benchColor,
    this.faces = const AgentFaces(),
    super.key,
  });

  static const width = 320.0;

  final SkillsPanelState panel;
  final String benchName;
  final Color? benchColor;

  /// Como cada agente aparece, que é do canvas: a casca o monta.
  final AgentFaces faces;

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
              SkillsShown(:final board) => switch (panel) {
                SkillsPanelDetail(:final name) => SkillDetailView(
                  board: board,
                  name: name,
                  benchName: benchName,
                  benchColor: benchColor,
                  agentStatus: faces.status,
                  onBack: context.read<SkillsPanelCubit>().showLibrary,
                  onEdit: (name) => openSkill(context, board, name),
                ),
                SkillsPanelLibrary() || SkillsPanelClosed() => _Library(
                  board: board,
                  benchName: benchName,
                  faces: faces,
                ),
              },
            },
          ),
        ),
      ),
    );
  }
}

/// O cabeçalho das barras ao lado do trilho (título, buscar, nova skill e
/// recolher), a porta da bancada e a lista.
class _Library extends StatefulWidget {
  const _Library({
    required this.board,
    required this.benchName,
    required this.faces,
  });

  final SkillsBoard board;
  final String benchName;
  final AgentFaces faces;

  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  final _query = TextEditingController();
  var _searching = false;
  var _managing = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _toggleSearch() => setState(() {
    _searching = !_searching;
    if (!_searching) _query.clear();
  });

  Future<void> _manage() async {
    setState(() => _managing = true);
    await showBenchSkills(
      context,
      workbenchId: context.read<SkillsCubit>().workbenchId,
      benchName: widget.benchName,
      faces: widget.faces,
    );
    if (mounted) setState(() => _managing = false);
  }

  void _new() => unawaited(
    showSkillEditor(context, figure: freeSkillFigure(widget.board)),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final board = widget.board;
    // Com uma skill no ar, o painel só mostra para onde ela vai.
    final dragging = context.watch<SkillDragCubit>().state is SkillDragging;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 53,
          padding: const EdgeInsets.only(left: 6, right: EgeonSpace.s2),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: EgeonColors.overlay6)),
          ),
          child: Row(
            spacing: EgeonSpace.s05,
            children: [
              Expanded(
                child: _searching
                    ? SideSearchField(
                        key: const ValueKey('skills-search'),
                        query: _query,
                        placeholder: 'Buscar skills',
                        onQuery: (_) => setState(() {}),
                        onClose: _toggleSearch,
                      )
                    : SizedBox(
                        height: SideTabs.height,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Skills',
                              style: EgeonType.label.copyWith(
                                fontWeight: FontWeight.w600,
                                color: c.textPrimary,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              if (!_searching)
                SkillIconButton(
                  key: const ValueKey('skills-search-toggle'),
                  icon: EgIcons.search,
                  tooltip: 'Buscar skills',
                  onPressed: _toggleSearch,
                ),
              SkillIconButton(
                key: const ValueKey('skills-new'),
                icon: EgIcons.plus,
                tooltip: 'Nova skill',
                onPressed: _new,
              ),
              if (!dragging)
                SkillIconButton(
                  key: const ValueKey('skills-close'),
                  icon: sideCollapseIcon,
                  tooltip: 'Recolher skills',
                  onPressed: context.read<SkillsPanelCubit>().hide,
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s2,
            EgeonSpace.s3,
            EgeonSpace.s2,
            EgeonSpace.s1,
          ),
          child: _BenchDoor(
            board: board,
            open: _managing,
            onPressed: () => unawaited(_manage()),
          ),
        ),
        Expanded(
          child: SkillsLibraryView(
            board: board,
            benchName: widget.benchName,
            query: _searching ? _query.text : '',
            onNew: _new,
          ),
        ),
      ],
    );
  }
}

/// "Skills da bancada": os itens em uso nela, e no clique a janela que os
/// distribui pelos agentes.
class _BenchDoor extends StatelessWidget {
  const _BenchDoor({
    required this.board,
    required this.open,
    required this.onPressed,
  });

  /// A janela dela está aberta.
  final bool open;

  final SkillsBoard board;
  final VoidCallback onPressed;

  static const _shown = 8;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final inUse = BenchSkills(board).inUse;
    return Pressable(
      key: const ValueKey('skills-bench-open'),
      onPressed: onPressed,
      semanticLabel: 'Gerenciar as skills da bancada',
      builder: (context, state) => Container(
        padding: const EdgeInsets.all(EgeonSpace.s3),
        decoration: BoxDecoration(
          color: open
              ? c.accent.withValues(alpha: 0.08)
              : state.hovered
              ? c.carbon
              : c.graphite,
          borderRadius: BorderRadius.circular(EgeonRadius.lg),
          border: Border.all(
            color: open
                ? c.accent.withValues(alpha: 0.5)
                : EgeonColors.overlay8,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    'Skills da bancada',
                    style: EgeonType.label.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (inUse.isEmpty)
                    Text('Nenhuma ainda', style: libraryText(context))
                  else
                    Row(
                      spacing: EgeonSpace.s1,
                      children: [
                        for (final name in inUse.take(_shown))
                          SkillItemImage(
                            skillFigure(board, name).item,
                            size: 22,
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Gerenciar',
              style: libraryText(
                context,
              ).copyWith(color: c.accent, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}
