import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/editor_layout.dart';
import '../../domain/entities/files_board.dart';
import '../../domain/errors/files_error.dart';
import '../../../../core/domain/entities/file_quote.dart';
import '../../domain/usecase/edit_files.dart';
import '../../domain/usecase/quote_in_chat.dart';
import '../../domain/usecase/watch_files.dart';

part 'files_state.dart';

/// Um pedido de levar o cursor à linha [line] (1-based) de [path].
typedef FileReveal = ({String path, int line});

/// Os arquivos de uma bancada: dono da assinatura de `files/<bancada>` e do
/// grupo de editores. O layout é da UI (o core só guarda): cada mudança vale
/// na tela na hora e vai ao core inteira; o próximo quadro do core confirma.
class FilesCubit extends Cubit<FilesState> {
  FilesCubit({
    required this.workbenchId,
    required WatchFilesBoard watch,
    required this._edit,
    required this._chat,
  }) : super(const FilesWaiting()) {
    _subscription = watch(workbenchId).listen((board) {
      if (!isClosed) emit(FilesShown(board));
    });
  }

  final String workbenchId;
  final EditFiles _edit;
  final QuoteInChat _chat;

  /// "Citar no composer": o chip no composer da bancada.
  void cite(FileQuote quote) => _chat.cite(quote);

  /// "Mandar para" [node]: o chip e o agente no Para do composer.
  void sendTo(String node, FileQuote quote) => _chat.sendTo(node, quote);

  /// "Ver turno na conversa": o chat rola até a mensagem [messageKey].
  void showTurn(String messageKey) => _chat.showTurn(messageKey);
  final _failures = StreamController<FilesError>.broadcast();
  final _reveals = StreamController<FileReveal>.broadcast();
  FileReveal? _pending;
  StreamSubscription<FilesBoard>? _subscription;

  /// "Leve o cursor a esta linha": da busca, do ⌘P, do histórico. O editor
  /// que já está aberto escuta; o que ainda vai nascer pega com [takeReveal].
  Stream<FileReveal> get reveals => _reveals.stream;

  void reveal(String path, int line) {
    final request = (path: path, line: line);
    _pending = request;
    if (!_reveals.isClosed) _reveals.add(request);
  }

  /// O pedido de linha que esperava o editor de [path] nascer.
  int? takeReveal(String path) {
    final pending = _pending;
    if (pending == null || pending.path != path) return null;
    _pending = null;
    return pending.line;
  }

  final _saves = StreamController<void>.broadcast();

  /// "Salvar" do ⌘P: o editor ativo do grupo com foco grava.
  Stream<void> get saves => _saves.stream;

  void requestSave() {
    if (!_saves.isClosed) _saves.add(null);
  }

  /// O editor de [path] já levou o cursor: o pedido não vale mais.
  void revealed(String path) {
    if (_pending?.path == path) _pending = null;
  }

  /// Cada comando recusado, uma vez.
  Stream<FilesError> get failures => _failures.stream;

  EditorLayout get layout => state.board?.layout ?? const EditorLayout();

  /// Abre [path] no grupo com foco ou, com [beside], no outro.
  void open(String path, {bool beside = false}) =>
      _apply(layout.opening(path, beside: beside));

  void activate(int group, String path) =>
      _apply(layout.activating(group, path));

  void closeTab(int group, String path) => _apply(layout.closing(group, path));

  void focus(int group) {
    if (layout.focused != group) _apply(layout.focusing(group));
  }

  void toggleSplit() => _apply(layout.toggledSplit());

  void setSide(bool open) {
    if (layout.side != open) _apply(layout.withSide(open));
  }

  void toggleSide() => _apply(layout.withSide(!layout.side));

  void setSideWidth(double width) => _apply(layout.withSideWidth(width));

  void toggleHistory() => _apply(layout.withHistory(!layout.history));

  void setHistory(bool open) {
    if (layout.history != open) _apply(layout.withHistory(open));
  }

  /// Fecha [path] em todos os grupos (a aba de um arquivo apagado).
  void forget(String path) => _apply(layout.forgetting(path));

  void _apply(EditorLayout next) {
    final board = state.board ?? const FilesBoard();
    emit(FilesShown(board.withLayout(next)));
    unawaited(
      _edit.layout(next).catchError((Object error) {
        if (error is FilesError && !_failures.isClosed) _failures.add(error);
      }),
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _failures.close();
    await _reveals.close();
    await _saves.close();
    return super.close();
  }
}
