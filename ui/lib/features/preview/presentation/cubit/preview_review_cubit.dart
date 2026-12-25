import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/markdown.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../../../../core/domain/repository/preview_reviews.dart';
import '../../domain/errors/preview_error.dart';
import '../../domain/usecase/review_preview.dart';

part 'preview_review_state.dart';

/// A revisão de um markdown na prévia (decisão 98): o comentário aberto, os
/// juntados à espera e o agente que vai recebê-los. O destino é o último que
/// editou o arquivo, senão o do composer do chat, senão o primeiro agente da
/// bancada (`files/<bancada>.agents`); quem escolhe outro no cabeçalho do
/// comentário vence todos.
class PreviewReviewCubit extends Cubit<PreviewReviewState> {
  PreviewReviewCubit({
    required this.path,
    required this._review,
    this.private = false,
  }) : super(const ReviewIdle()) {
    _changes = _review.changes.listen((_) => _refresh());
    _agents = _review.agents.listen(
      bench,
      // O próximo quadro do tópico corrige a lista.
      onError: (Object error) {
        if (error is! PreviewError) throw error;
      },
    );
    _refresh();
  }

  final String path;

  /// Os pedidos vão pela conversa só com o agente (a do mini chat).
  final bool private;
  final ReviewPreview _review;
  StreamSubscription<void>? _changes;
  StreamSubscription<List<String>>? _agents;

  String? _author;
  String? _chosen;
  List<String> _bench = const [];
  ReviewDraft? _draft;
  var _sending = false;

  final _failures = StreamController<PreviewError>.broadcast();

  /// Cada envio recusado, uma vez.
  Stream<PreviewError> get failures => _failures.stream;

  /// Quem editou o arquivo por último (o `last` do tópico).
  void author(String? node) {
    if (_author == node) return;
    _author = node;
    _refresh();
  }

  /// Os agentes da bancada (`files/<bancada>.agents`, na ordem do canvas):
  /// a lista de destinos e, sem outro, o primeiro deles.
  void bench(List<String> agents) {
    if (listEquals(_bench, agents)) return;
    _bench = agents;
    _refresh();
  }

  /// Abre o comentário sobre [draft] (a seleção, ou o bloco do marcador).
  void start(ReviewDraft draft) {
    if (state is ReviewSending) return;
    _draft = draft;
    _refresh();
  }

  /// Clique no trecho de um comentário juntado: a caixa reabre com ele.
  void reopen(ReviewComment comment) {
    if (state is ReviewSending) return;
    _draft = ReviewDraft.reopening(comment);
    _refresh();
  }

  void cancel() {
    if (_draft == null) return;
    _draft = null;
    _refresh();
  }

  /// "para `agente`": a revisão inteira vai para [agent].
  void retarget(String agent) {
    _chosen = agent;
    _review.retarget(path, agent);
    _refresh();
  }

  /// Tab na caixa: o próximo agente da bancada.
  void nextAgent() {
    if (_bench.length < 2) return;
    final at = _bench.indexOf(state.agent ?? '');
    retarget(_bench[(at + 1) % _bench.length]);
  }

  /// O arquivo agora tem estas [lines]: as marcas e a caixa aberta andam com
  /// o trecho.
  void carry(List<String> lines) {
    final shift = _review.carry(path, lines);
    final draft = _draft;
    if (shift == null || draft == null) return;
    final (:from, :to) = shift.apply(draft.from, draft.to);
    if (from == draft.from && to == draft.to) return;
    _draft = draft.moved(from, to);
    _refresh();
  }

  /// "×" num pedido enviado: a marca sai.
  void dismiss(SentReview sent) => _review.dismiss(path, sent);

  /// "Adicionar à revisão" (↵).
  void add(String text) {
    final draft = _draft;
    final agent = state.agent;
    if (draft == null || agent == null || text.trim().isEmpty) return;
    _draft = null;
    if (draft.editing case final old?) {
      _review.replace(path, old, draft.comment(text));
    } else {
      _review.add(path, agent: agent, comment: draft.comment(text));
    }
    _refresh();
  }

  /// "Enviar agora" (⌘↵): só este comentário, na hora.
  Future<void> sendNow(String text) async {
    final draft = _draft;
    final agent = state.agent;
    if (draft == null || agent == null || text.trim().isEmpty) return;
    await _sendWith(
      () => _review.send(
        path,
        agent: agent,
        comments: [draft.comment(text)],
        private: private,
      ),
      onDone: () {
        _draft = null;
        if (draft.editing case final old?) _review.remove(path, old);
      },
    );
  }

  /// "Enviar revisão": todos os juntados num `chat_send` só.
  Future<void> sendAll() =>
      _sendWith(() => _review.sendPending(path, private: private));

  /// "Descartar" da barra: a revisão inteira.
  void discard() => _review.discard(path);

  /// "Apagar" da caixa de um comentário juntado: só ele sai da revisão.
  void delete() {
    if (_draft?.editing case final old?) remove(old);
  }

  /// Tira [comment] da revisão (a lista da barra, o selo, a caixa); a caixa
  /// dele, aberta, fecha junto.
  void remove(ReviewComment comment) {
    if (state is ReviewSending) return;
    if (identical(_draft?.editing?.id, comment.id)) _draft = null;
    _review.remove(path, comment);
    _refresh();
  }

  Future<void> _sendWith(
    Future<void> Function() send, {
    void Function()? onDone,
  }) async {
    if (_sending) return;
    _sending = true;
    _refresh();
    try {
      await send();
      onDone?.call();
    } on PreviewError catch (error) {
      if (!_failures.isClosed) _failures.add(error);
    } finally {
      _sending = false;
      _refresh();
    }
  }

  void _refresh() {
    if (isClosed) return;
    final pending = _review.pending(path);
    final focus = _review.focus;
    final agent =
        _chosen ??
        pending?.agent ??
        _author ??
        focus.agent ??
        _bench.firstOrNull;
    // A escolha no cabeçalho é entre os agentes da bancada; o destino de
    // agora vem primeiro, mesmo que o nó dele tenha saído.
    final agents = <String>[
      ?agent,
      for (final a in _bench)
        if (a != agent) a,
    ];
    final comments = pending?.comments ?? const <ReviewComment>[];
    final sent = _review.sent(path);
    final draft = _draft;
    emit(switch ((_sending, draft)) {
      (true, _) => ReviewSending(
        pending: comments,
        agent: agent,
        agents: agents,
        sent: sent,
        draft: draft,
      ),
      (false, final draft?) => ReviewWriting(
        pending: comments,
        agent: agent,
        agents: agents,
        sent: sent,
        draft: draft,
      ),
      (false, null) => ReviewIdle(
        pending: comments,
        agent: agent,
        agents: agents,
        sent: sent,
      ),
    });
  }

  @override
  Future<void> close() async {
    await _changes?.cancel();
    await _agents?.cancel();
    await _failures.close();
    return super.close();
  }
}
