import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/core/domain/entities/workbench_clock.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/usage/domain/entities/usage_view.dart';
import 'package:egeon_client/features/usage/domain/repository/usage_repository.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/segments.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';

import 'package:egeon_client/features/workbench/domain/repository/workbench_repository.dart';

/// O que uma bancada gastou, em dinheiro e em tempo, e com quem.
class UsagePage extends StatefulWidget {
  const UsagePage({required this.benchId, this.byModel = false, super.key});

  final String benchId;
  final bool byModel;

  @override
  State<UsagePage> createState() => _UsagePageState();
}

class _UsagePageState extends State<UsagePage> {
  late var _byModel = widget.byModel;

  Future<void> _reset() async {
    final sure = await confirm(
      context,
      title: 'Zerar o cronômetro?',
      text: 'O tempo desta bancada volta a zero. O gasto continua.',
      action: 'Zerar',
    );
    if (!sure || !mounted) return;
    await attempt(
      context,
      () => inject<WorkbenchRepository>().resetClock(widget.benchId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Screen(
      bottom: false,
      child: BlocBuilder<TeamCubit, TeamState>(
        builder: (context, team) {
          final bench = team.org?.bench(widget.benchId);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ScreenBar(
                title: 'Consumo da bancada',
                subtitle: bench == null ? null : Text.rich(benchSpan(c, bench)),
                actions: [
                  TouchIcon(
                    EgIcons.refresh,
                    label: 'Zerar o cronômetro',
                    onPressed: bench?.clock == null ? null : _reset,
                  ),
                ],
              ),
              Expanded(
                child: Feed<UsageView>(
                  open: () => inject<UsageRepository>().watch(widget.benchId),
                  builder: (context, view) => view == null
                      ? const Center(child: Spinner(size: 24))
                      : _body(c, team, bench, view.panel),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _body(
    EgeonColors c,
    TeamState team,
    OrgBench? bench,
    UsagePanelView? panel,
  ) {
    final clock = bench?.clock ?? const WorkbenchClock();
    final agents = {
      for (final p in team.of(widget.benchId).thread?.participants ?? const [])
        p.title: p as ChatParticipantInfo,
    };
    final rows = _byModel ? panel?.models : panel?.agents;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, footerInset(context)),
      children: [
        Text('Total', style: TouchType.hint.copyWith(color: c.textSecondary)),
        const SizedBox(height: 4),
        Text(
          panel?.totalAmount ?? 'US\$ 0,00',
          style: TouchType.mono(
            36,
            44,
          ).copyWith(fontWeight: FontWeight.w500, color: c.textPrimary),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: _time(
                c,
                EgIcons.hammer,
                c.running,
                'Trabalhando',
                clock.running,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _time(
                c,
                EgIcons.hand,
                c.attention,
                'Esperando você',
                clock.waiting,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Segments(
          items: const [
            (label: 'Por agente', count: null),
            (label: 'Por modelo', count: null),
          ],
          selected: _byModel ? 1 : 0,
          onChanged: (i) => setState(() => _byModel = i == 1),
        ),
        const SizedBox(height: 16),
        if (rows == null || rows.isEmpty)
          const EmptyNote(title: 'Nada gasto ainda')
        else
          ...ruled(context, [
            for (final row in rows)
              _row(c, row, agents[row.name], [
                if (_byModel)
                  for (final spent in panel?.agents ?? const <UsageRow>[])
                    if (spent.tag == row.name)
                      if (agents[spent.name] case final agent?)
                        Persona.of(agent),
              ]),
          ]),
      ],
    );
  }

  Widget _time(
    EgeonColors c,
    EgIconData icon,
    Color color,
    String label,
    double seconds,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          EgIcon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TouchType.hint.copyWith(color: c.textSecondary),
            ),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        WorkbenchClock.format(seconds),
        style: TouchType.mono(20, 22).copyWith(color: c.textPrimary),
      ),
    ],
  );

  Widget _row(
    EgeonColors c,
    UsageRow row,
    ChatParticipantInfo? agent,
    List<Persona> users,
  ) {
    final who = agent == null ? Persona(row.name) : Persona.of(agent);
    final color = _byModel ? c.accent : who.tint(c);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          if (!_byModel) ...[
            RoundFace(who, size: 44),
            const SizedBox(width: 12),
          ] else if (users.isNotEmpty) ...[
            FaceStack(users, size: 36),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: _byModel
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        spacing: 8,
                        children: [
                          Flexible(
                            child: Text(
                              row.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _byModel ? c.textPrimary : color,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (row.tag case final tag?)
                            Text(
                              tag,
                              style: TouchType.small.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      row.amount,
                      style: TouchType.mono(
                        15,
                        22,
                      ).copyWith(color: c.textPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: ColoredBox(
                          color: c.steelActive,
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: row.fraction,
                            child: SizedBox(
                              height: 6,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: color,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      row.detail,
                      style: TouchType.mono(
                        12,
                        22,
                      ).copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
