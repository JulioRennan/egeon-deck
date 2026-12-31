part of 'sidebar_cubit.dart';

/// O menu lateral: a árvore que o core manda, agrupada como o filtro pede — é
/// estado passageiro da UI.
sealed class SidebarState {
  const SidebarState(this.tree);

  final SidebarTree tree;
}

/// Por "Workspace › projeto": as últimas bancadas e a árvore. É como o menu abre.
final class SidebarAll extends SidebarState {
  const SidebarAll([super.tree = const SidebarTree()]);
}

/// Por "Última atividade": todas as suas bancadas, com a árvore fechada.
final class SidebarActive extends SidebarState {
  const SidebarActive([super.tree = const SidebarTree()]);
}
