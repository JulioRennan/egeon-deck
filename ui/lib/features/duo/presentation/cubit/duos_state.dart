part of 'duos_cubit.dart';

sealed class DuosState {
  const DuosState();

  DuoBoard get board => switch (this) {
    DuosWaiting() => const DuoBoard(),
    DuosListed(:final board) => board,
  };
}

/// O core ainda não disse quais são.
final class DuosWaiting extends DuosState {
  const DuosWaiting();
}

final class DuosListed extends DuosState {
  const DuosListed(this.board);

  @override
  final DuoBoard board;
}
