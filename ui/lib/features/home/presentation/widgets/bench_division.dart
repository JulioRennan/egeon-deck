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
/// na cor da bancada só em volta do conteúdo, abaixo da [header]: forte e com
/// o brilho na divisão em foco, fraco nas outras, sem apagar o conteúdo.
class DivisionFrame extends StatelessWidget {
  const DivisionFrame({
    required this.child,
    required this.colorName,
    required this.split,
    required this.focused,
    this.header,
    this.beside = false,
    super.key,
  });

  final Widget child;

  /// A barra da divisão, fora da luz da bancada.
  final Widget? header;

  /// Sozinha, com a coluna da barra lateral aberta ao lado: o canto de cima à
  /// esquerda redondo, como a conversa do modo chat.
  final bool beside;

  static const _corner = BorderRadius.only(
    topLeft: Radius.circular(EgeonRadius.lg),
  );
  final String? colorName;
  final bool split;
  final bool focused;

  static const radius = 10.0;

  static const _bottom = BorderRadius.vertical(bottom: Radius.circular(radius));

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    if (!split) {
      final corner = beside ? _corner : BorderRadius.zero;
      return DecoratedBox(
        decoration: BoxDecoration(color: c.graphite, borderRadius: corner),
        child: ClipRRect(
          borderRadius: corner,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?header,
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child,
                    BenchGlow(colorName: colorName, radius: 0, corners: corner),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    final color = BenchIdentity.of(colorName).color(c);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.graphite,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?header,
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  child,
                  if (focused)
                    BenchGlow(
                      colorName: colorName,
                      radius: radius,
                      corners: _bottom,
                    ),
                  // A chave muda com o foco só no fio: numa moldura que
                  // envolve o conteúdo, trocar a chave recriaria canvas,
                  // terminais e páginas a cada clique, e a tela piscava.
                  IgnorePointer(
                    key: ValueKey(focused ? 'division-focused' : 'division'),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: _bottom,
                        border: Border.all(
                          color: color.withValues(alpha: focused ? 0.8 : 0.18),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A barra de uma divisão em arrasto: solta noutra divisão, as duas trocam
/// de lugar, como a aba entre grupos do VS Code.
class DivisionDrag {
  const DivisionDrag(this.benchId);

  final String benchId;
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
    final bar = Container(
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
    // Arrastar a barra leva a bancada a outra divisão; os botões dela seguem
    // respondendo ao clique.
    return Draggable<DivisionDrag>(
      data: DivisionDrag(bench.id),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: _DragChip(
        projectName: division.projectName,
        benchName: bench.name,
        colorName: bench.color,
      ),
      childWhenDragging: Opacity(opacity: 0.5, child: bar),
      child: bar,
    );
  }
}

/// O que segue o ponteiro ao arrastar a barra: o nome da bancada.
class _DragChip extends StatelessWidget {
  const _DragChip({
    required this.projectName,
    required this.benchName,
    required this.colorName,
  });

  final String? projectName;
  final String benchName;
  final String? colorName;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return IgnorePointer(
      child: Container(
        height: DivisionBar.height - EgeonSpace.s2,
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3),
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          border: Border.all(
            color: BenchIdentity.of(colorName).color(c).withValues(alpha: 0.8),
          ),
        ),
        child: Center(
          widthFactor: 1,
          child: Breadcrumb(
            projectName: projectName,
            benchName: benchName,
            colorName: colorName,
            onPressed: () {},
          ),
        ),
      ),
    );
  }
}
