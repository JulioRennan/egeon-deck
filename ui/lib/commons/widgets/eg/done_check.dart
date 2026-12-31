import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import 'eg_icon.dart';

/// O selo de "terminou" (o mesmo do retrato no topo do chat): um check no
/// círculo verde. Parado: o pulso que havia aqui repintava a 30 quadros por
/// segundo até alguém abrir a bancada, e terminar não é um chamado.
class DoneCheck extends StatelessWidget {
  const DoneCheck({this.size = 14, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.success, shape: BoxShape.circle),
      child: EgIcon.scaled(
        EgIcons.check,
        dimension: size * 0.64,
        bold: true,
        color: c.graphite,
      ),
    );
  }
}
