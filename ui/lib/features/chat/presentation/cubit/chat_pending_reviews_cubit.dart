import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/repository/preview_reviews.dart';

/// As revisões da prévia de markdown que ainda não foram enviadas nesta
/// bancada (decisão 98): a conversa do agente mostra a linha "N comentários
/// esperando na revisão de `arquivo`" enquanto ela existir.
class ChatPendingReviewsCubit extends Cubit<List<PendingReview>> {
  ChatPendingReviewsCubit({required this.workbenchId, required this._reviews})
    : super(_reviews.pending(workbenchId)) {
    _subscription = _reviews.changes
        .where((wb) => wb == workbenchId)
        .listen((_) => emit(_reviews.pending(workbenchId)));
  }

  final String workbenchId;
  final PreviewReviews _reviews;
  StreamSubscription<String>? _subscription;

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
