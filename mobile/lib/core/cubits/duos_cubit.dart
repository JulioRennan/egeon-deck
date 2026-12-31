import 'dart:async';

import 'package:egeon_client/features/duo/domain/entities/duo_board.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Os Duos do computador. Um só para o Início, a lista, a conversa e a faixa das
/// bancadas; nulo até a primeira notícia. Com a rede caída, fica a última.
class DuosCubit extends Cubit<DuoBoard?> {
  DuosCubit(Stream<DuoBoard> boards) : super(null) {
    _subscription = boards.listen(emit);
  }

  late final StreamSubscription<DuoBoard> _subscription;

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
