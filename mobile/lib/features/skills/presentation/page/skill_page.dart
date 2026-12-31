import 'dart:async';

import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/skills/domain/entities/node_skills.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import 'package:egeon_client/features/skills/domain/repository/skills_repository.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/footer.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../domain/skill_bench.dart';
import 'skill_form_page.dart';

/// Uma skill: o que ensina e quem a carrega na bancada.
class SkillPage extends StatelessWidget {
  const SkillPage({required this.benchId, required this.name, super.key});

  final String benchId;
  final String name;

  @override
  Widget build(BuildContext context) => Screen(
    bottom: false,
    child: Feed<SkillsBoard>(
      open: () => inject<SkillsRepository>().watch(benchId),
      builder: (context, board) {
        final skill = board?.skill(name);
        if (board != null && skill != null) {
          return _Skill(benchId: benchId, board: board, skill: skill);
        }
        return Column(
          children: [
            ScreenBar(title: name),
            Expanded(
              child: Center(
                child: board == null
                    ? const Spinner(size: 24)
                    : const EmptyNote(title: 'Esta skill saiu da biblioteca'),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _Skill extends StatefulWidget {
  const _Skill({
    required this.benchId,
    required this.board,
    required this.skill,
  });

  final String benchId;
  final SkillsBoard board;
  final SkillEntry skill;

  @override
  State<_Skill> createState() => _SkillState();
}

class _SkillState extends State<_Skill> {
  /// O que se marcou e ainda não foi entregue, por agente.
  final _marks = <String, bool>{};
  var _busy = false;

  String get _name => widget.skill.name;

  bool _carries(NodeSkills node) => node.links.linked.contains(_name);

  Map<String, bool> get _changes => {
    for (final node in widget.board.nodes)
      if (_marks[node.node] case final mark? when mark != _carries(node))
        node.node: mark,
  };

  Future<void> _deliver() async {
    setState(() => _busy = true);
    final skills = inject<SkillsRepository>();
    final done = await attempt(context, () async {
      for (final MapEntry(key: node, value: on) in _changes.entries) {
        await (on ? skills.link : skills.unlink)(
          widget.benchId,
          _name,
          node: node,
        );
      }
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) await Navigator.of(context).maybePop();
  }

  /// Virar global regrava a skill inteira: lê antes para não perder nada dela.
  Future<void> _setGlobal(bool on) => attempt(context, () async {
    final skills = inject<SkillsRepository>();
    final now = await skills.read(_name);
    await skills.save(
      name: _name,
      previous: _name,
      description: now.description,
      global: on,
      files: now.files,
      look: now.look,
    );
  });

  Future<void> _more() => showActions(
    context,
    title: _name,
    actions: [
      (
        icon: EgIcons.edit,
        label: 'Editar…',
        run: () => unawaited(push(context, SkillFormPage(name: _name))),
        danger: false,
      ),
      (
        icon: EgIcons.x,
        label: 'Apagar…',
        run: () => unawaited(_remove()),
        danger: true,
      ),
    ],
  );

  Future<void> _remove() async {
    final sure = await confirm(
      context,
      title: 'Apagar $_name?',
      text: 'Ela sai da biblioteca e de quem a carrega.',
      action: 'Apagar',
    );
    if (!sure || !mounted) return;
    final gone = await attempt(
      context,
      () => inject<SkillsRepository>().delete(_name),
    );
    if (gone && mounted) await Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final skill = widget.skill;
    final figure = skillFigure(widget.board, _name);
    return BlocBuilder<TeamCubit, TeamState>(
      builder: (context, team) {
        final bench = team.org?.bench(widget.benchId);
        final agents = agentsOf(team, widget.benchId);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Stage(
                    glow: figure.color.color(c),
                    at: const Offset(0.5, 0.4),
                    strength: 0.26,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: SkillItem(
                              figure,
                              border: 1.5,
                              surface: c.obsidian,
                              size: 160,
                              global: skill.global,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _name,
                            textAlign: TextAlign.center,
                            style: TouchType.hero,
                          ),
                          Text(
                            skill.description,
                            textAlign: TextAlign.center,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: TouchType.body.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 6,
                  top: 3,
                  child: TouchIcon(
                    EgIcons.chevronLeft,
                    key: const ValueKey('back'),
                    label: 'Voltar',
                    color: c.textPrimary,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
                if (skill.editable)
                  Positioned(
                    right: 6,
                    top: 3,
                    child: TouchIcon(
                      EgIcons.edit,
                      label: 'Editar ou apagar',
                      color: c.textPrimary,
                      onPressed: _more,
                    ),
                  ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                children: [
                  if (!skill.editable)
                    Text(
                      'O próprio CLI carrega esta skill; o Egeon só a mostra.',
                      style: TouchType.hint.copyWith(color: c.textSecondary),
                    )
                  else ...[
                    Section(
                      name: TextSpan(
                        children: [
                          const TextSpan(text: 'Quem carrega na '),
                          if (bench != null) benchSpan(c, bench),
                        ],
                      ),
                      children: ruled(context, [
                        for (final node in widget.board.nodes)
                          _carrier(c, node, agents[node.node]),
                      ]).toList(),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: c.lineSubtle)),
                      ),
                      child: ToggleRow(
                        title: 'Global',
                        detail: 'Vale em todas as bancadas',
                        on: skill.global,
                        onChanged: (on) => unawaited(_setGlobal(on)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (skill.editable)
              Footer(
                note:
                    widget.board.nodes.any(
                      (n) => n.delivery != SkillDelivery.live,
                    )
                    ? 'Vale quando cada terminal reiniciar.'
                    : 'Vale na hora.',
                child: TouchButton(
                  tall: true,
                  key: const ValueKey('deliver'),
                  label: 'Entregar',
                  kind: TouchKind.primary,
                  loading: _busy,
                  onPressed: _changes.isEmpty
                      ? null
                      : () => unawaited(_deliver()),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _carrier(EgeonColors c, NodeSkills node, ChatParticipantInfo? agent) {
    final who = agent == null ? Persona(node.node) : Persona.of(agent);
    final on = _marks[node.node] ?? _carries(node);
    return Semantics(
      checked: on,
      child: ListRow(
        key: ValueKey('carry-${node.node}'),
        semanticLabel: agent?.title ?? node.node,
        leading: RoundFace(who, size: 44, crown: agent?.maestro ?? false),
        name: named(agent?.title ?? node.node, who.tint(c)),
        detail: agent?.description ?? agent?.role,
        trailing: CheckSquare(on: on),
        onPressed: () => setState(() => _marks[node.node] = !on),
      ),
    );
  }
}
