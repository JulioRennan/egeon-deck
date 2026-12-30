import 'dart:ui';

import '../repository/canvas_repository.dart';

/// Soma os nós de um template aos da bancada. Devolve os nomes que ficaram.
class AddTemplate {
  const AddTemplate(this._repository);
  final CanvasRepository _repository;

  Future<List<String>> call(String workbenchId, String template, Offset at) =>
      _repository.addTemplate(workbenchId, template, at);
}
