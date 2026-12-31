import 'dart:async';

import '../../../../core/domain/repository/preview_reviews.dart';
import '../errors/preview_error.dart';
import '../repository/preview_repository.dart';

/// Acompanha os agentes com pedido em aberto (decisão 125) e diz às revisões
/// em que pé cada um está. Único no app: segue mesmo com o arquivo fechado, e
/// solta o agente quando não há mais o que esperar dele.
class FollowReviews {
  FollowReviews(this._repository, this._reviews);

  final PreviewRepository _repository;
  final PreviewReviews _reviews;
  final _following = <(String, String), _Following>{};

  /// O agente que tinha outra coisa na fila para e volta a trabalhar em
  /// seguida: só conta como terminado se continuar parado.
  static const settle = Duration(seconds: 4);

  void call(String workbenchId, String agent) {
    final key = (workbenchId, agent);
    if (_following[key] case final current?) {
      _on(key, current, current.state);
      return;
    }
    final following = _following[key] = _Following();
    following.subscription = _repository
        .watchAgent(workbenchId, agent)
        .listen(
          (state) => _on(key, following, state),
          // O próximo quadro do tópico corrige.
          onError: (Object error) {
            if (error is! PreviewError) throw error;
          },
        );
  }

  void _on((String, String) key, _Following following, String state) {
    final (workbenchId, agent) = key;
    following
      ..state = state
      ..settling?.cancel();
    void advance(ReviewProgress Function(ReviewProgress) next) =>
        _reviews.advance(workbenchId, agent, next);
    switch (state) {
      case 'working' || 'background' || 'awaiting' || 'retrying':
        advance((_) => ReviewProgress.working);
      case 'asking':
        // Já estava perguntando antes do pedido: ainda não é sobre ele.
        advance(
          (p) => p == ReviewProgress.working ? ReviewProgress.needsYou : p,
        );
      case 'failed':
        advance((p) => p == ReviewProgress.sent ? p : ReviewProgress.failed);
      case 'dead':
        advance((_) => ReviewProgress.failed);
      case 'waiting' || 'ready':
        following.settling = Timer(settle, () {
          advance((p) => p == ReviewProgress.sent ? p : ReviewProgress.done);
          _release(key);
        });
    }
    _release(key);
  }

  void _release((String, String) key) {
    if (_reviews.waitsFor(key.$1, key.$2)) return;
    final following = _following.remove(key);
    following?.settling?.cancel();
    unawaited(following?.subscription?.cancel());
  }
}

class _Following {
  StreamSubscription<String>? subscription;
  Timer? settling;

  /// O último estado que o core contou.
  String state = '';
}
