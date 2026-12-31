import 'dart:async';

import '../entities/line_shift.dart';
import '../entities/message_quote.dart';

/// As linhas de um diff que um comentário cobre: as de agora e as removidas,
/// cada uma com a sua numeração. [head] é o texto da primeira de agora, para
/// achá-la se o diff andou.
typedef DiffSpan = ({
  String path,
  ({int from, int to})? now,
  ({int from, int to})? old,
  String? head,
});

/// Um comentário da revisão de um arquivo (decisão 98): o trecho citado
/// ([from]..[to], linhas do arquivo, 1-based), a seção em que ele está e o
/// que se escreveu.
class ReviewComment {
  ReviewComment({
    required this.section,
    required this.from,
    required this.to,
    required this.excerpt,
    required this.text,
    this.marks = const {},
    this.diff,
    this.quote,
    Object? id,
  }) : id = id ?? Object();

  /// O mesmo comentário depois que as linhas dele andaram.
  final Object id;

  final String section;
  final int from;
  final int to;

  /// O texto selecionado, como o olho o leu; vazio no comentário do bloco
  /// inteiro (o marcador, o "Responder").
  final String excerpt;
  final String text;

  /// O trecho exato na prévia: por bloco, o pedaço do texto dele. Só a tela
  /// o usa (o destaque enquanto espera); não vai ao agente.
  final Map<int, ({int start, int end})> marks;

  /// No diff (decisão 125), as linhas comentadas.
  final DiffSpan? diff;

  /// A citação pronta, no lugar das linhas do arquivo: o trecho do diff.
  final MessageQuote? quote;

  /// O mesmo trecho, com este [text].
  ReviewComment saying(String text) => ReviewComment(
    id: id,
    section: section,
    from: from,
    to: to,
    excerpt: excerpt,
    text: text,
    marks: marks,
    diff: diff,
    quote: quote,
  );

  /// "linha 9" ou "linhas 9–11": a seção de um comentário no código.
  static String linesLabel(int from, int to) =>
      from == to ? 'linha $from' : 'linhas $from–$to';

  /// O mesmo comentário, com as linhas onde [shift] as deixou.
  ReviewComment carried(LineShift shift) {
    final (from: a, to: b) = shift.apply(from, to);
    if (a == from && b == to) return this;
    return ReviewComment(
      id: id,
      section: section == linesLabel(from, to) ? linesLabel(a, b) : section,
      from: a,
      to: b,
      excerpt: excerpt,
      text: text,
      marks: marks,
      diff: diff,
      quote: quote,
    );
  }
}

/// Em que pé está um pedido já enviado. `done` é o turno do agente ter
/// terminado, não a prova de que ficou bom.
enum ReviewProgress {
  sent,
  working,
  needsYou,
  done,
  failed;

  bool get open => this != done && this != failed;
}

/// Um comentário que já foi a [agent].
class SentReview {
  const SentReview(
    this.comment,
    this.agent, {
    this.progress = ReviewProgress.sent,
  });

  final ReviewComment comment;
  final String agent;
  final ReviewProgress progress;

  int get from => comment.from;
  int get to => comment.to;
}

/// A revisão de um arquivo que ainda não foi enviada a [agent].
class PendingReview {
  const PendingReview({
    required this.path,
    required this.agent,
    required this.comments,
  });

  final String path;
  final String agent;
  final List<ReviewComment> comments;

  /// A chave da revisão de um diff: o [id] dele e o [title] que se mostra.
  static String diffKey(String id, String title) => 'diff:$id\n$title';

  /// O nome do arquivo, ou o do diff.
  String get title =>
      path.startsWith('diff:') ? path.split('\n').last : path.split('/').last;
}

/// As revisões pendentes da prévia de markdown, por bancada e arquivo: vivem
/// só na tela, em memória. A prévia junta e manda; o chat do agente mostra a
/// linha "N comentários esperando na revisão de `arquivo`" enquanto ela
/// existir. Também guarda os trechos já enviados nesta sessão, com o andamento
/// que a prévia mostra ao lado deles.
class PreviewReviews {
  final _reviews = <(String, String), PendingReview>{};
  final _sent = <(String, String), List<SentReview>>{};

  /// As linhas de cada arquivo na última vez que as marcas andaram.
  final _texts = <(String, String), List<String>>{};
  final _changes = StreamController<String>.broadcast(sync: true);

  /// A bancada cujas revisões mudaram.
  Stream<String> get changes => _changes.stream;

  PendingReview? of(String workbenchId, String path) =>
      _reviews[(workbenchId, path)];

  /// As revisões pendentes da bancada, na ordem em que começaram.
  List<PendingReview> pending(String workbenchId) => [
    for (final MapEntry(:key, :value) in _reviews.entries)
      if (key.$1 == workbenchId) value,
  ];

