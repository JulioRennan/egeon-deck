import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';

/// O QR que o core já montou, uma linha de `0` e `1` por fileira. Preto no
/// branco com margem, no tema escuro também: leitor de câmera não lê invertido.
class QrCode extends StatelessWidget {
  const QrCode(this.rows, {this.size = 200, super.key});

  final List<String> rows;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Código para parear o celular',
    image: true,
    child: CustomPaint(size: Size.square(size), painter: _QrPainter(rows)),
  );
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.rows);

  final List<String> rows;

  /// A margem que o padrão pede, em módulos.
  static const _quiet = 4;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10)),
      Paint()..color = EgeonColors.qrLight,
    );
    if (rows.isEmpty) return;
    final step = size.width / (rows.length + 2 * _quiet);
    final dark = Path();
    for (final (y, row) in rows.indexed) {
      for (var x = 0; x < row.length; x++) {
        if (row[x] != '1') continue;
        dark.addRect(
          Rect.fromLTWH((x + _quiet) * step, (y + _quiet) * step, step, step),
        );
      }
    }
    // Sem suavizar: os quadrados vizinhos deixariam um fio claro entre eles.
    canvas.drawPath(
      dark,
      Paint()
        ..color = EgeonColors.qrDark
        ..isAntiAlias = false,
    );
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.rows != rows;
}
