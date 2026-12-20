import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/domain/entities/bench_panels.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'panel_toggles.dart';

/// Um painel da bancada com o cabeçalho que só aparece com o ponteiro em cima
/// dele (decisão 102): arrastar o cabeçalho leva o painel para outra borda,
/// como o ícone do cabeçalho da janela, e o × o fecha. Com [enabled] falso
/// (o único aberto, ou um arrasto em curso) o cabeçalho não aparece.
class PanelHover extends StatefulWidget {
  const PanelHover({
    required this.panel,
    required this.enabled,
    required this.onDragStart,
    required this.onDragEnd,
    required this.onClose,
    required this.child,
    super.key,
  });

  final PanelKind panel;
  final bool enabled;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;
  final VoidCallback onClose;
  final Widget child;

  @override
  State<PanelHover> createState() => _PanelHoverState();
}

class _PanelHoverState extends State<PanelHover> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final shown = _hover && widget.enabled;
    return MouseRegion(
      opaque: false,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned(
            top: EgeonSpace.s1,
            left: 0,
            right: 0,
            child: Center(
              child: AnimatedOpacity(
                opacity: shown ? 1 : 0,
                duration: egDuration(context, EgeonMotion.fast),
                child: IgnorePointer(
                  ignoring: !shown,
                  child: _Header(
                    key: ValueKey('panel-header-${widget.panel.wire}'),
                    panel: widget.panel,
                    onDragStart: widget.onDragStart,
                    onDragEnd: widget.onDragEnd,
                    onClose: widget.onClose,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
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
    return Container(
      height: 26,
      padding: const EdgeInsets.only(left: EgeonSpace.s1),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
        border: Border.all(color: c.lineStrong),
        boxShadow: EgeonShadow.raised,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Arraste para trocar de lugar',
            child: Draggable<PanelKind>(
              key: ValueKey('panel-grab-${panel.wire}'),
              data: panel,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              onDragStarted: onDragStart,
              onDragEnd: (_) => onDragEnd(),
              feedback: _DragFeedback(panel),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s1),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: EgeonSpace.s1,
                  children: [
                    EgIcon(_grip, size: 14, color: c.textMuted),
                    EgIcon(
                      PanelToggles.iconOf(panel),
                      size: 14,
                      color: c.textSecondary,
                    ),
                    Text(
                      panel.label,
                      style: EgeonType.label.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Fechar ${panel.label.toLowerCase()}',
            child: Pressable(
              key: ValueKey('panel-close-${panel.wire}'),
              onPressed: onClose,
              semanticLabel: 'Fechar ${panel.label.toLowerCase()}',
              builder: (context, s) => Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: s.hovered ? EgeonColors.overlay6 : EgeonColors.clear,
                  borderRadius: BorderRadius.circular(EgeonRadius.sm),
                ),
                child: EgIcon(
                  EgIcons.x,
                  size: 12,
                  color: s.hovered ? c.textPrimary : c.textMuted,
                ),
              ),
            ),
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
