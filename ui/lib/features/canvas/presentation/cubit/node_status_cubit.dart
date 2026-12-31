import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../node/card/domain/entities/card_activity.dart';
import '../../domain/entities/canvas_card.dart';
import 'package:egeon_client/features/canvas/domain/errors/canvas_error.dart';
import 'package:egeon_client/features/canvas/domain/usecase/watch_canvas.dart';

part 'node_status_state.dart';

/// O estado de um nó da bancada, lido do canvas, para quem o mostra fora do
/// card (as linhas de agente do painel de skills). Um por nó.
class NodeStatusCubit extends Cubit<NodeStatusState> {
  NodeStatusCubit({
    required String workbenchId,
    required String nodeId,
    required WatchCanvas watch,
  }) : super(const NodeStatusUnknown()) {
    _sub = watch(workbenchId).listen((snapshot) {
      final card = snapshot.cards.where((c) => c.id == nodeId).firstOrNull;
      emit(card == null ? const NodeStatusUnknown() : NodeStatusShown(card));
      // A conexão caiu: o próximo estado do core corrige o ponto.
    }, onError: (Object e) => e is CanvasError ? null : throw e);
  }

  late final StreamSubscription<Object?> _sub;

  @override
  Future<void> close() async {
    await _sub.cancel();
    return super.close();
  }
}
