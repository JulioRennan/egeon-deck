import '../../../../core/domain/entities/workbench_node.dart';

/// Um componente no ar, da barra para o canvas.
class ComponentDrag {
  const ComponentDrag({
    required this.name,
    required this.nodeId,
    required this.kind,
    this.folder = '',
  });

  final String name;

  /// O id do terminal que sai dele, se a bancada não tiver outro igual.
  final String nodeId;
  final NodeKind kind;

  /// A pasta que o componente guarda; vazia, a raiz da bancada.
  final String folder;
}
