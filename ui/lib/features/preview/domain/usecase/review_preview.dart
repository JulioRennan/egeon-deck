import 'dart:async';

import '../../../../core/domain/entities/line_shift.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../../../../core/domain/repository/composer_focus.dart';
import '../../../../core/domain/repository/preview_reviews.dart';
import '../repository/preview_repository.dart';
import 'follow_reviews.dart';

/// A revisão da prévia de markdown de uma bancada (decisão 98): juntar,
/// descartar e mandar os comentários ao agente, e saber para quem.
class ReviewPreview {
  const ReviewPreview(
    this._repository,
    this._reviews,
    this._focus,
    this._follow,
    this.workbenchId,
  );

  final PreviewRepository _repository;
  final PreviewReviews _reviews;
  final ComposerFocus _focus;
  final FollowReviews _follow;
  final String workbenchId;

  /// Cada mudança nas revisões ou no composer da bancada.
  Stream<void> get changes => _reviews.changes
      .where((bench) => bench == workbenchId)
      .mergeWith(_focus.changes.where((bench) => bench == workbenchId));

  /// Os agentes da bancada (`files/<bancada>.agents`, na ordem do canvas).
  Stream<List<String>> get agents =>
      _repository.watchBench(workbenchId).map((bench) => bench.agents);

  PendingReview? pending(String path) => _reviews.of(workbenchId, path);

  List<SentReview> sent(String path) => _reviews.sent(workbenchId, path);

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

  /// Tira a marca de um pedido enviado.
  void dismiss(String path, SentReview sent) =>
      _reviews.dismiss(workbenchId, path, sent);

  /// O texto do arquivo mudou: as marcas dele andam com as linhas.
  LineShift? carry(String path, List<String> lines) =>
      _reviews.carry(workbenchId, path, lines);

  void discard(String path) => _reviews.clear(workbenchId, path);

  /// Manda [comments] a [agent] num `chat_send` só e os marca como enviados.
  /// Cada comentário vai na citação do trecho dele, e o core os intercala.
  Future<void> send(
    String path, {
    required String agent,
    required List<ReviewComment> comments,
    bool private = false,
  }) async {
    await _repository.sendReview(
      workbenchId,
      to: agent,
      quotes: [for (final c in comments) reviewQuote(path, c)],
      private: private,
    );
    _reviews.markSent(workbenchId, path, comments, agent: agent);
    _follow(workbenchId, agent);
  }

  /// Manda a revisão pendente de [path] inteira e a dá por encerrada.
  Future<void> sendPending(String path, {bool private = false}) async {
    final review = pending(path);
    if (review == null) return;
    await send(
      path,
      agent: review.agent,
      comments: review.comments,
      private: private,
    );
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
  if (comment.quote case final quote?) {
    return MessageQuote(
      label: quote.label,
      snippet: quote.snippet,
      language: quote.language,
      comment: comment.text.trim(),
    );
  }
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