  /// Junta [comment] à revisão de [path]; a primeira decide o agente.
  void add(
    String workbenchId,
    String path, {
    required String agent,
    required ReviewComment comment,
  }) {
    final current = _reviews[(workbenchId, path)];
    _reviews[(workbenchId, path)] = PendingReview(
      path: path,
      agent: current?.agent ?? agent,
      comments: [...?current?.comments, comment],
    );
    _changes.add(workbenchId);
  }

  /// Troca [old] por [next] no mesmo lugar da revisão (o comentário reaberto
  /// e editado).
  void replace(
    String workbenchId,
    String path,
    ReviewComment old,
    ReviewComment next,
  ) => _edit(workbenchId, path, [
    for (final c in _reviews[(workbenchId, path)]?.comments ?? const [])
      identical(c.id, old.id) ? next : c,
  ]);

  /// Tira [comment] da revisão; a última que sai a encerra.
  void remove(String workbenchId, String path, ReviewComment comment) =>
      _edit(workbenchId, path, [
        for (final c in _reviews[(workbenchId, path)]?.comments ?? const [])
          if (!identical(c.id, comment.id)) c,
      ]);

  void _edit(String workbenchId, String path, List<ReviewComment> comments) {
    final current = _reviews[(workbenchId, path)];
    if (current == null) return;
    if (comments.isEmpty) {
      _reviews.remove((workbenchId, path));
    } else {
      _reviews[(workbenchId, path)] = PendingReview(
        path: path,
        agent: current.agent,
        comments: comments,
      );
    }
    _changes.add(workbenchId);
  }

  /// A revisão inteira vai para outro agente.
  void retarget(String workbenchId, String path, String agent) {
    final current = _reviews[(workbenchId, path)];
    if (current == null || current.agent == agent) return;
    _reviews[(workbenchId, path)] = PendingReview(
      path: path,
      agent: agent,
      comments: current.comments,
    );
    _changes.add(workbenchId);
  }

  /// Descarta a revisão pendente de [path].
  void clear(String workbenchId, String path) {
    if (_reviews.remove((workbenchId, path)) != null) {
      _changes.add(workbenchId);
    }
  }

  /// O que já foi ao agente nesta sessão, com o andamento.
  List<SentReview> sent(String workbenchId, String path) =>
      List.unmodifiable(_sent[(workbenchId, path)] ?? const []);

  void markSent(
    String workbenchId,
    String path,
    List<ReviewComment> done, {
    required String agent,
  }) {
    (_sent[(workbenchId, path)] ??= []).addAll([
      for (final c in done) SentReview(c, agent),
    ]);
    _changes.add(workbenchId);
  }

  /// Se [agent] ainda tem pedido em aberto na bancada.
  bool waitsFor(String workbenchId, String agent) => _sent.entries.any(
    (e) =>
        e.key.$1 == workbenchId &&
        e.value.any((s) => s.agent == agent && s.progress.open),
  );

  /// Leva os pedidos abertos de [agent] ao andamento que [next] diz.
  void advance(
    String workbenchId,
    String agent,
    ReviewProgress Function(ReviewProgress now) next,
  ) {
    var moved = false;
    for (final MapEntry(:key, :value) in _sent.entries) {
      if (key.$1 != workbenchId) continue;
      for (final (i, s) in value.indexed) {
        if (s.agent != agent || !s.progress.open) continue;
        final to = next(s.progress);
        if (to == s.progress) continue;
        value[i] = SentReview(s.comment, agent, progress: to);
        moved = true;
      }
    }
    if (moved) _changes.add(workbenchId);
  }

  /// Tira a marca de um pedido enviado.
  void dismiss(String workbenchId, String path, SentReview sent) {
    _sent[(workbenchId, path)]?.removeWhere(
      (s) => identical(s.comment.id, sent.comment.id),
    );
    _changes.add(workbenchId);
  }

  /// O arquivo [path] agora tem estas [lines]: as marcas dele andam junto.
  /// Devolve como as linhas andaram, para o comentário ainda aberto.
  LineShift? carry(String workbenchId, String path, List<String> lines) {
    final key = (workbenchId, path);
    final before = _texts[key];
    _texts[key] = lines;
    final shift = before == null ? null : LineShift.between(before, lines);
    if (shift == null) return null;
    var moved = false;
    ReviewComment moving(ReviewComment c) {
      final next = c.carried(shift);
      if (!identical(next, c)) moved = true;
      return next;
    }

    if (_reviews[key] case final review?) {
      _reviews[key] = PendingReview(
        path: path,
        agent: review.agent,
        comments: [for (final c in review.comments) moving(c)],
      );
    }
    if (_sent[key] case final sent?) {
      _sent[key] = [
        for (final s in sent)
          SentReview(moving(s.comment), s.agent, progress: s.progress),
      ];
    }
    if (moved) _changes.add(workbenchId);
    return shift;
  }
}
