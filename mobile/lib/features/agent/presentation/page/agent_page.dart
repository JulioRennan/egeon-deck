import 'dart:async';

import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_client/features/node/card/domain/entities/card_activity.dart';
import 'package:egeon_ds/commons/utils/card_status.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/doing.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/tool_words.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/footer.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/portrait_stage.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/skill_tile.dart';
import '../../../../commons/widgets/ticking.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../bench/presentation/page/bench_page.dart';
import '../../../chat/presentation/answer_ask.dart';
import '../../../chat/presentation/widgets/permission_card.dart';
import '../../../home/domain/home_board.dart';
import '../../../library/presentation/widgets/model_tag.dart';
import '../../../skills/presentation/page/skill_page.dart';
import '../../../terminal/presentation/page/terminal_page.dart';
import '../cubit/agent_cubit.dart';
import '../stop_agent.dart';
import '../widgets/dials.dart';
import 'agent_settings_page.dart';
import 'equip_page.dart';

/// A ficha de um agente: quem é, o que quer de você, o que carrega e quanto já
/// gastou.
class AgentPage extends StatelessWidget {
  const AgentPage({required this.benchId, required this.agentId, super.key});

  final String benchId;
  final String agentId;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => inject<AgentCubit>((bench: benchId, agent: agentId)),
    child: Screen(
      top: false,
      bottom: false,
      child: BlocBuilder<TeamCubit, TeamState>(
        builder: (context, team) {
          final thread = team.of(benchId).thread;
          final agent = thread?.participants
              .where((p) => p.id == agentId)
              .firstOrNull;
          if (thread == null || agent == null) {
            return SafeArea(
              child: Column(
                children: [
                  const ScreenBar(title: ''),
                  Expanded(
                    child: Center(
                      child: thread == null
                          ? const Spinner(size: 24)
                          : const EmptyNote(title: 'Ele saiu da bancada'),
                    ),
                  ),
                ],
              ),
            );
          }
          return _Sheet(
            benchId: benchId,
            agent: agent,
            request: thread.permissions
                .where((ask) => ask.who == agentId)
                .firstOrNull,
            doing: doing(thread, agentId),
            since: turnStart(thread, agentId),
          );
        },
      ),
    ),
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.benchId,
    required this.agent,
    required this.request,
    required this.doing,
    required this.since,
  });

  final String benchId;
  final ChatParticipantInfo agent;
  final PermissionRequest? request;
  final String? doing;
  final DateTime? since;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final who = Persona.of(agent);
    final about = agent.description ?? agent.role ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PortraitStage(
          who: who,
          activity: agent.activity,
          action: TouchIcon(
            EgIcons.settings,
            key: const ValueKey('agent-settings'),
            label: 'Configurar ${agent.title}',
            color: c.textPrimary,
            onPressed: () => unawaited(
              push(
                context,
                AgentSettingsPage(benchId: benchId, agentId: agent.id),
              ),
            ),
          ),
        ),
        Expanded(
          child: BlocBuilder<AgentCubit, AgentSheet>(
            builder: (context, sheet) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            agent.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TouchType.hero.copyWith(color: who.tint(c)),
                          ),
                          if (about.isNotEmpty)
                            Text(
                              about,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TouchType.body.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: _StatePill(agent),
                    ),
                  ],
                ),
                if (request case final ask?) ...[
                  const SizedBox(height: 16),
                  _ask(context, c, ask),
                ] else if (agent.isWorking) ...[
                  const SizedBox(height: 16),
                  _working(context, c),
                ],
                const SizedBox(height: 16),
                _gear(context, sheet),
                const SizedBox(height: 16),
                _facts(sheet),
                const SizedBox(height: 16),
                ContextBars(percent: sheet.status?.context?.usedPercent),
              ],
            ),
          ),
        ),
        Footer(
          child: ButtonRow([
            TouchButton(
              key: const ValueKey('talk'),
              label: 'Conversar',
              icon: EgIcons.message,
              onPressed: () => unawaited(
                push(context, BenchPage(benchId: benchId, room: agent.id)),
              ),
            ),
            TouchButton(
              key: const ValueKey('open-terminal'),
              label: 'Terminal',
              icon: EgIcons.terminal,
              onPressed: agent.screen == null
                  ? null
                  : () => unawaited(
                      push(
                        context,
                        TerminalPage(
                          benchId: benchId,
                          screen: agent.screen!,
                          who: who,
                          agentId: agent.id,
                          title: agent.title,
                        ),
                      ),
                    ),
            ),
          ]),
        ),
      ],
    );
  }

  Widget _ask(BuildContext context, EgeonColors c, PermissionRequest ask) =>
      Panel(
        radius: EgeonRadius.xl,
        edge: c.attention.withValues(alpha: 0.4),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ask.isQuestion
                          ? ask.questions.first.question
                          : wants(ask.tool),
                      style: TouchType.body,
                    ),
                  ),
                  if (ask.openedAt case final since?)
                    TickingClock(since, color: c.attention),
                ],
              ),
              if (ask.isQuestion)
                TouchButton(
                  label: 'Responder',
                  kind: TouchKind.primary,
                  onPressed: () => unawaited(
                    push(context, BenchPage(benchId: benchId, room: agent.id)),
                  ),
                )
              else ...[
                if (ask.summary.isNotEmpty) CommandBox(ask.summary),
                AskButtons(
                  request: ask,
                  onAnswer: ({answer, answers, choice, other}) =>
                      answerAsk(context, benchId, ask, answer: answer),
                ),
              ],
            ],
          ),
        ),
      );

  /// O design não desenhou quem trabalha: é o cartão do pedido, com o parar.
  Widget _working(BuildContext context, EgeonColors c) => Panel(
    radius: EgeonRadius.xl,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              doing ?? agent.status,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TouchType.hint,
            ),
          ),
          if (since case final since?)
            TickingClock(since, color: c.textSecondary),
          TouchIcon(
            EgIcons.octagon,
            key: const ValueKey('stop-agent'),
            label: 'Parar o que ${agent.title} está fazendo',
            color: c.danger,
            onPressed: () => unawaited(stopAgent(context, benchId, agent)),
          ),
        ],
      ),
    ),
  );

  Widget _gear(BuildContext context, AgentSheet sheet) {
    final c = context.eg;
    final board = sheet.skills;
    final skills = board?.node(agent.id)?.effective ?? const [];
    // O nome comprido alarga a coluna dele, em vez de encostar no vizinho.
    Widget slot(String name, Widget child) => ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 76, maxWidth: 120),
      child: Column(
        children: [
          child,
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TouchType.tiny.copyWith(color: c.textSecondary),
            ),
          ),
        ],
      ),
    );
    return Section(
      title: 'Equipamento',
      gap: 10,
      children: [
        // A coluna de 76 centra um item de 60: o recuo o alinha à margem.
        SizedBox(
          height: 82,
          child: OverflowBox(
            maxWidth: MediaQuery.sizeOf(context).width,
            child: ListView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (final skill in skills)
                  Semantics(
                    button: true,
                    label: skill.name,
                    child: GestureDetector(
                      onTap: () => unawaited(
                        push(
                          context,
                          SkillPage(benchId: benchId, name: skill.name),
                        ),
                      ),
                      child: slot(
                        skill.name,
                        BoxedSkill(
                          skillFigure(board!, skill.name),
                          size: 60,
                          global: board.skill(skill.name)?.global ?? false,
                        ),
                      ),
                    ),
                  ),
                slot(
                  '',
                  AddSlot(
                    key: const ValueKey('equip'),
                    size: 60,
                    label: 'Equipar ${agent.title}',
                    onPressed: board == null
                        ? null
                        : () => unawaited(
                            push(
                              context,
                              EquipPage(benchId: benchId, agentId: agent.id),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _facts(AgentSheet sheet) {
    final spent = sheet.usage
        ?.where((row) => row.name == agent.title || row.name == agent.id)
        .firstOrNull;
    final status = sheet.status;
    return Row(
      children: [
        Expanded(
          flex: 13,
          child: FactBox(
            label: 'Modelo',
            child: ModelTag(
              cli: sheet.cli,
              model: status?.modelTitle ?? '…',
              logo: 16,
              style: TouchType.button,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 10,
          child: FactBox(
            label: 'Esforço',
            child: Text(status == null ? '…' : effortText(status)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 10,
          child: FactBox(
            label: 'Gasto',
            child: Text(
              spent?.amount ?? 'US\$ 0,00',
              style: TouchType.mono(
                14,
                20,
              ).copyWith(fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ],
    );
  }
}

/// O estado numa pílula, na cor dele.
class _StatePill extends StatelessWidget {
  const _StatePill(this.agent);

  final ChatParticipantInfo agent;

  @override
  Widget build(BuildContext context) {
    final color = cardStatusColor(
      context.eg,
      cardStatus(CardActivity(state: agent.activity)),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(EgeonRadius.full),
      ),
      child: Text(switch (agent.activity) {
        'starting' => 'Abrindo',
        'working' => 'Trabalhando',
        'waiting' => 'Terminou',
        'asking' => 'Precisa de você',
        'background' => 'Em segundo plano',
        'awaiting' => 'Aguardando',
        'retrying' => 'Tentando de novo',
        'failed' => 'Falhou',
        'dead' => 'Fechado',
        _ => 'Pronto',
      }, style: TouchType.label.copyWith(color: color)),
    );
  }
}
