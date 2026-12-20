import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../core/domain/entities/bench_panels.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'panel_toggles.dart';

/// Um painel da bancada com o cabeçalho escondido (decisão 102): com o
/// ponteiro no cabeçalho da janela ([revealed]), a faixa desce por cima do
/// conteúdo; arrastá-la leva o painel para outra borda, como o ícone do
/// cabeçalho da janela, e o × o fecha. A borda de cima do painel não abre
/// nada: lá moram as abas do editor e da prévia, com o × delas. Com [enabled]
/// falso (o único aberto, ou um arrasto em curso) ela não aparece.
class PanelHover extends StatelessWidget {
  const PanelHover({
    required this.panel,
    required this.enabled,
    required this.revealed,
    required this.onHeader,
    required this.onDragStart,
    required this.onDragEnd,
    required this.onClose,
    required this.child,
    super.key,
  });

  final PanelKind panel;
  final bool enabled;
  final bool revealed;

  /// O ponteiro entrou (true) ou saiu da faixa.
  final ValueChanged<bool> onHeader;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;
  final VoidCallback onClose;
  final Widget child;

  static const height = 48.0;

  @override
  Widget build(BuildContext context) {
    final shown = revealed && enabled;
    final motion = egDuration(context, EgeonMotion.fast);
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: PanelHover.height,
          child: IgnorePointer(
            ignoring: !shown,
            child: AnimatedSlide(
              offset: shown ? Offset.zero : const Offset(0, -1),
              duration: motion,
              curve: Curves.easeOut,
              child: AnimatedOpacity(
                opacity: shown ? 1 : 0,
                duration: motion,
                child: MouseRegion(
                  onEnter: (_) => onHeader(true),
                  onExit: (_) => onHeader(false),
                  child: _Header(
                    key: ValueKey('panel-header-${panel.wire}'),
                    panel: panel,
                    onDragStart: onDragStart,
                    onDragEnd: onDragEnd,
                    onClose: onClose,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.panel,
    required this.onDragStart,
    required this.onDragEnd,
    required this.onClose,
    super.key,
  });

  final PanelKind panel;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;
  final VoidCallback onClose;

  static const _grip = EgIconData('grip', [
    EgRect(5, 3.5, 2, 2, 1),
    EgRect(9, 3.5, 2, 2, 1),
    EgRect(5, 7, 2, 2, 1),
    EgRect(9, 7, 2, 2, 1),
    EgRect(5, 10.5, 2, 2, 1),
    EgRect(9, 10.5, 2, 2, 1),
  ]);

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    // O título e o fundo da barra da divisão e do cabeçalho do chat.
    final title = EgeonType.label.copyWith(
      fontSize: 15,
      height: 20 / 15,
      fontWeight: FontWeight.w600,
      color: c.textPrimary,
    );
    return Container(
      padding: const EdgeInsets.only(left: EgeonSpace.s3, right: EgeonSpace.s2),
      decoration: BoxDecoration(
        color: c.graphite,
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        spacing: EgeonSpace.s2,
        children: [
          Expanded(
            child: Draggable<PanelKind>(
              key: ValueKey('panel-grab-${panel.wire}'),
              data: panel,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              onDragStarted: onDragStart,
              onDragEnd: (_) => onDragEnd(),
              feedback: _DragFeedback(panel),
              child: Container(
                color: EgeonColors.clear,
                alignment: Alignment.centerLeft,
                child: Row(
                  spacing: EgeonSpace.s2,
                  children: [
                    EgIcon(_grip, color: c.textMuted),
                    EgIcon(PanelToggles.iconOf(panel), color: c.textSecondary),
                    Text(panel.label, style: title),
                    Flexible(
                      child: Text(
                        'Arraste sobre outro painel para trocar',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: EgeonType.caption.copyWith(color: c.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            key: ValueKey('panel-close-${panel.wire}'),
            icon: EgIcons.x,
            tooltip: 'Fechar ${panel.label.toLowerCase()}',
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

/// O cartão com o nome do painel que segue o cursor no arrasto.
class _DragFeedback extends StatelessWidget {
  const _DragFeedback(this.panel);

  final PanelKind panel;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Transform.translate(
      offset: const Offset(10, 10),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: EgeonSpace.s3,
          vertical: EgeonSpace.s2,
        ),
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          border: Border.all(color: c.lineStrong),
          boxShadow: EgeonShadow.drag,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: EgeonSpace.s2,
          children: [
            EgIcon(PanelToggles.iconOf(panel), color: c.textPrimary),
            Text(
              panel.label,
              style: EgeonType.label.copyWith(color: c.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}
