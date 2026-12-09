import '../repository/canvas_repository.dart';

/// O botão de VS Code (decisão 89): a raiz da bancada pela barra do canvas, ou
/// a pasta do terminal pelo cabeçalho do card.
class OpenInEditor {
  const OpenInEditor(this._repository);
  final CanvasRepository _repository;

  Future<void> call(String workbenchId, {String? nodeId}) =>
      _repository.openInEditor(workbenchId, nodeId: nodeId);
}
