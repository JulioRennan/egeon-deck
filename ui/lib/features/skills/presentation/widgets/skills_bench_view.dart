import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/skill_entry.dart';
import '../../domain/entities/skills_board.dart';
import '../cubit/skills_cubit.dart';
import 'bench_skills_grid.dart';
import 'skill_drag.dart';
import 'skill_tiles.dart';

/// O que a bancada tem: o que vale para todos os agentes, o que vale por
/// terminal, e as globais.
class BenchSkills {
  BenchSkills(this.board)
    : shared = board.workbench.linked,
      perNode = {
        for (final n in board.nodes)
          for (final name in n.links.linked)
            if (!board.workbench.linked.contains(name)) name: [],
      },
      globals = [
        for (final s in board.library)
          if (s.global && s.editable) s,
      ] {
    for (final n in board.nodes) {
      for (final name in n.links.linked) {
        perNode[name]?.add(n.node);
      }
    }
  }

  final SkillsBoard board;
  final List<String> shared;

  /// Skill → os agentes que a vinculam.
  final Map<String, List<String>> perNode;
  final List<SkillEntry> globals;

  int get count => shared.length + perNode.length + globals.length;

  /// O que dá para trazer da biblioteca para a bancada inteira.
  List<SkillEntry> get addable => [
    for (final s in board.library)
      if (s.editable && !s.global && !shared.contains(s.name)) s,
  ];
}

/// A aba "Nesta bancada", filtrada pela busca do cabeçalho.
class SkillsBenchView extends StatelessWidget {
  const SkillsBenchView({
    required this.board,
    required this.benchName,
    required this.onOpen,
    this.benchColor,
    this.query = '',
    super.key,
  });

  /// O texto da busca do cabeçalho.
  final String query;

  final SkillsBoard board;
  final String benchName;
  final Color? benchColor;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final bench = BenchSkills(board);
    final agents = [for (final n in board.nodes) n.node];
    final q = query.trim().toLowerCase();
    bool matches(String name) {
      if (q.isEmpty) return true;
      final description = board.skill(name)?.description ?? '';
      return name.contains(q) || description.toLowerCase().contains(q);
    }

    final shared = bench.shared.where(matches).toList();
    final perNode = {
      for (final e in bench.perNode.entries)
        if (matches(e.key)) e.key: e.value,
    };
    final globals = [
      for (final s in bench.globals)
        if (matches(s.name)) s,
    ];
    final none = q.isEmpty ? null : 'Nada com "${query.trim()}".';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              EgeonSpace.s2,
              0,
              EgeonSpace.s2,
              EgeonSpace.s2,
            ),
            children: [
              SkillSectionLabel(
                'Da bancada',
                lead: Text(
                  benchName,
                  style: TextStyle(color: benchColor ?? c.accent),
                ),
                trailing: 'todos os agentes',
                top: _sectionTop,
              ),
              if (shared.isEmpty)
                _Hint(
                  none ?? 'Nenhuma. Adicione abaixo ou solte uma no canvas.',
                ),
              for (final name in shared)
                SkillTile(
                  key: ValueKey('bench-skill-$name'),
                  onPressed: () => onOpen(name),
                  title: SkillName(name),
                  subtitle: Text(
                    agents.isEmpty ? 'nenhum agente ainda' : agents.join(', '),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: EgeonSpace.s1),
                child: SkillAddField(
                  key: const ValueKey('bench-default-add'),
                  label: 'Adicionar à bancada…',
                  emptyLabel: 'Tudo da biblioteca já está na bancada',
                  skills: bench.addable,
                  onPick: (s) => unawaited(
                    linkSkill(context, s.name, to: 'bancada $benchName'),
                  ),
                ),
              ),
              const SkillSectionLabel(
                'Por terminal',
                trailing: 'clique para ver e ajustar',
                top: _sectionTop,
              ),
              if (perNode.isEmpty)
                _Hint(none ?? 'Nenhuma. Solte uma skill num card.'),
              for (final MapEntry(key: name, value: nodes) in perNode.entries)
                SkillTile(
                  key: ValueKey('node-skill-$name'),
                  onPressed: () => onOpen(name),
                  title: SkillName(name),
                  gap: EgeonSpace.s1,
                  subtitle: Wrap(
                    spacing: EgeonSpace.s1,
                    runSpacing: EgeonSpace.s1,
                    children: [for (final n in nodes) NodeTag(n)],
                  ),
                  trailing: const _Chevron(),
                ),
              if (globals.isNotEmpty) ...[
                const SkillSectionLabel(
                  'Globais',
                  trailing: 'desligar nesta bancada',
                  top: _sectionTop,
                ),
                for (final s in globals) _global(context, s),
              ],
              const SkillSectionLabel(
                'Quem tem o quê',
                trailing: 'marque para ligar',
                top: _sectionTop,
              ),
              if (board.nodes.isEmpty)
                const _Hint('Nenhum agente nesta bancada.')
              else
                BenchSkillsGrid(board: board, matches: matches),
            ],
          ),
        ),
        DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: EgeonColors.overlay6)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: EgeonSpace.s4,
              vertical: EgeonSpace.s3,
            ),
            child: _AddFromLibrary(skills: bench.addable, benchName: benchName),
          ),
        ),
      ],
    );
  }

  static const _sectionTop = EgeonSpace.s3 + 2;

  Widget _global(BuildContext context, SkillEntry s) {
    final offHere = board.workbench.off.contains(s.name);
    final offIn = [
      for (final n in board.nodes)
        if (n.links.off.contains(s.name)) n.node,
    ];
    return SkillTile(
      key: ValueKey('global-skill-${s.name}'),
      title: SkillName(s.name, dim: offHere),
      subtitle: offIn.isNotEmpty && !offHere
          ? Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'desligada em '),
                  TextSpan(text: offIn.join(', '), style: EgeonType.monoMeta),
                ],
              ),
            )
          : Text(offHere ? 'desligada nesta bancada' : 'todos os agentes'),
      trailing: Semantics(
        label: '${s.name} nesta bancada',
        child: Toggle(
          key: ValueKey('global-toggle-${s.name}'),
          on: !offHere,
          onChanged: (on) =>
              unawaited(context.read<SkillsCubit>().toggle(s.name, on: on)),
        ),
      ),
    );
  }
}

