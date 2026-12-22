part of 'node_status_cubit.dart';

sealed class NodeStatusState {
  const NodeStatusState();
}

/// Antes do canvas responder, ou o nó saiu dele.
final class NodeStatusUnknown extends NodeStatusState {
  const NodeStatusUnknown();
}

final class NodeStatusShown extends NodeStatusState {
  const NodeStatusShown(this.activity);

  final CardActivity activity;
}
