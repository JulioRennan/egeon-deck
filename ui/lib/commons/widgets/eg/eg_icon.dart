import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import 'icon_data.dart';
import 'icon_set.dart';

export 'icon_data.dart';
export 'icon_set.dart' show EgIconSize;

/// Um ícone do app: só contorno, na cor do texto ao redor. O desenho, o traço
/// e os tamanhos vêm do `icons.json` ([EgIconSet]).
class EgIcon extends StatelessWidget {
  const EgIcon(
    this.icon, {
    this.size = EgIconSize.md,
    this.color,
    this.bold = false,
    super.key,
  }) : dimension = null;

  /// Fora dos tamanhos do app: dentro de um selo que tem medida própria, ou
  /// grande, como ilustração.
  const EgIcon.scaled(
    this.icon, {
    required double this.dimension,
    this.color,
    this.bold = false,
    super.key,
  }) : size = EgIconSize.md;

  final EgIconData icon;
  final EgIconSize size;
  final double? dimension;

  /// Sem cor, vale a do texto ao redor (`DefaultTextStyle`), e na falta dela o
  /// `textSecondary`.
  final Color? color;

  /// O traço mais grosso das marcas pequenas sobre cor (o check das caixas).
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final fallback = DefaultTextStyle.of(context).style.color;
    final set = EgIconSet.current;
    final px = dimension ?? set.sizeOf(size).px;
    return CustomPaint(
      size: Size.square(px),
      painter: _IconPainter(
        set.shapeOf(icon),
        color ?? fallback ?? context.eg.textSecondary,
        set.strokeFor(px) * (bold ? set.bold : 1),
        set.grid,
      ),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.shape, this.color, this.stroke, this.grid);

  final EgIconShape? shape;
  final Color color;
  final double stroke;
  final double grid;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = this.shape;
    if (shape == null) return;
    final scale = size.width / grid;
    canvas.scale(scale);
    canvas.drawPath(
      shape.path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * shape.weight / scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.shape != shape ||
      old.color != color ||
      old.stroke != stroke ||
      old.grid != grid;
}