class _AddFromLibrary extends StatefulWidget {
  const _AddFromLibrary({required this.skills, required this.benchName});

  final List<SkillEntry> skills;
  final String benchName;

  @override
  State<_AddFromLibrary> createState() => _AddFromLibraryState();
}

class _AddFromLibraryState extends State<_AddFromLibrary> {
  final _anchor = GlobalKey();

  void _open() {
    final box = _anchor.currentContext?.findRenderObject();
    if (box is! RenderBox) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    showMenu(
      context,
      anchor: anchor,
      width: box.size.width,
      items: [
        if (widget.skills.isEmpty)
          const MenuItem('Tudo da biblioteca já está aqui'),
        for (final s in widget.skills)
          MenuItem(
            s.name,
            desc: s.description,
            onSelected: () => unawaited(
              linkSkill(context, s.name, to: 'bancada ${widget.benchName}'),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Button(
    key: _anchor,
    label: 'Adicionar da biblioteca',
    icon: EgIcons.plus,
    kind: ButtonKind.secondary,
    onPressed: _open,
  );
}

/// O nome de um agente numa pastilha, mono na cor dele.
class NodeTag extends StatelessWidget {
  const NodeTag(this.node, {this.off = false, this.mark, super.key});

  final String node;

  /// Desligada nele, mas ainda com algo a chegar: apagado e riscado.
  final bool off;

  /// O ponto do que ainda não chegou ao agente, depois do nome.
  final Widget? mark;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.xs),
      ),
      child: SizedBox(
        height: EgeonSpace.s5,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s1 + 2),
          child: Align(
            widthFactor: 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: EgeonSpace.s1,
              children: [
                Text(
                  node,
                  style: EgeonType.monoMeta.copyWith(
                    color: off ? c.textMuted : agentIdentity(node).color(c),
                    decoration: off
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                  ),
                ),
                ?mark,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron();

  @override
  Widget build(BuildContext context) => EgIcon(
    EgIcons.chevronRight,
    size: EgeonSize.iconSm,
    color: context.eg.textSecondary,
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: EgeonSpace.s3 - 2,
      vertical: EgeonSpace.s1,
    ),
    child: Text(
      text,
      style: EgeonType.caption.copyWith(
        color: context.eg.textMuted,
        fontWeight: FontWeight.w400,
      ),
    ),
  );
}
