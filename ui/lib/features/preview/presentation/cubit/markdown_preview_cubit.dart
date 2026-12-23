import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/markdown.dart';
import '../../../../commons/widgets/markdown_reader/markdown_document.dart';
import '../../domain/entities/preview_file.dart';
import '../../domain/errors/preview_error.dart';
import '../../domain/usecase/watch_preview.dart';

part 'markdown_preview_state.dart';

/// A prévia de um markdown (decisão 98): assina o mesmo tópico do arquivo e
/// refaz os blocos e o índice quando o texto muda no disco.
class MarkdownPreviewCubit extends Cubit<MarkdownPreviewState> {
  MarkdownPreviewCubit({
    required this.workbenchId,
    required this.path,
    required WatchPreviewFile watch,
  }) : super(const PreviewLoading()) {
    _subscription = watch(workbenchId, path).listen(
      _received,
      // O próximo quadro do tópico corrige a tela.
      onError: (Object error) {
        if (error is! PreviewError) throw error;
      },
    );
  }

  final String workbenchId;
  final String path;
  StreamSubscription<PreviewFile>? _subscription;

  void _received(PreviewFile document) {
    if (isClosed) return;
    final text = document.text;
    if (!document.exists) return emit(const PreviewMissing());
    if (document.binary || document.tooLarge) {
      return emit(const PreviewUnreadable());
    }
    if (text == null) return;
    final shown = state;
    if (shown is PreviewShown && shown.text == text) {
      if (shown.last?.node != document.last?.node ||
          shown.last?.at != document.last?.at) {
        emit(PreviewShown(document: shown.document, last: document.last));
      }
      return;
    }
    emit(
      PreviewShown(document: MarkdownDocument.parse(text), last: document.last),
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
