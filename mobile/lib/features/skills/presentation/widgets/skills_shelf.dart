import 'dart:async';

import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/skills/domain/entities/node_skills.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import 'package:egeon_client/features/skills/domain/repository/skills_repository.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/actor_row.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/skill_tile.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../agent/presentation/page/equip_page.dart';
import '../../../connection/presentation/widgets/lost_computer.dart';
import '../../domain/skill_bench.dart';
import '../page/skill_page.dart';

/// As skills guardadas e, na bancada mais recente, quem carrega o quê.
class SkillsShelf extends StatelessWidget {
  const SkillsShelf({required this.matches, super.key});

  final bool Function(SkillEntry) matches;

  @override
  Widget build(BuildContext context) => BlocBuilder<TeamCubit, TeamState>(
    builder: (context, team) {
      final bench = skillBench(team);
      if (bench == null) {
        return const EmptyNote(
          title: 'Nenhuma skill à vista',
          text: 'Crie uma bancada para ver e entregar skills.',
          child: Cast(),
        );
      }
      return Feed<SkillsBoard>(
        key: ValueKey(bench.id),
        open: () => inject<SkillsRepository>().watch(bench.id),
        builder: (context, board) {
          if (board == null) return const Center(child: Spinner(size: 24));
          final c = context.eg;
          final shown = [
            for (final skill in board.library)
              if (matches(skill)) skill,
          ];
          final agents = agentsOf(team, bench.id);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            children: [
              const LostComputer(),
              if (shown.isEmpty)
                const EmptyNote(
                  title: 'Nenhuma skill',
                  text: 'Uma skill ensina um jeito de trabalhar a quem a leva.',
                ),
              SkillTiles([
                for (final skill in shown)
                  SkillTile(
                    key: ValueKey('skill-${skill.name}'),
                    name: skill.name,
                    figure: skillFigure(board, skill.name),
                    global: skill.global,
                    onPressed: () => unawaited(
                      push(
                        context,
                        SkillPage(benchId: bench.id, name: skill.name),
                      ),
                    ),
                  ),
              ]),
              if (board.nodes.isNotEmpty) ...[
                const SizedBox(height: 22),
                Section(
                  name: TextSpan(
                    children: [
                      const TextSpan(text: 'Na bancada '),
                      benchSpan(c, bench),
                    ],
                  ),
                  gap: 8,
                  children: [
                    for (final node in board.nodes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _Carrier(
                          bench: bench.id,
                          board: board,
                          node: node,
                          agent: agents[node.node],
                        ),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      );
    },
  );
}

class _Carrier extends StatelessWidget {
  const _Carrier({
    required this.bench,
    required this.board,
    required this.node,
    required this.agent,
  });

  final String bench;
  final SkillsBoard board;
  final NodeSkills node;
  final ChatParticipantInfo? agent;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final who = agent == null ? Persona(node.node) : Persona.of(agent!);
    final own = node.links.linked;
    return ActorRow(
      who: who,
      strength: 0.24,
      at: const Offset(0.1, 0.9),
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 0),
      gap: 8,
      child: LayoutBuilder(
        builder: (context, box) {
          // O nome vem antes: num celular estreito mostram-se menos itens.
          final fit = ((box.maxWidth - 44 - 60) / 50).floor().clamp(0, 3);
          return Row(
            children: [
              Expanded(
                child: Text(
                  agent?.title ?? node.node,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: who.tint(c),
                  ),
                ),
              ),
              for (final name in own.take(fit)) ...[
                BoxedSkill(skillFigure(board, name), size: 44),
                const SizedBox(width: 6),
              ],
              if (own.length > fit)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    '+${own.length - fit}',
                    style: TouchType.mono(12).copyWith(color: c.textSecondary),
                  ),
                ),
              AddSlot(
                key: ValueKey('equip-${node.node}'),
                size: 44,
                label: 'Equipar ${agent?.title ?? node.node}',
                onPressed: () => unawaited(
                  push(context, EquipPage(benchId: bench, agentId: node.node)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
