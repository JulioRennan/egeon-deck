part of 'new_bench_branch_cubit.dart';

/// A branch escrita na janela "Nova bancada" e o que o core disse dela.
sealed class NewBenchBranchState {
  const NewBenchBranchState();
}

final class NewBranchEmpty extends NewBenchBranchState {
  const NewBranchEmpty();
}

/// Esperando a pessoa parar de digitar, ou o core responder.
final class NewBranchAsking extends NewBenchBranchState {
  const NewBranchAsking(this.branch);

  final String branch;
}

final class NewBranchFree extends NewBenchBranchState {
  const NewBranchFree(this.branch);

  final String branch;
}

/// Já existe, e dá para criar: em [repos] a worktree abre nela, e nos de
/// [reopens] a bancada abre na worktree que ficou no disco. [available] é um
/// nome parecido livre em todos.
final class NewBranchExists extends NewBenchBranchState {
  const NewBranchExists(
    this.branch, {
    this.repos = const [],
    this.reopens = const [],
    this.available,
  });

  final String branch;
  final List<String> repos;
  final List<NewBenchReopen> reopens;
  final String? available;
}

/// Em uso em [repos], por uma bancada ou na pasta do projeto: o git não a abre
/// em duas.
final class NewBranchInUse extends NewBenchBranchState {
  const NewBranchInUse(this.branch, {required this.repos, this.available});

  final String branch;
  final List<String> repos;
  final String? available;
}

/// Só difere em maiúsculas de [other], que já existe.
final class NewBranchClash extends NewBenchBranchState {
  const NewBranchClash(this.other, {this.available});

  final String other;
  final String? available;
}

/// O git não aceita o nome.
final class NewBranchInvalid extends NewBenchBranchState {
  const NewBranchInvalid(this.branch);

  final String branch;
}
