import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/clock_text.dart';
import '../../../../commons/doing.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/cubits/team_cubit.dart';
import '../../domain/bench_words.dart';
import '../cubit/bench_cast_cubit.dart';

/// Uma bancada na lista: os personagens dela no palco, cada um no que faz
/// agora, e embaixo o nome, o gasto e o que ela quer de você.
class BenchCard extends StatelessWidget {
  const BenchCard({
    required this.bench,
    required this.now,
    required this.onOpen,
    this.offline = false,
    super.key,
  });

  final OrgBench bench;
  final BenchNow now;

  /// O computador sumiu: o que se sabe é da última vez.
  final bool offline;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final color = benchColor(c, bench);
    final says = benchSays(bench, now.thread);
    final text = offline ? 'Última vez: ${inThePast(says.text)}' : says.text;
    final attention = says.tone == BenchTone.attention && !offline;
    final last = lastAt(now.thread);
    return Panel(
      edge: attention ? c.attention.withValues(alpha: 0.4) : null,
      semanticLabel: '${bench.name}. $text',
      onPressed: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (bench.agents > 0)
            Stage(
              glow: color,
              child: BlocProvider(
                key: ValueKey(bench.id),
                create: (_) => inject<BenchCastCubit>(bench.id),
                child: _CastRow(asleep: offline || !bench.live),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 9, 14, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        bench.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TouchType.name.copyWith(color: color),
                      ),
                    ),
                    for (final meta in [
                      ?now.spent,
                      if (last != null) clockText(last),
                    ]) ...[
                      const SizedBox(width: 8),
                      Text(
                        meta,
                        style: TouchType.mono(12)
                            .copyWith(color: c.textSecondary),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.hint.copyWith(
                    color: offline ? c.textSecondary : toneColor(c, says.tone),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Color toneColor(EgeonColors c, BenchTone tone) => switch (tone) {
  BenchTone.attention => c.attention,
  BenchTone.success => c.success,
  BenchTone.quiet => c.textSecondary,
};

class _CastRow extends StatelessWidget {
  const _CastRow({required this.asleep});

  final bool asleep;

  static const _size = 64.0;

  /// Um pouco um atrás do outro, como num retrato de grupo.
  static const _step = _size - 6;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _size + 10,
    child: BlocBuilder<BenchCastCubit, List<CanvasCard>>(
      builder: (context, agents) => LayoutBuilder(
        builder: (context, box) {
          final fit = ((box.maxWidth - 24 - _size) / _step).floor() + 1;
          final shown = agents.take(fit).toList();
          final hidden = agents.length - shown.length;
          return Stack(
            children: [
              for (final (i, agent) in shown.indexed)
                Positioned(
                  left: 12 + _step * i,
                  bottom: 0,
                  child: Figure(
                    Persona(agent.id, avatar: agent.avatar, color: agent.color),
                    size: _size,
                    activity: asleep ? 'idle' : agent.activity.state,
                  ),
                ),
              if (hidden > 0)
                Positioned(
                  right: 12,
                  top: 8,
                  child: Text(
                    '+$hidden',
                    style: TouchType.mono(12)
                        .copyWith(color: context.eg.textSecondary),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
