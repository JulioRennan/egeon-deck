import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/code_highlights.dart';
import '../../domain/entities/file_document.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/edit_files.dart';

part 'file_syntax_state.dart';

/// As cores de um arquivo aberto pelo tree-sitter do core Rust (decisão 96).
/// O texto do disco vem colorido no tópico; o da aba, não gravado, é pedido
/// com `file_syntax` depois de uma pausa na digitação, e a resposta de uma
/// versão velha da aba é descartada. Entre uma e outra, o editor leva as
/// cores das linhas que não mudaram.
class FileSyntaxCubit extends Cubit<FileSyntaxState> {
  FileSyntaxCubit({required this.path, required this._edit})
    : super(const FileSyntaxLocal());

  static const pause = Duration(milliseconds: 120);

  final String path;
  final EditFiles _edit;
  Timer? _timer;

  /// Cresce a cada texto novo da aba; a resposta com outro valor é velha.
  int _rev = 0;

  /// Os trechos do disco já lidos e o texto deles: o documento que a própria
  /// UI gravou traz os trechos do texto anterior.
  List<int>? _diskSpans;
  String? _diskText;

  /// A tela mostra [text] do arquivo [document].
  void show(FileDocument document, String text) {
    final spans = document.syntax;
    if (spans == null) {
      _cancel();
      if (state is! FileSyntaxLocal) emit(const FileSyntaxLocal());
      return;
    }
    if (text == document.text) {
      if (_painted(text)) return _cancel();
      final stale = identical(spans, _diskSpans) && _diskText != text;
      if (!stale) {
        _cancel();
        _diskSpans = spans;
        _diskText = text;
        return emit(FileSyntaxPainted(CodeHighlights.fromSpans(spans, text)));
      }
    } else if (state is FileSyntaxLocal) {
      // Aberto com edição de antes: as cores do disco valem para as linhas
      // que a edição não tocou.
      emit(
        FileSyntaxPainted(CodeHighlights.fromSpans(spans, document.text ?? '')),
      );
    }
    _ask(text);
  }

  bool _painted(String text) => switch (state) {
    FileSyntaxPainted(:final highlights) => _same(
      highlights.lines,
      CodeHighlights.splitLines(text),
    ),
    FileSyntaxLocal() => false,
  };

  static bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _cancel() {
    _timer?.cancel();
    _rev++;
  }

  void _ask(String text) {
    _cancel();
    final rev = _rev;
    _timer = Timer(pause, () => unawaited(_request(text, rev)));
  }

  Future<void> _request(String text, int rev) async {
    try {
      final reply = await _edit.syntax(path, text: text, rev: rev);
      if (isClosed || reply.rev != _rev) return;
      emit(switch (reply.spans) {
        final spans? => FileSyntaxPainted(
          CodeHighlights.fromSpans(spans, text),
        ),
        null => const FileSyntaxLocal(),
      });
    } on FilesError {
      // Sem resposta, ficam as cores levadas das linhas que não mudaram; a
      // próxima tecla pede de novo.
    }
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
