import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/skill_entry.dart';
import '../../domain/entities/skills_board.dart';
import '../cubit/skill_drag_cubit.dart';
import 'skill_drag.dart';
import 'skill_tiles.dart';

/// A aba "Biblioteca": criar, buscar, e arrastar para um card ou o canvas. As
/// importadas e as do repositório ficam em seções próprias, só para ler.
class SkillsLibraryView extends StatefulWidget {
  const SkillsLibraryView({
    required this.board,
    required this.onNew,
    required this.onOpen,
    this.benchColor,
    this.projectName,
    super.key,
  });

  final SkillsBoard board;

  /// A cor do selo "nesta bancada".
  final Color? benchColor;

  /// O projeto da bancada: o selo das skills do repositório.
  final String? projectName;
  final VoidCallback onNew;

  /// Abrir uma skill: a do Egeon para editar, as outras para ler.
  final ValueChanged<SkillEntry> onOpen;

  @override
  State<SkillsLibraryView> createState() => _SkillsLibraryViewState();
}

class _SkillsLibraryViewState extends State<SkillsLibraryView> {
  var _query = '';

  bool _matches(SkillEntry s) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return s.name.contains(q) || s.description.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final library = widget.board.library.where(_matches).toList();
    final own = [
      for (final s in library)
        if (s.source == SkillSource.egeon) s,
    ];
    final imported = <String, List<SkillEntry>>{};
    for (final s in library) {
      if (s.source == SkillSource.imported) {
        (imported[s.config ?? ''] ??= []).add(s);
      }
    }
    final repo = [
      for (final s in library)
        if (s.source == SkillSource.repo) s,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s4,
            EgeonSpace.s3 + 2,
            EgeonSpace.s4,
            EgeonSpace.s2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Button(
                key: const ValueKey('skills-new'),
                label: 'Nova skill',
                icon: EgIcons.plus,
                kind: ButtonKind.primary,
                onPressed: widget.onNew,
              ),
              const SizedBox(height: EgeonSpace.s3 - 2),
              TextField(
                key: const ValueKey('skills-search'),
                placeholder: 'Buscar skills',
                icon: EgIcons.search,
                onChanged: (text) => setState(() => _query = text),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
            children: [
              const SkillSectionLabel('Biblioteca', top: EgeonSpace.s2),
              if (own.isEmpty)
                _Empty(
                  _query.isEmpty
                      ? 'Nenhuma skill ainda. Crie a primeira em "Nova skill".'
                      : 'Nada com "$_query".',
                ),
              for (final s in own)
                SkillDraggable(
                  key: ValueKey('skill-${s.name}'),
                  name: s.name,
                  child: _row(context, s, draggable: true),
                ),
              for (final MapEntry(key: config, value: skills)
                  in imported.entries) ...[
                SkillSectionLabel(
                  config.isEmpty ? 'Importadas' : 'Importadas · $config',
                ),
                for (final s in skills) _row(context, s),
              ],
              if (repo.isNotEmpty) ...[
                const SkillSectionLabel('Do repositório · só leitura'),
                for (final s in repo) _row(context, s),
              ],
            ],
          ),
        ),
        BlocBuilder<SkillDragCubit, SkillDragState>(
          builder: (context, drag) =>
              _Footer(dragging: drag is SkillDragging, color: c.textSecondary),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, SkillEntry s, {bool draggable = false}) {
    final c = context.eg;
    final (mark, tone) = _mark(s);
    final repo = s.source == SkillSource.repo;
    return SkillTile(
      key: draggable ? null : ValueKey('skill-${s.name}'),
      onPressed: () => widget.onOpen(s),
      padding: SkillTile.libraryPadding,
      leading: Padding(
        padding: const EdgeInsets.only(top: EgeonSpace.s05),
        child: Text(
          '⋮⋮',
          style: EgeonType.body.copyWith(
            color: draggable ? c.textDisabled : EgeonColors.clear,
            height: 1,
          ),
        ),
      ),
      title: Row(
        children: [
          Expanded(child: SkillName(s.name, dim: tone == SkillMarkTone.muted)),
          const SizedBox(width: EgeonSpace.s2),
          SkillMark(mark, tone: tone, color: widget.benchColor),
        ],
      ),
      // A do repositório diz de onde vem: a pasta dela no projeto.
      subtitle: Text(
        repo
            ? '.claude/skills/${s.name} · vale pelo repositório.'
            : s.description,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  (String, SkillMarkTone) _mark(SkillEntry s) {
    final board = widget.board;
    switch (s.source) {
      case SkillSource.repo:
        return (
          switch (widget.projectName) {
            final project? when project.isNotEmpty => 'projeto $project',
            _ => 'repositório',
          },
          SkillMarkTone.neutral,
        );
      case SkillSource.imported:
        return (s.global ? 'global' : 'importada', SkillMarkTone.neutral);
      case SkillSource.egeon:
        if (s.global) return ('global', SkillMarkTone.neutral);
        if (board.workbench.linked.contains(s.name)) {
          return ('nesta bancada', SkillMarkTone.accent);
        }
        final nodes = [
          for (final n in board.nodes)
            if (n.links.linked.contains(s.name)) n.node,
        ];
        if (nodes.isNotEmpty) {
          return ('em ${nodes.join(', ')}', SkillMarkTone.accent);
        }
        return switch (s.elsewhere) {
          [] => ('sem vínculo', SkillMarkTone.muted),
          [final one] => (one, SkillMarkTone.neutral),
          [final first, ...final rest] => (
            '$first +${rest.length}',
            SkillMarkTone.neutral,
          ),
        };
    }
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: EgeonSpace.s3 - 2,
      vertical: EgeonSpace.s2,
    ),
    child: Text(
      text,
      style: EgeonType.small.copyWith(color: context.eg.textMuted),
    ),
  );
}

/// O pé da aba: como levar uma skill; durante o arrasto, o que cada lugar faz.
class _Footer extends StatelessWidget {
  const _Footer({required this.dragging, required this.color});

  final bool dragging;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.caption.copyWith(
      color: color,
      fontWeight: FontWeight.w400,
    );
    return DecoratedBox(
      key: const ValueKey('skills-library-footer'),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: EgeonColors.overlay6)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: EgeonSpace.s4,
          vertical: dragging ? EgeonSpace.s3 + 2 : EgeonSpace.s3,
        ),
        child: dragging
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: EgeonSpace.s1 + 2,
                children: [
                  Text(
                    'Ao soltar',
                    style: style.copyWith(color: c.textPrimary),
                  ),
                  Text('Num card: vale só para aquele terminal.', style: style),
                  Text('No canvas: vale para a bancada inteira.', style: style),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: EgIcon(
                      EgIcons.drop,
                      size: EgeonSize.icon,
                      color: color,
                    ),
                  ),
                  const SizedBox(width: EgeonSpace.s3 - 2),
                  Expanded(
                    child: Text(
                      'Arraste uma skill para um card (só aquele terminal) ou '
                      'para o canvas (a bancada inteira).',
                      style: style,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
