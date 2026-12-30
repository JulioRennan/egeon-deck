import 'package:egeon_client/features/node/agent/domain/entities/form_name.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_submit.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_target.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_screen.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_template.dart';
import 'package:egeon_client/features/node/agent/domain/repository/node_form_repository.dart';

/// O formulário de terminal, de uma bancada ou de um componente: abrir, trocar
/// de CLI, escolher pasta e confirmar. Sem regra aqui: o core decide.
class NodeFormActions {
  const NodeFormActions(this._repository);

  final NodeFormRepository _repository;

  Future<NodeFormView> open(NodeFormTarget target) => switch (target) {
    BenchNodeTarget(:final workbenchId, :final nodeId) => _repository.open(
      workbenchId,
      nodeId: nodeId,
    ),
    ComponentTarget(:final name) => _repository.openComponent(name),
  };

  Future<NodeScreen> screen(
    NodeFormTarget target, {
    required NodeTemplate template,
    ShownFields? shown,
    String? cli,
    String? config,
  }) {
    final (bench, node) = switch (target) {
      BenchNodeTarget(:final workbenchId, :final nodeId) => (
        workbenchId,
        nodeId,
      ),
      ComponentTarget() => (null, null),
    };
    return _repository.screen(
      bench,
      template: template,
      nodeId: node,
      shown: shown,
      cli: cli,
      config: config,
    );
  }

  Future<FolderOption> folder(BenchNodeTarget target, String path) =>
      _repository.folder(target.workbenchId, path);

  Future<FormName> name(NodeFormTarget target, FormFields fields) =>
      switch (target) {
        BenchNodeTarget(:final workbenchId, :final nodeId) => _repository.name(
          workbenchId,
          fields,
          nodeId: nodeId,
        ),
        ComponentTarget(:final name) => _repository.componentName(
          fields,
          component: name,
        ),
      };

  /// Cria ou aplica. Devolve o id final do nó, ou o nome do componente.
  Future<String> confirm(NodeFormTarget target, NodeFormSubmit form) =>
      switch (target) {
        BenchNodeTarget(:final workbenchId, :final nodeId?) =>
          _repository.apply(workbenchId, nodeId, form),
        BenchNodeTarget(:final workbenchId, :final frame, :final visible) =>
          _repository.create(workbenchId, form, frame: frame, visible: visible),
        ComponentTarget(:final name) => _repository.saveComponent(
          form,
          name: name,
        ),
      };
}
