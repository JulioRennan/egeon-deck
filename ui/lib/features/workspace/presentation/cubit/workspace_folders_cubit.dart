import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/workspace_folder.dart';
import '../../domain/errors/workspace_error.dart';
import '../../domain/usecase/save_workspace.dart';

part 'workspace_folders_state.dart';

/// Lê do core o nome, a branch e as bancadas das pastas do formulário de
/// workspace. É só informação: sem ela a linha mostra o caminho.
class WorkspaceFoldersCubit extends Cubit<WorkspaceFoldersState> {
  WorkspaceFoldersCubit(this._workspace, {this.workspaceId})
    : super(const WorkspaceFoldersState());

  final SaveWorkspace _workspace;

  /// Nulo enquanto o workspace não existe.
  final String? workspaceId;

  Future<void> read(List<String> folders) async {
    final missing = [
      for (final folder in folders)
        if (!state.known.containsKey(folder)) folder,
    ];
    if (missing.isEmpty) return;
    try {
      final read = await _workspace.folders(workspaceId, missing);
      if (isClosed) return;
      emit(
        WorkspaceFoldersState({
          ...state.known,
          for (final item in read) item.folder: item,
        }),
      );
    } on WorkspaceError {
      // As linhas seguem com o caminho; salvar não depende disto.
    }
  }
}
