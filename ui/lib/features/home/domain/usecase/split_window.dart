import '../repository/shell_repository.dart';

/// A janela dividida em bancadas lado a lado (decisão 102).
class SplitWindow {
  const SplitWindow(this._repository);

  final ShellRepository _repository;

  Future<void> open([String? benchId]) => _repository.splitOpen(benchId);

  Future<void> close(String benchId) => _repository.splitClose(benchId);

  Future<void> place(String benchId, int slot) =>
      _repository.splitPlace(benchId, slot);

  /// Clicar numa divisão a põe em foco: a bancada dela vai para a frente.
  Future<void> focus(String benchId) => _repository.activate(benchId);
}
