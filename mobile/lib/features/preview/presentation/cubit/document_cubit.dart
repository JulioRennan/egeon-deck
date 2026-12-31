import 'dart:async';
import 'dart:convert';

import 'package:egeon_client/features/preview/domain/entities/preview_file.dart';
import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_document.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'document_state.dart';

/// Um arquivo da prévia, como está no disco do computador agora: a cada
/// gravação do agente ele vem de novo. Com [prose] é texto corrido; sem, código.
class DocumentCubit extends Cubit<DocumentState> {
  DocumentCubit(Stream<PreviewFile> file, {required this.prose})
    : super(const DocumentOpening()) {
    _subscription = file.listen(_received);
  }

  final bool prose;
  late final StreamSubscription<PreviewFile> _subscription;

  void _received(PreviewFile file) {
    if (isClosed) return;
    if (!file.exists) return emit(DocumentGone(file));
    if (file.binary || file.tooLarge) return emit(DocumentUnreadable(file));
    final text = file.text;
    if (text == null) return;
    if (!prose) {
      return emit(DocumentCode(file, const LineSplitter().convert(text)));
    }
    // O mesmo texto é o mesmo documento: o leitor compara os dois para saber o
    // que o agente acabou de escrever.
    final document = switch (state) {
      DocumentProse(:final document) when document.text == text => document,
      _ => MarkdownDocument.parse(text),
    };
    emit(DocumentProse(file, document));
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
