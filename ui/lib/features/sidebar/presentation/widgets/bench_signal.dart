import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/done_check.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/hourglass.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/domain/entities/activity_summary.dart';
import '../../../../theme/egeon_colors.dart';
import '../../domain/entities/sidebar_bench.dart';

/// O sinal de uma bancada no menu: um só, o primeiro dos estados que ela tem
/// (pedido, terminou, trabalho, segundo plano), como no menu recolhido. A dica
/// diz todos por extenso.
class BenchSignal extends StatelessWidget {
  const BenchSignal(this.bench, {this.showIdle = false, super.key});

  final SidebarBench bench;

  /// Sem nada a dizer, mostra o ponto de "Pronta" ou "Parada"; na árvore, onde
  /// quase toda linha estaria assim, fica vazio.
  final bool showIdle;

  static const _size = 14.0;

  static String textOf(SidebarBench bench) {
    final states = bench.activity.states;
    return !bench.pathExists
        ? 'caminho não existe — ${bench.path}'
        : bench.removing
        ? 'removendo…'
        : states.isNotEmpty
        ? states.map(bench.activity.label).join(' · ')
        : bench.live
        ? 'Pronta'
        : 'Parada';
  }

  @override
  Widget build(BuildContext context) {
    final glyph = !bench.pathExists
        ? EgIcon.scaled(
            EgIcons.alert,
            dimension: _size,
            color: context.eg.danger,
          )
        : bench.removing
        ? const Spinner(size: 12)
        : switch (bench.activity.states.firstOrNull) {
            BenchState.attention => const StatusDot(
              Status.attention,
              size: StatusDotSize.sm,
              animated: true,
            ),
            BenchState.done => const DoneCheck(size: 12),
            BenchState.preparing ||
            BenchState.working => const Spinner(size: 12),
            BenchState.background => const Hourglass(size: 12),
            null when !showIdle => null,
            null => StatusDot(
              bench.live ? Status.ready : Status.idle,
              size: StatusDotSize.sm,
            ),
          };
    if (glyph == null) return const SizedBox.shrink();
    return Tooltip(
      message: textOf(bench),
      child: SizedBox.square(
        dimension: _size,
        child: Center(child: glyph),
      ),
    );
  }
}
