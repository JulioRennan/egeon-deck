part of 'preview_review_cubit.dart';

/// O comentário aberto: a seção, as linhas do arquivo que ele cita, o texto
/// selecionado e onde ele cai nos blocos (o realce e a caixa logo depois do
/// último).
class ReviewDraft {
  const ReviewDraft({
    required this.section,
    required this.from,
    required this.to,
    required this.excerpt,
    required this.lastBlock,
    this.marks = const {},
    this.text = '',
    this.editing,
  });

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

  ReviewComment comment(String text) => ReviewComment(
    section: section,
    from: from,
    to: to,
    excerpt: excerpt,
    text: text.trim(),
    marks: marks,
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
  final List<({int from, int to})> sent;

  /// Quantos comentários caem nas linhas [from]..[to].
  int pendingIn(int from, int to) =>
      pending.where((c) => c.from <= to && c.to >= from).length;

  /// Algum trecho já enviado toca as linhas [from]..[to].
  bool sentIn(int from, int to) =>
      sent.any((s) => s.from <= to && s.to >= from);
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
