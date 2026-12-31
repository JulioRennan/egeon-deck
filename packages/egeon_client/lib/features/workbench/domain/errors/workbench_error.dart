import '../entities/new_bench.dart';

/// O que pode dar errado num comando da bancada.
sealed class WorkbenchError implements Exception {
  const WorkbenchError();
}

/// O core Rust recusou; [message] é o texto dele, pronto para a tela.
base class WorkbenchRefused extends WorkbenchError {
  const WorkbenchRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Um repositório recusou a worktree da bancada nova, e nada foi criado.
final class NewBenchRefused extends WorkbenchRefused {
  const NewBenchRefused(super.message, this.failure);

  final NewBenchFailure failure;
}

/// A conexão com o core caiu antes da resposta.
final class WorkbenchOffline extends WorkbenchError {
  const WorkbenchOffline();
}
