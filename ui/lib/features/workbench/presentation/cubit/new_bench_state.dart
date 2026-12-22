part of 'new_bench_cubit.dart';

/// A janela "Nova bancada". Os projetos ficam em qualquer passo: "Trocar" volta
/// à mesma lista.
sealed class NewBenchState {
  const NewBenchState({required this.groups});

  final List<ProjectGroup> groups;
}

/// Passo 1: escolher o projeto. [selected] é o de antes, ao voltar.
final class NewBenchChoosing extends NewBenchState {
  const NewBenchChoosing({required super.groups, this.selected});

  final ProjectChoice? selected;
}

/// Passo 2, com o projeto escolhido.
sealed class NewBenchSetup extends NewBenchState {
  const NewBenchSetup({required super.groups, required this.project});

  final ProjectChoice project;
}

/// O core está lendo os repositórios do projeto.
final class NewBenchReading extends NewBenchSetup {
  const NewBenchReading({required super.groups, required super.project});
}

/// O core não conseguiu ler o projeto.
final class NewBenchUnread extends NewBenchSetup {
  const NewBenchUnread({
    required super.groups,
    required super.project,
    required this.error,
  });

  final WorkbenchError error;
}

/// O projeto está lido: dá para preencher e criar.
sealed class NewBenchReady extends NewBenchSetup {
  const NewBenchReady({
    required super.groups,
    required super.project,
    required this.info,
    required this.templates,
  });

  final NewBenchInfo info;
  final List<BenchTemplate> templates;
}

final class NewBenchFilling extends NewBenchReady {
  const NewBenchFilling({
    required super.groups,
    required super.project,
    required super.info,
    required super.templates,
  });
}

/// O git está criando as worktrees.
final class NewBenchCreating extends NewBenchReady {
  NewBenchCreating.from(NewBenchReady ready)
    : super(
        groups: ready.groups,
        project: ready.project,
        info: ready.info,
        templates: ready.templates,
      );
}

/// Não deu: nada foi criado, e dá para tentar de novo.
final class NewBenchFailed extends NewBenchReady {
  NewBenchFailed.from(NewBenchReady ready, this.error)
    : super(
        groups: ready.groups,
        project: ready.project,
        info: ready.info,
        templates: ready.templates,
      );

  final WorkbenchError error;
}

/// A bancada nasceu e o core já a abriu.
final class NewBenchDone extends NewBenchState {
  const NewBenchDone({required super.groups});
}
