import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/counter.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/domain/entities/organization.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../duo/domain/entities/duo.dart';
import '../../../duo/domain/entities/duo_board.dart';
import '../../../duo/presentation/cubit/duo_screen_cubit.dart';
import '../../../duo/presentation/cubit/duos_cubit.dart';
import '../../../duo/presentation/widgets/duo_face.dart';
import '../../../duo/presentation/widgets/duo_menu_section.dart';
import '../../../duo/presentation/widgets/duo_words.dart';
import '../../../tabs/domain/entities/workbench_tab.dart';
import 'bench_rail.dart';

/// Os Duos no menu recolhido (decisão 148): uma pastilha por Duo, com o rosto
/// e as teclas das bancadas dele. Sem nenhum, o ovo cria o primeiro.
class DuoRail extends StatelessWidget {
  const DuoRail({
    required this.onOpen,
    required this.onBench,
    required this.onCreate,
    super.key,
  });

  final ValueChanged<String> onOpen;
  final ValueChanged<String> onBench;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DuosCubit>().state;
    if (state is DuosWaiting) return const SizedBox.shrink();
    final board = state.board;
    final onScreen = context.watch<DuoScreenCubit>().state.duo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: EgeonSpace.s2,
      children: [
        if (board.duos.isEmpty)
          _Key(
            key: const ValueKey('rail-duo-create'),
            label: 'Criar um Duo',
            onPressed: onCreate,
            child: const DuoEmblem.egg(),
          ),
        for (final duo in board.duos)
          _Pill(
            duo: duo,
            board: board,
            selected: duo.id == onScreen,
            // Com o Duo na tela, a bancada de trás não está à vista.
            benchInFront: onScreen == null,
            onOpen: () => onOpen(duo.id),
            onBench: onBench,
          ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.duo,
    required this.board,
    required this.selected,
    required this.benchInFront,
    required this.onOpen,
    required this.onBench,
  });

  final Duo duo;
  final DuoBoard board;
  final bool selected;
  final bool benchInFront;
  final VoidCallback onOpen;
  final ValueChanged<String> onBench;

  @override
  Widget build(BuildContext context) {
    final color = duoColor(duo.profile.face);
    final benches = <OrgBench>[
      for (final job in duoMenuJobs(duo)) ?board.benchOf(job),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: EgeonColors.overlay4,
        borderRadius: BorderRadius.circular(EgeonRadius.lg),
        border: Border.all(color: color.withValues(alpha: 0.33)),
      ),
      child: Padding(
        // 4 de respiro menos o fio, para as teclas caírem na mesma coluna.
        padding: const EdgeInsets.all(EgeonSpace.s1 - EgeonBorder.hairline),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                _Key(
                  key: ValueKey('rail-duo-${duo.id}'),
                  label: '${duo.name} · ${duoSummary(duo)}',
                  tint: selected ? color : null,
                  onPressed: onOpen,
                  child: DuoFace(duo),
                ),
                if (duo.waiting > 0)
                  Positioned(
                    right: -6,
                    top: -6,
                    child: IgnorePointer(
                      child: Counter(duo.waiting, tone: CounterTone.attention),
                    ),
                  ),
              ],
            ),
            for (final bench in benches)
              RailBench(
                key: ValueKey('rail-duo-bench-${bench.id}'),
                tab: WorkbenchTab(
                  id: bench.id,
                  name: bench.name,
                  isActive: benchInFront && bench.tabActive,
                  color: bench.color,
                  summary: bench.activity,
                ),
                onPressed: () => onBench(bench.id),
              ),
          ],
        ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.label,
    required this.onPressed,
    required this.child,
    this.tint,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;

  /// O fundo de quem está na tela.
  final Color? tint;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Pressable(
      onPressed: onPressed,
      semanticLabel: label,
      builder: (context, s) => Container(
        width: EgeonSize.controlMd,
        height: EgeonSize.controlMd,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color:
              tint?.withValues(alpha: 0.15) ??
              (s.hovered ? context.eg.steel : null),
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: child,
      ),
    ),
  );
}
