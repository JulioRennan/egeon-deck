part of 'remote_cubit.dart';

sealed class RemoteState {
  const RemoteState();
}

/// O core ainda não contou.
final class RemoteWaiting extends RemoteState {
  const RemoteWaiting();
}

final class RemoteShown extends RemoteState {
  const RemoteShown(this.access);

  final RemoteAccess access;
}

/// O último pedido não foi aceito.
final class RemoteNotDone extends RemoteShown {
  const RemoteNotDone(super.access, this.problem);

  final String problem;
}
