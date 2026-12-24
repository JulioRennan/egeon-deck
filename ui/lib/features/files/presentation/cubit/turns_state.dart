part of 'turns_cubit.dart';

sealed class TurnsState {
  const TurnsState();
}

final class TurnsLoading extends TurnsState {
  const TurnsLoading();
}

final class TurnsShown extends TurnsState {
  const TurnsShown(this.log);

  final TurnLog log;
}
