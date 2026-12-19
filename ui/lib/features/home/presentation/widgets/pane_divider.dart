import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';

/// A divisória entre dois vizinhos lado a lado (decisão 102): os painéis de
/// uma bancada e as divisões da janela dividida, como os grupos do VS Code.
/// O fio de [line] px no meio da faixa de arrastar ([grab] de cada lado)
/// acende no hover; arrastar redimensiona, o botão do meio troca os
/// vizinhos e o duplo clique ([onReset]) volta ao padrão.
class PaneDivider extends StatefulWidget {
  const PaneDivider({
    required this.grab,
    required this.onDrag,
    required this.onDragEnd,
    required this.onSwap,
    this.line = 1,
    this.visible = true,
    this.swapLabel = 'Trocar painéis de lugar',
    this.swapKey = 'panel-swap',
    this.onReset,
    super.key,
  });

  final double grab;

  /// A largura do fio; parado, ele some quando [visible] é falso (o vão entre
  /// as divisões já separa).
  final double line;
  final bool visible;
  final String swapLabel;
  final String swapKey;
  final ValueChanged<double> onDrag;
  final VoidCallback onDragEnd;
  final VoidCallback onSwap;
  final VoidCallback? onReset;

  @override
  State<PaneDivider> createState() => _PaneDividerState();
}

class _PaneDividerState extends State<PaneDivider> {
  bool _hover = false;
  bool _held = false;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final lit = _hover || _held;
    final rest = widget.visible ? c.line : EgeonColors.clear;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.resizeColumn,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              // A divisória acompanha o ponteiro desde o clique, sem perder
              // a folga até o arrasto engatar.
              dragStartBehavior: DragStartBehavior.down,
              onDoubleTap: widget.onReset,
              onHorizontalDragStart: (_) => setState(() => _held = true),
              onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
              onHorizontalDragEnd: (_) {
                setState(() => _held = false);
                widget.onDragEnd();
              },
              onHorizontalDragCancel: () {
                setState(() => _held = false);
                widget.onDragEnd();
              },
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: widget.grab,
                    width: widget.line,
                    child: AnimatedContainer(
                      duration: egDuration(context, EgeonMotion.fast),
                      color: lit ? c.accent.withValues(alpha: 0.6) : rest,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Fora do detector: o duplo clique não segura o clique do botão.
          AnimatedOpacity(
            opacity: _hover && !_held ? 1 : 0,
            duration: egDuration(context, EgeonMotion.fast),
            child: IgnorePointer(
              ignoring: !_hover || _held,
              child: OverflowBox(
                maxWidth: 24,
                child: _SwapButton(
                  key: ValueKey(widget.swapKey),
                  label: widget.swapLabel,
                  onPressed: widget.onSwap,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// O botão de 24 do meio da divisória, com só a dica nativa.
class _SwapButton extends StatelessWidget {
  const _SwapButton({required this.label, required this.onPressed, super.key});

  final String label;
  final VoidCallback onPressed;

  static const _icon = EgIconData('swap', [
    EgPath('M4.5 5.5h7M9.5 3.5l2 2-2 2'),
    EgPath('M11.5 10.5h-7M6.5 8.5l-2 2 2 2'),
  ]);

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      tooltip: label,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: label,
        builder: (context, s) => Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.carbon,
            borderRadius: BorderRadius.circular(EgeonRadius.sm),
            border: Border.all(color: s.hovered ? c.lineStrong : c.line),
          ),
          child: EgIcon(
            _icon,
            size: 14,
            color: s.hovered ? c.textPrimary : c.textSecondary,
          ),
        ),
      ),
    );
  }
}
