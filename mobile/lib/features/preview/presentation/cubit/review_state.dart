part of 'review_cubit.dart';

/// Os comentários de um documento.
sealed class ReviewState {
  const ReviewState({
    this.pending = const [],
    this.agent,
    this.agents = const [],
    this.sent = const [],
    this.sending = false,
  });

  /// Os que esperam na revisão, na ordem dos números.
  final List<ReviewComment> pending;

  /// Quem recebe; nulo quando a bancada não tem agente.
  final String? agent;
  final List<String> agents;

  /// Os que já foram, nesta sessão.
  final List<SentReview> sent;

  /// Um envio a caminho do computador.
  final bool sending;

  /// O número de [comment] na revisão; nulo se ele não está nela.
  int? numberOf(ReviewComment comment) {
    final at = pending.indexWhere((c) => identical(c.id, comment.id));
    return at < 0 ? null : at + 1;
  }
}

/// Só se lê.
final class ReviewIdle extends ReviewState {
  const ReviewIdle({
    super.pending,
    super.agent,
    super.agents,
    super.sent,
    super.sending,
  });
}

/// O dedo escolheu [passage], e falta dizer o que fazer com ele.
final class ReviewChoosing extends ReviewState {
  const ReviewChoosing(
    this.passage, {
    super.pending,
    super.agent,
    super.agents,
    super.sent,
  });

  final ReviewComment passage;
}

/// O comentário sobre [passage] está aberto.
final class ReviewWriting extends ReviewState {
  const ReviewWriting(
    this.passage, {
    super.pending,
    super.agent,
    super.agents,
    super.sent,
    super.sending,
  });

  final ReviewComment passage;
}
