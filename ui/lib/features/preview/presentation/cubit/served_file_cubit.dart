import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/errors/preview_error.dart';
import '../../domain/usecase/serve_preview.dart';

part 'served_file_state.dart';

/// Onde não há página nativa (Windows, Linux), o endereço que o "Abrir no
/// navegador" abre: o da aba ou, para o `.html` [path], a `url` do servidor
/// da bancada (decisão 99).
class ServedFileCubit extends Cubit<ServedFileState> {
  ServedFileCubit({
    required String workbenchId,
    required this.path,
    required ServePreview serve,
    required this._browser,
    String? url,
  }) : super(url == null ? const ServedWaiting() : ServedReady(url)) {
    if (url == null) unawaited(_ask(serve, workbenchId));
  }

  /// O `.html` da bancada, ou o endereço da aba.
  final String path;
  final OpenPreviewInBrowser _browser;

  Future<void> _ask(ServePreview serve, String workbenchId) async {
    try {
      final url = await serve(workbenchId, path);
      if (!isClosed) emit(ServedReady(url));
    } on PreviewError catch (error) {
      if (isClosed) return;
      emit(
        ServedFailed(switch (error) {
          PreviewRefused(:final message) => message,
          _ => 'O core não serviu $path.',
        }),
      );
    }
  }

  Future<void> openInBrowser(String url) async {
    try {
      await _browser(url);
    } on PreviewError {
      // O core recusou abrir: o botão continua lá para tentar de novo.
    }
  }
}
