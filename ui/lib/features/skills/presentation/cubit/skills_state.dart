part of 'skills_cubit.dart';

/// O quadro de skills da bancada: esperando o core, ou com o que ele mandou.
sealed class SkillsState {
  const SkillsState();

  SkillsBoard? get board => switch (this) {
    SkillsWaiting() => null,
    SkillsShown(:final board) => board,
  };
}

final class SkillsWaiting extends SkillsState {
  const SkillsWaiting();
}

final class SkillsShown extends SkillsState {
  const SkillsShown(this.board);

  @override
  final SkillsBoard board;
}
