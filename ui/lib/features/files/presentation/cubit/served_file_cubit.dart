import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/errors/files_error.dart';
import '../../domain/usecase/serve_file.dart';

part 'served_file_state.dart';

/// A `url` do servidor da bancada para o `.html` de uma aba onde não há
/// prévia nativa (Windows, Linux): o "Abrir no navegador" a abre (decisão 99).
class ServedFileCubit extends Cubit<ServedFileState> {
  ServedFileCubit({
    required String workbenchId,
    required this.path,
    required ServeFile serve,
  }) : super(const ServedWaiting()) {
    unawaited(_ask(serve, workbenchId));
  }

  final String path;

  Future<void> _ask(ServeFile serve, String workbenchId) async {
    try {
      final url = await serve(workbenchId, path);
      if (!isClosed) emit(ServedReady(url));
    } on FilesError catch (error) {
      if (isClosed) return;
      emit(
        ServedFailed(switch (error) {
          FilesRefused(:final message) => message,
          _ => 'O core não serviu $path.',
        }),
      );
    }
  }
}
