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

/// Um painel da bancada com o cabeçalho escondido (decisão 102): com o
/// ponteiro na borda de cima do painel, a faixa desce por cima do conteúdo;
/// arrastá-la leva o painel para outra borda, como o ícone do cabeçalho da
/// janela, e o × o fecha. Sai quando o ponteiro deixa a faixa. Com [enabled]
/// falso (o único aberto, ou um arrasto em curso) ela não aparece.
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

  /// A faixa sensível no alto do painel.
  static const edge = 24.0;
  static const height = 30.0;

  @override
  State<PanelHover> createState() => _PanelHoverState();
}

class _PanelHoverState extends State<PanelHover> {
  bool _open = false;

  void _set(bool open) {
    if (_open != open) setState(() => _open = open);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _open && widget.enabled;
    final motion = egDuration(context, EgeonMotion.fast);
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (widget.enabled)
          Positioned(
            key: ValueKey('panel-edge-${widget.panel.wire}'),
            top: 0,
            left: 0,
            right: 0,
            height: PanelHover.edge,
            // Sem gesto nem opacidade: o clique passa ao conteúdo embaixo.
            child: MouseRegion(opaque: false, onEnter: (_) => _set(true)),
          ),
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
                  onExit: (_) => _set(false),
                  child: _Header(
                    key: ValueKey('panel-header-${widget.panel.wire}'),
                    panel: widget.panel,
                    onDragStart: () {
                      _set(false);
                      widget.onDragStart();
                    },
                    onDragEnd: widget.onDragEnd,
                    onClose: widget.onClose,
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
    return Container(
      padding: const EdgeInsets.only(left: EgeonSpace.s2, right: EgeonSpace.s1),
      decoration: BoxDecoration(
        color: c.carbon,
        border: Border(bottom: BorderSide(color: c.line)),
        boxShadow: EgeonShadow.raised,
      ),
      child: Row(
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
                    const SizedBox(width: EgeonSpace.s2),
                    Flexible(
                      child: Text(
                        'Arraste para trocar de lugar',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: EgeonType.label.copyWith(color: c.textMuted),
                      ),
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
