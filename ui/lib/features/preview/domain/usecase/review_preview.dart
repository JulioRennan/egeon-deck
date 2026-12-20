import 'dart:async';

import '../../../../core/domain/entities/message_quote.dart';
import '../../../../core/domain/repository/composer_focus.dart';
import '../../../../core/domain/repository/preview_reviews.dart';
import '../repository/preview_repository.dart';

/// A revisão da prévia de markdown de uma bancada (decisão 98): juntar,
/// descartar e mandar os comentários ao agente, e saber para quem.
class ReviewPreview {
  const ReviewPreview(
    this._repository,
    this._reviews,
    this._focus,
    this.workbenchId,
  );

  final PreviewRepository _repository;
  final PreviewReviews _reviews;
  final ComposerFocus _focus;
  final String workbenchId;

  /// Cada mudança nas revisões ou no composer da bancada.
  Stream<void> get changes => _reviews.changes
      .where((bench) => bench == workbenchId)
      .mergeWith(_focus.changes.where((bench) => bench == workbenchId));

  /// Os agentes da bancada (`files/<bancada>.agents`, na ordem do canvas).
  Stream<List<String>> get agents =>
      _repository.watchBench(workbenchId).map((bench) => bench.agents);

  PendingReview? pending(String path) => _reviews.of(workbenchId, path);

  List<({int from, int to})> sent(String path) =>
      _reviews.sent(workbenchId, path);

  /// O agente para quem o composer do chat fala e os da conversa.
  ({String? agent, List<String> agents}) get focus => _focus.of(workbenchId);

  void add(
    String path, {
    required String agent,
    required ReviewComment comment,
  }) => _reviews.add(workbenchId, path, agent: agent, comment: comment);

  void replace(String path, ReviewComment old, ReviewComment next) =>
      _reviews.replace(workbenchId, path, old, next);

  void remove(String path, ReviewComment comment) =>
      _reviews.remove(workbenchId, path, comment);

  void retarget(String path, String agent) =>
      _reviews.retarget(workbenchId, path, agent);

  void discard(String path) => _reviews.clear(workbenchId, path);

  /// Manda [comments] a [agent] num `chat_send` só e os marca como enviados.
  /// Cada comentário vai na citação do trecho dele, e o core os intercala.
  Future<void> send(
    String path, {
    required String agent,
    required List<ReviewComment> comments,
  }) async {
    await _repository.sendReview(
      workbenchId,
      to: agent,
      quotes: [for (final c in comments) reviewQuote(path, c)],
    );
    _reviews.markSent(workbenchId, path, comments);
  }

  /// Manda a revisão pendente de [path] inteira e a dá por encerrada.
  Future<void> sendPending(String path) async {
    final review = pending(path);
    if (review == null) return;
    await send(path, agent: review.agent, comments: review.comments);
    // Um comentário juntado enquanto ia fica para a próxima.
    final now = pending(path);
    if (now != null && now.comments.length == review.comments.length) {
      discard(path);
    }
  }
}

/// O texto da revisão: o core põe os trechos citados antes dele, na mesma
/// ordem, e cada comentário leva o rótulo `arquivo › seção` para o agente
/// casar um com o outro.
/// A citação de um comentário: as linhas, o chip `spec.md › Seção` e o texto.
/// Uma seleção dentro das linhas vai junto como `snippet`, para o agente
/// saber de que palavras se fala.
MessageQuote reviewQuote(String path, ReviewComment comment) {
  final excerpt = comment.excerpt.trim();
  return MessageQuote(
    path: path,
    from: comment.from,
    to: comment.to,
    label: '${path.split('/').last} › ${comment.section}',
    comment: comment.text.trim(),
    snippet: excerpt.isEmpty ? null : excerpt,
  );
}

extension<T> on Stream<T> {
  /// Os eventos deste e de [other], como chegam.
  Stream<T> mergeWith(Stream<T> other) {
    final controller = StreamController<T>(sync: true);
    final subscriptions = <StreamSubscription<T>>[];
    controller
      ..onListen = () {
        subscriptions
          ..add(listen(controller.add))
          ..add(other.listen(controller.add));
      }
      ..onCancel = () async {
        for (final s in subscriptions) {
          await s.cancel();
        }
      };
    return controller.stream;
  }
}
