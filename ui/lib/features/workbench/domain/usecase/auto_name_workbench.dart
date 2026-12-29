import '../repository/workbench_repository.dart';

/// Liga ou desliga o nome automático da bancada.
class AutoNameWorkbench {
  const AutoNameWorkbench(this._repository);

  final WorkbenchRepository _repository;

  Future<void> call(String id, {required bool on}) =>
      _repository.autoName(id, on: on);
}
