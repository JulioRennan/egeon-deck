import 'dart:ui';

import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';

/// Um lugar livre no canvas para quem chega: à direita de todos.
Offset freeCorner(List<CanvasCard> cards) {
  if (cards.isEmpty) return const Offset(40, 40);
  final all = cards
      .map((card) => card.frame)
      .reduce((a, b) => a.expandToInclude(b));
  return Offset(all.right + 60, all.top);
}
