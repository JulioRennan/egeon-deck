part of 'panel_drag_cubit.dart';

sealed class PanelDragState {
  const PanelDragState();
}

final class PanelDragIdle extends PanelDragState {
  const PanelDragIdle();
}

/// [panel] da bancada [benchId] em arrasto; [slot] é a posição acesa (0 a
/// borda esquerda, o número de abertos a direita).
final class PanelDragging extends PanelDragState {
  const PanelDragging({required this.benchId, required this.panel, this.slot});

  final String benchId;
  final PanelKind panel;
  final int? slot;
}

/// O cabeçalho de [panel] da bancada [benchId] em arrasto; [target] é o
/// painel aceso, com que ele troca de lugar ao soltar.
final class PanelSwapping extends PanelDragState {
  const PanelSwapping({
    required this.benchId,
    required this.panel,
    this.target,
  });

  final String benchId;
  final PanelKind panel;
  final PanelKind? target;
}
