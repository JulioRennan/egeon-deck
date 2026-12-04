import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';

/// A hora de uma mensagem, no relógio da máquina.
String clockOf(DateTime at) {
  final local = at.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

/// O nome de quem fala, no alto do balão.
TextStyle speakerStyle(Color color) => EgeonType.label.copyWith(
  fontSize: 14,
  fontWeight: FontWeight.w600,
  color: color,
  decoration: TextDecoration.none,
);

/// A meta em mono: hora, custo, comando.
TextStyle metaMono(EgeonColors c, {double size = 12, Color? color}) =>
    EgeonType.monoMeta.copyWith(
      fontSize: size,
      height: size >= 13 ? 20 / 13 : 18 / 12,
      // Dentro do balão `carbon` o `textMuted` some: a meta sobe um degrau.
      color: color ?? c.textSecondary,
      decoration: TextDecoration.none,
    );
