import 'dart:ui';

/// Para onde o formulário vai: um nó de uma bancada ou um componente.
sealed class NodeFormTarget {
  const NodeFormTarget();

  /// Muda o que já existe, em vez de criar.
  bool get editing;
}

/// Um terminal da bancada: o nó em edição ([nodeId]) ou, sem ele, um novo no
/// [frame] desenhado — sem frame, no primeiro lugar livre do que está à vista
/// ([visible]).
final class BenchNodeTarget extends NodeFormTarget {
  const BenchNodeTarget({
    required this.workbenchId,
    this.nodeId,
    this.frame,
    this.visible,
  });

  final String workbenchId;
  final String? nodeId;
  final Rect? frame;
  final Rect? visible;

  @override
  bool get editing => nodeId != null;
}

/// Um componente, fora de qualquer bancada: o [name] em edição ou, sem ele, um
/// novo.
final class ComponentTarget extends NodeFormTarget {
  const ComponentTarget([this.name]);

  final String? name;

  @override
  bool get editing => name != null;
}
