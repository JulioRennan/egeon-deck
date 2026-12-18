import 'dart:async';

/// Um comentário da revisão de um markdown (decisão 98): o trecho citado
/// ([from]..[to], linhas do arquivo, 1-based), a seção em que ele está e o
/// que se escreveu.
class ReviewComment {
  const ReviewComment({
    required this.section,
    required this.from,
    required this.to,
    required this.excerpt,
    required this.text,
    this.marks = const {},
  });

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
}

/// As revisões pendentes da prévia de markdown, por bancada e arquivo: vivem
/// só na tela, em memória. A prévia junta e manda; o chat do agente mostra a
/// linha "N comentários esperando na revisão de `arquivo`" enquanto ela
/// existir. Também guarda os trechos já enviados nesta sessão, que a prévia
/// marca com ✓.
class PreviewReviews {
  final _reviews = <(String, String), PendingReview>{};
  final _sent = <(String, String), List<({int from, int to})>>{};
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
      identical(c, old) ? next : c,
  ]);

  /// Tira [comment] da revisão; a última que sai a encerra.
  void remove(String workbenchId, String path, ReviewComment comment) =>
      _edit(workbenchId, path, [
        for (final c in _reviews[(workbenchId, path)]?.comments ?? const [])
          if (!identical(c, comment)) c,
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

  /// Os trechos que já foram ao agente nesta sessão.
  List<({int from, int to})> sent(String workbenchId, String path) =>
      List.unmodifiable(_sent[(workbenchId, path)] ?? const []);

  void markSent(String workbenchId, String path, List<ReviewComment> done) {
    (_sent[(workbenchId, path)] ??= []).addAll([
      for (final c in done) (from: c.from, to: c.to),
    ]);
    _changes.add(workbenchId);
  }
}
