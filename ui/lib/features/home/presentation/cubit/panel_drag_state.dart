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
