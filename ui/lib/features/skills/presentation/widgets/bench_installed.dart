import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../commons/widgets/library_row.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/skills_cubit.dart';
import 'bench_skills.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'skill_tiles.dart';

/// "+28 do Claude", no pé do agente: as já instaladas costumam ser dezenas e
/// esconderiam as globais e as da bancada. O clique abre a lista, para desligar
/// uma só neste agente.
class InstalledSkillsPill extends StatelessWidget {
  const InstalledSkillsPill({
    required this.node,
    required this.skills,
    required this.height,
    this.wait,
    super.key,
  });

  final String node;
  final List<({String name, bool on})> skills;
  final double height;

  /// Alguma delas ainda não chegou ao agente.
  final SkillWait? wait;

  void _open(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    final cubit = context.read<SkillsCubit>();
    showPopover(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      width: 320,
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s2,
        vertical: EgeonSpace.s3,
      ),
      builder: (_, _) => BlocProvider.value(
        value: cubit,
        child: _InstalledList(node: node),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final on = skills.where((s) => s.on).length;
    final wait = this.wait;
    return Pressable(
      onPressed: () => _open(context),
      semanticLabel: '$on já instaladas no Claude ligadas no $node',
      builder: (context, state) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
        decoration: BoxDecoration(
          color: state.hovered ? c.steel : c.carbon,
          borderRadius: BorderRadius.circular(SkillItem.radiusOf(height)),
          border: Border.all(color: state.hovered ? c.lineHover : c.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Text(
              '${on == 0 ? '0' : '+$on'} do Claude',
              style: libraryText(
                context,
              ).copyWith(color: on == 0 ? c.textMuted : c.textSecondary),
            ),
            if (wait != null) SkillWaitDot(wait),
          ],
        ),
      ),
    );
  }
}

class _InstalledList extends StatelessWidget {
  const _InstalledList({required this.node});

  final String node;

  static const _maxHeight = 360.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    // Do quadro do cubit, e não da pílula: a lista muda com ela aberta.
    final cubit = context.watch<SkillsCubit>();
    final board = cubit.state.board;
    final agent = board?.node(node);
    if (board == null || agent == null) return const SizedBox.shrink();
    final bench = BenchSkills(board);
    final skills = bench.inheritedInstalled(agent);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: EgeonSpace.s05,
            children: [
              Text(
                'Já instaladas no Claude',
                style: EgeonType.label.copyWith(
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
              Text(
                'Desligar vale só para o $node, quando reiniciar o terminal.',
                style: libraryText(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: EgeonSpace.s2),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _maxHeight),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (final s in skills)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: EgeonSpace.s2,
                      vertical: EgeonSpace.s1,
                    ),
                    child: Row(
                      spacing: 10,
                      children: [
                        SkillItem(
                          skillFigure(board, s.name),
                          size: 30,
                          off: !s.on,
                        ),
                        Expanded(
                          child: Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: EgeonType.small.copyWith(
                              color: s.on ? c.textPrimary : c.textSecondary,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                        if (bench.waiting(agent, s.name) case final wait?)
                          SkillWaitDot(wait),
                        Toggle(
                          key: ValueKey('bench-installed-$node-${s.name}'),
                          on: s.on,
                          onChanged: (on) => unawaited(
                            cubit.toggle(s.name, on: on, node: node),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
