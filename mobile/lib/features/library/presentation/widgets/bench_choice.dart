import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../core/adapters/injector.dart';
import '../../../benches/presentation/cubit/bench_cast_cubit.dart';

/// Uma bancada que se pode escolher, com quem já está nela.
class BenchChoice extends StatelessWidget {
  const BenchChoice({
    required this.bench,
    required this.on,
    required this.onPressed,
    super.key,
  });

  final OrgBench bench;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: Pressable(
        key: ValueKey('pick-${bench.id}'),
        semanticLabel: bench.name,
        onPressed: onPressed,
        builder: (context, s) => Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: s.pressed ? c.steel : c.carbon,
            borderRadius: BorderRadius.circular(EgeonRadius.lg),
            border: Border.all(color: on ? c.accent : c.line),
          ),
          foregroundDecoration: on
              ? BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(EgeonRadius.lg),
                )
              : null,
          child: Row(
            children: [
              RadioDot(on: on),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  bench.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: benchColor(c, bench),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              BlocProvider(
                create: (_) => inject<BenchCastCubit>(bench.id),
                child: BlocBuilder<BenchCastCubit, List<CanvasCard>>(
                  builder: (context, agents) => FaceStack([
                    for (final a in agents)
                      Persona(a.id, avatar: a.avatar, color: a.color),
                  ], surface: c.carbon),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
