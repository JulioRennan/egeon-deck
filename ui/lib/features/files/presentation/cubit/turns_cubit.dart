import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/change_set.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/review_changes.dart';

part 'turns_state.dart';

/// A progressão da bancada por turnos, na lateral.
class TurnsCubit extends Cubit<TurnsState> {
  TurnsCubit({required this._review}) : super(const TurnsLoading()) {
    unawaited(load());
    // O turno começa e acaba sem passar pelo tópico dos arquivos; com a lista
    // à vista, relê o registro, que é um arquivo pequeno.
    _clock = Timer.periodic(_every, (_) => load());
  }

  static const _every = Duration(seconds: 3);

  final ReviewChanges _review;
  late final Timer _clock;

  Future<void> load() async {
    try {
      final log = await _review.turns();
      if (!isClosed) emit(TurnsShown(log));
    } on FilesError {
      // Fica o que está à vista: a próxima batida pede de novo.
    }
  }

  @override
  Future<void> close() {
    _clock.cancel();
    return super.close();
  }
}
