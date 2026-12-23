part of 'canvas_arrivals_cubit.dart';

/// Quais cards acabaram de chegar e ainda estão realçados.
sealed class CanvasArrivalsState {
  const CanvasArrivalsState();

  bool has(String nodeId);
}

final class NoArrivals extends CanvasArrivalsState {
  const NoArrivals();

  @override
  bool has(String nodeId) => false;
}

final class ArrivalsShown extends CanvasArrivalsState {
  const ArrivalsShown(this.nodes);

  final Set<String> nodes;

  @override
  bool has(String nodeId) => nodes.contains(nodeId);
}
