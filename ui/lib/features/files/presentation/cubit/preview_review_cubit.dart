import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/markdown.dart';
import '../../../../core/domain/repository/preview_reviews.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/review_file.dart';

part 'preview_review_state.dart';

/// A revisão de um markdown na prévia (decisão 98): o comentário aberto, os
/// juntados à espera e o agente que vai recebê-los. O destino é o último que
/// editou o arquivo, senão o do composer do chat; quem escolhe outro no
/// cabeçalho do comentário vence os dois.
class PreviewReviewCubit extends Cubit<PreviewReviewState> {
  PreviewReviewCubit({
    required this.path,
    required this._review,
    Stream<List<String>>? nodes,
  }) : super(const ReviewIdle()) {
    _changes = _review.changes.listen((_) => _refresh());
    _nodes = nodes?.listen(
      (agents) {
        if (listEquals(_canvas, agents)) return;
        _canvas = agents;
        _refresh();
      },
      onError: (Object error) {
        if (error is! FilesError) throw error;
      },
    );
    _refresh();
  }

  final String path;
  final ReviewFile _review;
  StreamSubscription<void>? _changes;
  StreamSubscription<List<String>>? _nodes;

  /// Os nós de agente do canvas: a última reserva, depois dos que mexeram
  /// na bancada.
  List<String> _canvas = const [];

  String? _author;
  String? _chosen;
  List<String> _bench = const [];
  ReviewDraft? _draft;
  var _sending = false;

  final _failures = StreamController<FilesError>.broadcast();

  /// Cada envio recusado, uma vez.
  Stream<FilesError> get failures => _failures.stream;

  /// Quem editou o arquivo por último (o `last` do tópico).
  void author(String? node) {
    if (_author == node) return;
    _author = node;
    _refresh();
  }

  /// Os agentes que mexeram na bancada (o `files/<bancada>`): o destino
  /// quando o arquivo não tem autor e o composer do chat não está na tela.
  void bench(List<String> agents) {
    if (listEquals(_bench, agents)) return;
    _bench = agents;
    _refresh();
  }

  /// Abre o comentário sobre [draft] (a seleção, ou o bloco do marcador).
  void start(ReviewDraft draft) {
    _draft = draft;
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

  /// "Adicionar à revisão" (↵).
  void add(String text) {
    final draft = _draft;
    final agent = state.agent;
    if (draft == null || agent == null || text.trim().isEmpty) return;
    _draft = null;
    _review.add(path, agent: agent, comment: draft.comment(text));
    _refresh();
  }

  /// "Enviar agora" (⌘↵): só este comentário, na hora.
  Future<void> sendNow(String text) async {
    final draft = _draft;
    final agent = state.agent;
    if (draft == null || agent == null || text.trim().isEmpty) return;
    await _sendWith(
      () => _review.send(path, agent: agent, comments: [draft.comment(text)]),
      onDone: () => _draft = null,
    );
  }

  /// "Enviar revisão": todos os juntados num `chat_send` só.
  Future<void> sendAll() => _sendWith(() => _review.sendPending(path));

  /// "Descartar" da barra.
  void discard() => _review.discard(path);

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
    } on FilesError catch (error) {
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
        focus.agents.firstOrNull ??
        _bench.firstOrNull ??
        _canvas.firstOrNull;
    final agents = <String>[
      ?agent,
      for (final a in focus.agents)
        if (a != agent) a,
      if (_author != null &&
          _author != agent &&
          !focus.agents.contains(_author))
        _author!,
    ];
    for (final a in [..._bench, ..._canvas]) {
      if (!agents.contains(a)) agents.add(a);
    }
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
    await _nodes?.cancel();
    await _failures.close();
    return super.close();
  }
}
