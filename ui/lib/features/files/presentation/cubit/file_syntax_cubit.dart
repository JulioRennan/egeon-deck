import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/code_highlights.dart';
import '../../../../commons/utils/text_edit.dart';
import '../../domain/entities/file_document.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/edit_files.dart';

part 'file_syntax_state.dart';

/// As cores de um arquivo aberto pelo tree-sitter do core Rust (decisão 96).
/// O texto do disco vem colorido no tópico. O da aba, não gravado, vai com
/// `file_syntax` depois de uma pausa na digitação: o texto inteiro na primeira
/// vez, depois só as trocas desde a versão que o core tem, e a resposta
/// remenda só as linhas que ele refez. Um pedido por vez: o próximo parte da
/// versão que o anterior confirmou. Entre um e outro, o editor leva os trechos
/// junto com o texto ([CodeHighlights.carriedTo]).
class FileSyntaxCubit extends Cubit<FileSyntaxState> {
  FileSyntaxCubit({required this.path, required this._edit})
    : super(const FileSyntaxLocal());

  static const pause = Duration(milliseconds: 120);

  final String path;
  final EditFiles _edit;
  Timer? _timer;

  /// Cresce a cada troca no texto da aba.
  int _rev = 0;
  String _text = '';
  List<String>? _lines;
  var _clean = true;

  /// A versão que o core tem, as cores dela e as trocas que ele ainda não
  /// recebeu.
  int? _coreRev;
  CodeHighlights? _core;
  final _unsent = <TextEdit>[];
  var _asking = false;
  var _askAgain = false;
  var _opened = false;

  /// Os trechos do disco já pintados e o texto deles: o documento que a
  /// própria UI gravou traz os trechos do texto anterior.
  List<int>? _diskSpans;
  String? _diskText;
  FileSyntaxPainted? _disk;

  List<String> get _currentLines => _lines ??= CodeHighlights.splitLines(_text);

  /// A tela mostra [text] do arquivo [document]; [clean] quando é o do disco.
  /// [edits] são as trocas desde a chamada anterior e [lines], o texto já
  /// quebrado, se quem chama o tem.
  void show(
    FileDocument document,
    String text, {
    required bool clean,
    List<TextEdit> edits = const [],
    List<String>? lines,
  }) {
    if (edits.isNotEmpty) {
      _rev++;
      // Sem cópia no core nem pedido indo, o próximo leva o texto inteiro.
      if (_coreRev != null || _asking) _unsent.addAll(edits);
    }
    _text = text;
    _lines = lines;
    _clean = clean;
    final spans = document.syntax;
    if (spans == null) {
      _timer?.cancel();
      _unsent.clear();
      if (state is! FileSyntaxLocal) emit(const FileSyntaxLocal());
      return;
    }
    if (clean) {
      final stale = identical(spans, _diskSpans) && _diskText != text;
      // Os trechos do disco são do texto anterior: vale a resposta do core.
      _clean = !stale;
      if (!stale) {
        _timer?.cancel();
        if (!identical(spans, _diskSpans)) {
          _diskSpans = spans;
          _diskText = text;
          _disk = FileSyntaxPainted(
            CodeHighlights.forLines(spans, _currentLines),
          );
        }
        if (!identical(state, _disk)) emit(_disk!);
        return;
      }
    } else if (state is FileSyntaxLocal) {
      // Aberto com edição de antes: as cores do disco valem para as linhas
      // que a edição não tocou.
      emit(
        FileSyntaxPainted(CodeHighlights.fromSpans(spans, document.text ?? '')),
      );
    }
    _timer?.cancel();
    _timer = Timer(pause, () => unawaited(_ask()));
  }

  Future<void> _ask() async {
    if (isClosed) return;
    if (_asking) {
      _askAgain = true;
      return;
    }
    _asking = true;
    final rev = _rev;
    final lines = _currentLines;
    final base = _coreRev;
    final edits = [..._unsent];
    _unsent.clear();
    try {
      final reply = base == null
          ? await _edit.syntax(path, rev: rev, text: _text)
          : await _edit.syntax(path, rev: rev, base: base, edits: edits);
      _opened = true;
      _coreRev = reply.rev;
      final spans = reply.spans;
      final core = _core;
      _core = switch ((spans, reply.from)) {
        (null, _) => null,
        (final spans?, final from?) when core != null => core.patched(
          lines,
          from,
          reply.to ?? from,
          spans,
        ),
        (final spans?, _) => CodeHighlights.forLines(spans, lines),
      };
      // Voltou ao texto do disco enquanto esperava: ficam as cores do disco.
      if (!isClosed && !_clean) {
        emit(switch (_core) {
          final core? => FileSyntaxPainted(core),
          null => const FileSyntaxLocal(),
        });
      }
    } on FilesResync {
      _forget();
      _askAgain = true;
    } on FilesError {
      // Sem resposta, ficam as cores levadas das linhas que não mudaram; a
      // próxima tecla manda o texto inteiro.
      _forget();
    } finally {
      _asking = false;
      if (_askAgain && !_clean) {
        _askAgain = false;
        unawaited(_ask());
      }
    }
  }

  void _forget() {
    _coreRev = null;
    _core = null;
    _unsent.clear();
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    if (_opened) {
      // Só solta a cópia; a aba já foi.
      unawaited(_edit.closeSyntax(path).catchError((Object _) {}));
    }
    return super.close();
  }
}
