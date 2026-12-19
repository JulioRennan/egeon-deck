import 'package:flutter/widgets.dart';

import '../../../../commons/utils/bench_identity.dart';
import '../../../../commons/widgets/bench_glow.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../core/domain/entities/bench_panels.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/shell_snapshot.dart';
import 'panel_toggles.dart';
import 'top_bar.dart';

/// A moldura de uma bancada à vista (decisão 102). Sozinha na janela, encosta
/// nas bordas com a luz dela por dentro. Na janela dividida, raio 10 e o fio
/// sempre na cor da bancada: forte e com o brilho na divisão em foco, fraco
/// nas outras, sem apagar o conteúdo.
class DivisionFrame extends StatelessWidget {
  const DivisionFrame({
    required this.child,
    required this.colorName,
    required this.split,
    required this.focused,
    super.key,
  });

  final Widget child;
  final String? colorName;
  final bool split;
  final bool focused;

  static const radius = 10.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    if (!split) {
      return DecoratedBox(
        decoration: BoxDecoration(color: c.graphite),
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              child,
              BenchGlow(colorName: colorName, radius: 0),
            ],
          ),
        ),
      );
    }
    final color = BenchIdentity.of(colorName).color(c);
    return DecoratedBox(
      key: ValueKey(focused ? 'division-focused' : 'division'),
      decoration: BoxDecoration(
        color: c.graphite,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (focused) BenchGlow(colorName: colorName, radius: radius),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(
                    color: color.withValues(alpha: focused ? 0.8 : 0.18),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A barra de 40 de uma divisão: `projeto / bancada ⌄`, os painéis dela, o
/// custo e o × que fecha a divisão (a bancada continua aberta).
class DivisionBar extends StatelessWidget {
  const DivisionBar({
    required this.division,
    required this.onPickBench,
    required this.onToggle,
    required this.onClose,
    required this.cost,
    this.onDragStart,
    this.onDragEnd,
    this.shortcuts = false,
    super.key,
  });

  final ShellDivision division;
  final VoidCallback onPickBench;
  final void Function(PanelKind panel, {required bool solo}) onToggle;
  final VoidCallback onClose;
  final Widget cost;
  final ValueChanged<PanelKind>? onDragStart;
  final VoidCallback? onDragEnd;
  final bool shortcuts;

  static const height = 40.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final bench = division.bench;
    return Container(
      height: height,
      padding: const EdgeInsets.only(left: EgeonSpace.s2, right: EgeonSpace.s2),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        spacing: EgeonSpace.s2,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Breadcrumb(
                projectName: division.projectName,
                benchName: bench.name,
                colorName: bench.color,
                onPressed: onPickBench,
              ),
            ),
          ),
          PanelToggles(
            panels: bench.panels,
            attention: division.attention > 0,
            size: 24,
            shortcuts: shortcuts,
            onToggle: onToggle,
            onDragStart: onDragStart,
            onDragEnd: onDragEnd,
          ),
          cost,
          IconButton(
            key: const ValueKey('division-close'),
            icon: EgIcons.x,
            tooltip: 'Fechar divisão',
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
