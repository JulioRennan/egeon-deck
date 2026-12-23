import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/motion.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';

/// A divisória entre dois vizinhos lado a lado (decisão 102): os painéis de
/// uma bancada e as divisões da janela dividida, como os grupos do VS Code.
/// O fio de [line] px no meio da faixa de arrastar ([grab] de cada lado)
/// acende no hover; arrastar redimensiona e o duplo clique ([onReset]) volta
/// ao padrão. Trocar de lugar é arrastar o painel ou a bancada.
class PaneDivider extends StatefulWidget {
  const PaneDivider({
    required this.grab,
    required this.onDrag,
    required this.onDragEnd,
    this.line = 1,
    this.visible = true,
    this.onReset,
    super.key,
  });

  final double grab;

  /// A largura do fio; parado, ele some quando [visible] é falso (o vão entre
  /// as divisões já separa).
  final double line;
  final bool visible;
  final ValueChanged<double> onDrag;
  final VoidCallback onDragEnd;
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
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // A divisória acompanha o ponteiro desde o clique, sem perder a folga
        // até o arrasto engatar.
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
    );
  }
}
