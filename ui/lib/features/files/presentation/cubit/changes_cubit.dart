import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/change_set.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/review_changes.dart';

part 'changes_state.dart';

/// O diff aberto no lugar dos editores (decisão 124). Cada pedido novo vence
/// os anteriores.
class ChangesCubit extends Cubit<ChangesState> {
  ChangesCubit({required this._review}) : super(const ChangesClosed());

  final ReviewChanges _review;
  int _seq = 0;

  /// O não commitado e o turno em curso mudam sem o core avisar a cada
  /// gravação: com eles na tela, o diff se relê.
  Timer? _clock;
  static const _every = Duration(seconds: 3);

  /// [focus] é o arquivo que a tela mostra primeiro.
  Future<void> open(ChangesView view, {String? focus}) =>
      _load(ChangesLoading(view, focus: focus));

  /// Volta aos editores.
  void dismiss() {
    _clock?.cancel();
    _seq++;
    if (state is! ChangesClosed) emit(const ChangesClosed());
  }

  Future<void> _load(ChangesLoading from) async {
    final seq = ++_seq;
    _clock?.cancel();
    emit(from);
    final next = await _read(from);
    if (seq != _seq || isClosed) return;
    emit(next);
    if (from.view.live) _clock = Timer(_every, () => _refresh(seq, from));
  }

  Future<void> _refresh(int seq, ChangesLoading from) async {
    final next = await _read(from);
    if (seq != _seq || isClosed) return;
    // A falha de uma releitura não tira da tela o que já estava nela.
    if (next is ChangesShown) emit(next);
    _clock = Timer(_every, () => _refresh(seq, from));
  }

  Future<ChangesState> _read(ChangesLoading from) async {
    try {
      final files = await _review.changes(from.view.range);
      return ChangesShown(from.view, files, focus: from.focus);
    } on FilesRefused catch (error) {
      return ChangesFailed(from.view, error.message);
    } on FilesError {
      return ChangesFailed(from.view, 'O app perdeu a conexão com o core.');
    }
  }

  @override
  Future<void> close() {
    _clock?.cancel();
    return super.close();
  }
}
