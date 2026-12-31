import 'dart:async';

import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';
import 'package:egeon_client/core/adapters/organization_feed.dart';
import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/doing.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/touch_icons.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../commons/widgets/trouble_view.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../../agent/presentation/page/agent_page.dart';
import '../../../canvas/presentation/widgets/canvas_view.dart';
import '../../../canvas/presentation/widgets/team_sheet.dart';
import '../../../chat/presentation/cubit/chat_cubit.dart';
import '../../../chat/presentation/widgets/cast_strip.dart';
import '../../../chat/presentation/widgets/chat_view.dart';
import '../../../chat/presentation/widgets/people.dart';
import '../../../queue/presentation/cubit/queues_cubit.dart';
import '../../../queue/presentation/widgets/queue_view.dart';
import '../../../usage/presentation/page/usage_page.dart';

enum BenchSide { chat, canvas, queue }

/// Uma bancada por dentro: a conversa, o canvas e a fila.
class BenchPage extends StatelessWidget {
  const BenchPage({
    required this.benchId,
    this.room,
    this.side = BenchSide.chat,
    super.key,
  });

  final String benchId;

  /// O agente com quem se veio falar; nulo, o maestro.
  final String? room;
  final BenchSide side;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (_) => inject<ChatCubit>((bench: benchId, to: room)),
      ),
      BlocProvider(create: (_) => inject<QueuesCubit>(benchId)),
    ],
    child: _Bench(benchId, side),
  );
}

class _Bench extends StatefulWidget {
  const _Bench(this.id, this.side);

  final String id;
  final BenchSide side;

  @override
  State<_Bench> createState() => _BenchState();
}

class _BenchState extends State<_Bench> {
  late var _side = widget.side;

  @override
  Widget build(BuildContext context) => Screen(
    bottom: false,
    child: BlocBuilder<TeamCubit, TeamState>(
      builder: (context, team) {
        final bench = team.org?.bench(widget.id);
        if (bench != null && !bench.live) return _Asleep(bench);
        return BlocConsumer<ChatCubit, ChatState>(
          listener: (context, state) {
            if (state is ChatShown) {
              context.read<QueuesCubit>().follow(state.queues);
            }
          },
          builder: (context, state) {
            final shown = state is ChatShown ? state : null;
            return People(
              agents: shown?.agents ?? const [],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(context, team, bench, shown),
                  const LinkBanner(),
                  Expanded(
                    child: shown == null
                        ? const Center(child: Spinner(size: 24))
                        : switch (_side) {
                            BenchSide.chat => ChatView(shown),
                            BenchSide.queue => QueueView(shown),
                            BenchSide.canvas => _canvas(team, shown),
                          },
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );

  Widget _canvas(TeamState team, ChatShown shown) {
    final thread = team.of(widget.id).thread;
    return CanvasView(
      benchId: widget.id,
      bench: team.org?.bench(widget.id),
      agents: {for (final agent in shown.agents) agent.id: agent},
      onQueue: () => setState(() => _side = BenchSide.queue),
      says: (id) {
        for (final ask in shown.permissions) {
          if (ask.who == id) {
            return ask.isQuestion ? ask.questions.first.question : ask.summary;
          }
        }
        return doing(thread, id) ??
            lastSaid(thread, id) ??
            shown.agent(id)?.description ??
            '';
      },
    );
  }

  Widget _header(
    BuildContext context,
    TeamState team,
    OrgBench? bench,
    ChatShown? shown,
  ) {
    final c = context.eg;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 3, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 10, 0),
              child: Row(
                spacing: 2,
                children: [
                  TouchIcon(
                    EgIcons.chevronLeft,
                    key: const ValueKey('back'),
                    label: 'Voltar',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(child: _title(c, bench, team.of(widget.id).spent)),
                  _tab(BenchSide.chat, EgIcons.message, 'Conversa'),
                  _tab(BenchSide.canvas, TouchIcons.nodes, 'Canvas'),
                  if (promptQueues)
                    BlocBuilder<QueuesCubit, QueuesState>(
                      builder: (context, queues) => _tab(
                        BenchSide.queue,
                        EgIcons.queue,
                        'Fila',
                        count: queues.next.length,
                      ),
                    ),
                ],
              ),
            ),
            if (_side != BenchSide.canvas && shown != null)
              CastStrip(
                agents: shown.agents,
                to: shown.everyone ? null : shown.to.firstOrNull?.id,
                onEveryone: () =>
                    context.read<ChatCubit>().sendTo(ChatCubit.everyone),
                onAgent: (agent) => context.read<ChatCubit>().sendTo(agent.id),
                onSheet: _open,
                onTeam: () => unawaited(
                  showTeam(context, benchId: widget.id, bench: bench),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _open(ChatParticipantInfo agent) => unawaited(
    push(context, AgentPage(benchId: widget.id, agentId: agent.id)),
  );

  Widget _title(EgeonColors c, OrgBench? bench, String? spent) => Pressable(
    key: const ValueKey('bench-usage'),
    semanticLabel: '${bench?.name ?? 'Bancada'}. Ver o consumo',
    onPressed: () => unawaited(push(context, UsagePage(benchId: widget.id))),
    builder: (context, s) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          bench?.name ?? 'Bancada',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TouchType.bar.copyWith(
            color: bench == null ? null : benchColor(c, bench),
          ),
        ),
        Text(
          spent ?? 'sem gasto',
          style: TouchType.mono(12).copyWith(color: c.textSecondary),
        ),
      ],
    ),
  );

  Widget _tab(BenchSide side, EgIconData icon, String label, {int count = 0}) {
    final on = side == _side;
    return Semantics(
      selected: on,
      child: Pressable(
        key: ValueKey('side-${side.name}'),
        semanticLabel: count > 0 ? '$label, $count' : label,
        onPressed: () => setState(() => _side = side),
        builder: (context, s) {
          final c = context.eg;
          final color = on ? c.textPrimary : c.textSecondary;
          return Container(
            height: touchTarget,
            constraints: const BoxConstraints(minWidth: touchTarget),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: on || s.pressed ? c.steelActive : EgeonColors.clear,
              borderRadius: BorderRadius.circular(EgeonRadius.md),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                EgIcon(icon, size: 18, color: color),
                if (count > 0) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$count',
                    style: TouchType.mono(13).copyWith(color: color),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Parada no computador: abrir sobe os terminais dela lá, então é escolha sua.
class _Asleep extends StatefulWidget {
  const _Asleep(this.bench);

  final OrgBench bench;

  @override
  State<_Asleep> createState() => _AsleepState();
}

class _AsleepState extends State<_Asleep> {
  var _waking = false;

  Future<void> _wake() async {
    setState(() => _waking = true);
    await attempt(
      context,
      () => inject<OrganizationFeed>().command('open_workbench', {
        'workbench': widget.bench.id,
      }),
    );
    if (mounted) setState(() => _waking = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenBar(name: Text.rich(benchSpan(c, widget.bench))),
        const LinkBanner(),
        Expanded(
          child: Stage(
            glow: benchColor(c, widget.bench),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: EmptyNote(
                      title: 'Bancada parada',
                      text:
                          'Abrir sobe os terminais dela no computador e a '
                          'mostra na tela de lá.',
                      child: Cast(),
                    ),
                  ),
                  TouchButton(
                    key: const ValueKey('wake-bench'),
                    label: 'Abrir no computador',
                    kind: TouchKind.primary,
                    loading: _waking,
                    onPressed: _wake,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
