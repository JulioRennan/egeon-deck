import 'dart:async';

import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import 'package:egeon_client/features/skills/domain/repository/skills_repository.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/skill_tile.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';

/// Dar skills a um agente: ele de pé no palco e, embaixo, o que ainda não
/// carrega.
class EquipPage extends StatelessWidget {
  const EquipPage({required this.benchId, required this.agentId, super.key});

  final String benchId;
  final String agentId;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agent = context.select<TeamCubit, ChatParticipantInfo?>(
      (team) => team.state
          .of(benchId)
          .thread
          ?.participants
          .where((p) => p.id == agentId)
          .firstOrNull,
    );
    final who = agent == null ? Persona(agentId) : Persona.of(agent);
    return Screen(
      top: false,
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            // Entra 3 por trás da gaveta, cujos cantos são redondos.
            child: LayoutBuilder(
              builder: (context, box) => OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: box.maxHeight + 3,
                maxHeight: box.maxHeight + 3,
                child: Container(
                  foregroundDecoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: who.tint(c).withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                  child: Stage(
                    glow: who.tint(c),
                    at: const Offset(0.5, 0.78),
                    strength: 0.34,
                    child: Stack(
                      children: [
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Figure(
                              who,
                              size: 256,
                              activity: agent?.activity == 'asking'
                                  ? null
                                  : agent?.activity,
                            ),
                          ),
                        ),
                        Positioned(
                          left: 6,
                          top: MediaQuery.viewPaddingOf(context).top + 3,
                          child: TouchIcon(
                            EgIcons.chevronLeft,
                            key: const ValueKey('back'),
                            label: 'Voltar',
                            color: c.textPrimary,
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.6,
            ),
            padding: EdgeInsets.fromLTRB(16, 8, 16, footerInset(context)),
            decoration: BoxDecoration(
              color: c.carbon,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(EgeonRadius.xl),
              ),
              border: Border(top: BorderSide(color: c.lineStrong)),
            ),
            child: Feed<SkillsBoard>(
              open: () => inject<SkillsRepository>().watch(benchId),
              builder: (context, board) => board == null
                  ? const SizedBox(
                      height: 200,
                      child: Center(child: Spinner(size: 24)),
                    )
                  : _Missing(
                      benchId: benchId,
                      agentId: agentId,
                      name: TextSpan(
                        children: [
                          const TextSpan(text: 'Equipar '),
                          named(agent?.title ?? agentId, who.tint(c)),
                        ],
                      ),
                      board: board,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Missing extends StatefulWidget {
  const _Missing({
    required this.benchId,
    required this.agentId,
    required this.name,
    required this.board,
  });

  final String benchId;
  final String agentId;
  final InlineSpan name;
  final SkillsBoard board;

  @override
  State<_Missing> createState() => _MissingState();
}

class _MissingState extends State<_Missing> {
  final _picked = <String>{};
  var _busy = false;

  Future<void> _add() async {
    setState(() => _busy = true);
    final done = await attempt(context, () async {
      for (final name in _picked) {
        await inject<SkillsRepository>().link(
          widget.benchId,
          name,
          node: widget.agentId,
        );
      }
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) await Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final board = widget.board;
    final has = {
      for (final skill in board.node(widget.agentId)?.effective ?? const [])
        skill.name,
    };
    final missing = [
      for (final skill in board.library)
        if (skill.editable && !has.contains(skill.name)) skill,
    ];
    final count = _picked.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: c.lineStrong,
              borderRadius: BorderRadius.circular(EgeonRadius.full),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text.rich(widget.name, style: TouchType.sheet),
        Text(
          'O que falta no equipamento',
          style: TouchType.hint.copyWith(
            height: 22 / 14,
            color: c.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        Flexible(
          child: SingleChildScrollView(
            clipBehavior: Clip.none,
            child: missing.isEmpty
                ? const EmptyNote(title: 'Ele já carrega todas')
                : SkillTiles([
                    for (final skill in missing)
                      SkillTile(
                        key: ValueKey('add-${skill.name}'),
                        name: skill.name,
                        figure: skillFigure(board, skill.name),
                        global: skill.global,
                        selected: _picked.contains(skill.name),
                        onPressed: () => setState(() {
                          if (!_picked.remove(skill.name)) {
                            _picked.add(skill.name);
                          }
                        }),
                      ),
                  ]),
          ),
        ),
        const SizedBox(height: 16),
        TouchButton(
          tall: true,
          key: const ValueKey('add-skills'),
          label: switch (count) {
            0 => 'Adicionar',
            1 => 'Adicionar 1 skill',
            _ => 'Adicionar $count skills',
          },
          kind: TouchKind.primary,
          loading: _busy,
          onPressed: count == 0 ? null : () => unawaited(_add()),
        ),
      ],
    );
  }
}
