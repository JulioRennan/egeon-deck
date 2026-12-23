part of 'workspace_folders_cubit.dart';

/// O que já se sabe das pastas do formulário, por caminho. A que não está aqui
/// ainda não foi lida, ou o core não respondeu.
class WorkspaceFoldersState {
  const WorkspaceFoldersState([this.known = const {}]);

  final Map<String, WorkspaceFolder> known;
}
