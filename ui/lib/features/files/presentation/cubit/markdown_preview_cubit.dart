import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/markdown.dart';
import '../../domain/entities/file_document.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/watch_files.dart';

part 'markdown_preview_state.dart';

/// A prévia de um markdown (decisão 98): assina o mesmo tópico do arquivo e
/// refaz os blocos e o índice quando o texto muda no disco.
class MarkdownPreviewCubit extends Cubit<MarkdownPreviewState> {
  MarkdownPreviewCubit({
    required this.workbenchId,
    required this.path,
    required WatchFile watch,
  }) : super(const PreviewLoading()) {
    _subscription = watch(workbenchId, path).listen(
      _received,
      // O próximo quadro do tópico corrige a tela.
      onError: (Object error) {
        if (error is! FilesError) throw error;
      },
    );
  }

  final String workbenchId;
  final String path;
  StreamSubscription<FileDocument>? _subscription;

  void _received(FileDocument document) {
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
        emit(
          PreviewShown(
            text: text,
            blocks: shown.blocks,
            sections: shown.sections,
            last: document.last,
          ),
        );
      }
      return;
    }
    final blocks = parseMarkdown(text);
    emit(
      PreviewShown(
        text: text,
        blocks: blocks,
        sections: previewSections(blocks),
        last: document.last,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}

/// Os títulos do documento, em ordem: o índice "Neste documento" e a seção
/// de cada comentário. [question] marca a seção com pergunta aberta.
List<PreviewSection> previewSections(List<MdSourceBlock> blocks) {
  final out = <PreviewSection>[];
  for (final (i, b) in blocks.indexed) {
    final block = b.block;
    if (block is MdHeading) {
      out.add((
        block: i,
        title: mdPlain(block.spans).trim(),
        level: block.level,
        question: false,
      ));
    } else if (block is MdAlert &&
        block.kind == MdAlertKind.question &&
        out.isNotEmpty &&
        !out.last.question) {
      final last = out.removeLast();
      out.add((
        block: last.block,
        title: last.title,
        level: last.level,
        question: true,
      ));
    }
  }
  return out;
}
