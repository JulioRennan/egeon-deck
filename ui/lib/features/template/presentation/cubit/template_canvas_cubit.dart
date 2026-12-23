import 'package:flutter/painting.dart' show EdgeInsets;

import '../../../canvas/presentation/cubit/canvas_cubit.dart';

/// O canvas de um template aberto: o mesmo da bancada, sobre a planta. Não se
/// lembra da vista, porque o template abre sempre enquadrado.
class TemplateCanvasCubit extends CanvasCubit {
  TemplateCanvasCubit({
    required super.workbenchId,
    required super.watch,
    required super.saveFrames,
    required super.links,
    required super.removeNode,
    required super.setFocus,
  }) : super(visibleInsets: _bars);

  /// As barras de cima e de baixo, que cobrem o canvas.
  static const _bars = EdgeInsets.only(top: 100, bottom: 72);
}
