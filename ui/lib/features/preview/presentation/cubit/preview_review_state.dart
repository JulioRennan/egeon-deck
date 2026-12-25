part of 'preview_review_cubit.dart';

/// O comentário aberto: a seção, as linhas do arquivo que ele cita, o texto
/// selecionado e onde ele cai nos blocos (o realce e a caixa logo depois do
/// último).
class ReviewDraft {
  ReviewDraft({
    required this.section,
    required this.from,
    required this.to,
    required this.excerpt,
    required this.lastBlock,
    this.marks = const {},
    this.text = '',
    this.editing,
    this.diff,
    this.quote,
    Object? id,
  }) : id = id ?? editing?.id ?? Object();

  /// O mesmo enquanto a caixa está aberta, mesmo que as linhas andem: o que se
  /// digitou fica nela.
  final Object id;

  /// O comentário nas linhas [from]..[to] do código.
  factory ReviewDraft.lines(int from, int to) => ReviewDraft(
    section: ReviewComment.linesLabel(from, to),
    from: from,
    to: to,
    excerpt: '',
    lastBlock: 0,
  );

  /// Reabre [comment] (o clique no trecho destacado): o texto dele no campo,
  /// e juntar o troca no lugar.
  factory ReviewDraft.reopening(ReviewComment comment) => ReviewDraft(
    section: comment.section,
    from: comment.from,
    to: comment.to,
    excerpt: comment.excerpt,
    lastBlock: comment.marks.keys.fold(0, (a, b) => a > b ? a : b),
    marks: comment.marks,
    text: comment.text,
    editing: comment,
    diff: comment.diff,
    quote: comment.quote,
  );

  final String section;
  final int from;
  final int to;
  final String excerpt;
  final int lastBlock;
  final Map<int, MdMark> marks;

  /// O texto que o campo traz ao abrir.
  final String text;

  /// O comentário juntado que este rascunho edita.
  final ReviewComment? editing;

  /// No diff (decisão 125): as linhas comentadas e o trecho pronto.
  final DiffSpan? diff;
  final MessageQuote? quote;

  /// O mesmo rascunho depois que as linhas andaram.
  ReviewDraft moved(int from, int to) => ReviewDraft(
    section: section == ReviewComment.linesLabel(this.from, this.to)
        ? ReviewComment.linesLabel(from, to)
        : section,
    from: from,
    to: to,
    excerpt: excerpt,
    lastBlock: lastBlock,
    marks: marks,
    text: text,
    id: id,
    editing: editing,
    diff: diff,
    quote: quote,
  );

  ReviewComment comment(String text) => ReviewComment(
    section: section,
    from: from,
    to: to,
    excerpt: excerpt,
    text: text.trim(),
    marks: marks,
    diff: diff,
    quote: quote,
  );
}

/// A revisão de um arquivo: os comentários juntados ([pending]), o agente que
/// os recebe e os outros da conversa, e os trechos já enviados.
sealed class PreviewReviewState {
  const PreviewReviewState({
    this.pending = const [],
    this.agent,
    this.agents = const [],
    this.sent = const [],
  });

  final List<ReviewComment> pending;

  /// Nulo quando ninguém pode receber (nenhum agente na bancada à vista).
  final String? agent;
  final List<String> agents;

  /// O comentário aberto, também enquanto vai ao core.
  ReviewDraft? get writing => switch (this) {
    ReviewWriting(:final draft) => draft,
    ReviewSending(:final draft) => draft,
    ReviewIdle() => null,
  };
  final List<SentReview> sent;

  /// Os comentários que começam nas linhas [from]..[to], com o número de
  /// cada um (1, 2, 3… na ordem da revisão). O selo vai só no começo do
  /// trecho, alinhado ao topo da faixa: três blocos selecionados são um
  /// comentário, um selo.
  List<(int, ReviewComment)> startingIn(int from, int to) => [
    for (final (i, c) in pending.indexed)
      if (c.from >= from && c.from <= to) (i + 1, c),
  ];

  List<int> numbersIn(int from, int to) => [
    for (final (n, _) in startingIn(from, to)) n,
  ];

  /// O número do comentário juntado [comment] na revisão, ou nulo.
  int? numberOf(ReviewComment comment) {
    final i = pending.indexWhere((c) => identical(c.id, comment.id));
    return i < 0 ? null : i + 1;
  }

  /// Algum trecho já enviado termina nas linhas [from]..[to].
  bool sentIn(int from, int to) => sent.any((s) => s.to >= from && s.to <= to);
}

/// Nada aberto.
final class ReviewIdle extends PreviewReviewState {
  const ReviewIdle({super.pending, super.agent, super.agents, super.sent});
}

/// O comentário [draft] está aberto.
final class ReviewWriting extends PreviewReviewState {
  const ReviewWriting({
    required this.draft,
    super.pending,
    super.agent,
    super.agents,
    super.sent,
  });

  final ReviewDraft draft;
}

/// Um envio indo ao core; [draft] fica aberto até ele voltar.
final class ReviewSending extends PreviewReviewState {
  const ReviewSending({
    this.draft,
    super.pending,
    super.agent,
    super.agents,
    super.sent,
  });

  final ReviewDraft? draft;
}
