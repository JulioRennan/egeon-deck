import 'dart:ui';

import '../entities/template_board.dart';
import '../repository/template_repository.dart';

/// O que se muda num template aberto fora do canvas: o nome, os nós novos e
/// os campos do terminal.
class EditTemplate {
  const EditTemplate(this._repository);

  final TemplateRepository _repository;

  Future<void> rename(String draft, String name) =>
      _repository.rename(draft, name);

  /// Um nó com o card em [corner], na planta. Sem [component], um terminal
  /// comum. Devolve o id dele.
  Future<String> add(String draft, Offset corner, {String? component}) =>
      _repository.add(
        draft,
        TemplateScale.placed(corner),
        component: component,
      );

  Future<void> setShell(
    String draft,
    String node, {
    required String name,
    required String command,
    required String folder,
  }) => _repository.setShell(
    draft,
    node,
    name: name.trim(),
    command: command.trim(),
    folder: folder.trim(),
  );
}
