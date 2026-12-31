import 'dart:async';

import 'package:egeon_client/core/domain/entities/message_quote.dart';
import 'package:egeon_client/core/domain/repository/preview_reviews.dart';
import 'package:egeon_client/features/preview/domain/errors/preview_error.dart';
import 'package:egeon_client/features/preview/domain/usecase/review_preview.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'review_state.dart';

/// Os comentários de um documento (decisão 163): o trecho que o dedo escolheu,
/// o que se escreve sobre ele e os que já esperam na revisão. Quem recebe é o
/// que o computador escolheria (decisão 98), até você trocar.
class ReviewCubit extends Cubit<ReviewState> {
  ReviewCubit({required this.path, required this._review})
    : super(const ReviewIdle()) {
    _changes = _review.changes.listen((_) => _derive());
    _agents = _review.agents.listen(
      (agents) {
        _bench = agents;
        _derive();
      },
      // O próximo quadro do tópico corrige a lista.
      onError: (Object error) {
        if (error is! PreviewError) throw error;
      },
    );
    _derive();
  }

  final String path;
  final ReviewPreview _review;
  late final StreamSubscription<void> _changes;
  late final StreamSubscription<List<String>> _agents;

  var _bench = const <String>[];
  String? _author;
  String? _chosen;

  /// O trecho em mãos, com o que já se escreveu.
  ReviewComment? _passage;
  var _writing = false;
  var _sending = false;

  /// Quem gravou o arquivo por último.
  void author(String? node) {
    if (_author == node) return;
    _author = node;
    _derive();
  }

  /// O arquivo agora tem estas [lines]: as marcas e o que se escreve andam com
  /// o trecho.
  void carry(List<String> lines) {
    final shift = _review.carry(path, lines);
    if (shift == null) return;
    _passage = _passage?.carried(shift);
    _derive();
  }

  /// O sinal de um pedido sai da margem.
  void dismiss(SentReview sent) => _review.dismiss(path, sent);

  /// O dedo escolheu [passage]. Falso se há um comentário aberto, que não se
  /// perde por um toque.
  bool choose(ReviewComment passage) {
    if (_writing || _sending) return false;
    _passage = passage;
    _derive();
    return true;
  }

  /// A seleção acabou sem virar comentário.
  void unchoose() {
    if (!_writing) drop();
  }

  /// Escreve sobre o trecho escolhido.
  void write() {
    if (_passage == null) return;
    _writing = true;
    _derive();
  }

  /// Abre o comentário sobre [passage]: um já juntado, ou o bloco inteiro.
  void open(ReviewComment passage) {
    if (_writing || _sending) return;
    _passage = passage;
    write();
  }

  /// O que está no campo: sair da prévia e voltar o encontra.
  void typed(String text) => _passage = _passage?.saying(text);
  String get draft => _passage?.text ?? '';

  void drop() {
    if (_sending) return;
    _passage = null;
    _writing = false;
    _derive();
  }

  /// O trecho como vai ao campo da conversa, sem comentário.
  MessageQuote? get quote => switch (_passage) {
    final passage? => reviewQuote(path, passage),
    null => null,
  };

  /// A revisão inteira passa a ir para [agent].
  void retarget(String agent) {
    _chosen = agent;
    _review.retarget(path, agent);
    _derive();
  }

  /// "Adicionar à revisão".
  void add() {
    final passage = _passage;
    final agent = state.agent;
    if (passage == null || agent == null || passage.text.trim().isEmpty) return;
    final said = passage.saying(passage.text.trim());
    _passage = null;
    _writing = false;
    if (_joined(passage)) {
      _review.replace(path, passage, said);
    } else {
      _review.add(path, agent: agent, comment: said);
    }
    _derive();
  }

  /// "Enviar agora": só este. Recusado, falha com o `PreviewError` e o
  /// comentário fica aberto.
  Future<void> sendNow() async {
    final passage = _passage;
    final agent = state.agent;
    if (passage == null || agent == null || passage.text.trim().isEmpty) return;
    await _send(() async {
      await _review.send(path, agent: agent, comments: [passage]);
      _passage = null;
      _writing = false;
      if (_joined(passage)) _review.remove(path, passage);
    });
  }

  /// "Enviar revisão": todos os juntados numa mensagem só.
  Future<void> sendAll() => _send(() => _review.sendPending(path));

  void discard() => _review.discard(path);

  /// Tira [comment] da revisão, e fecha o que se escrevia nele.
  void remove(ReviewComment comment) {
    if (_sending) return;
    if (identical(_passage?.id, comment.id)) {
      _passage = null;
      _writing = false;
    }
    _review.remove(path, comment);
    _derive();
  }

  bool _joined(ReviewComment comment) =>
      _review.pending(path)?.comments.any((c) => identical(c.id, comment.id)) ??
      false;

  Future<void> _send(Future<void> Function() ask) async {
    if (_sending) return;
    _sending = true;
    _derive();
    try {
      await ask();
    } finally {
      _sending = false;
      _derive();
    }
  }

  void _derive() {
    if (isClosed) return;
    final review = _review.pending(path);
    final told =
        _chosen ??
        review?.agent ??
        _author ??
        _review.focus.agent ??
        _bench.firstOrNull;
    final pending = review?.comments ?? const <ReviewComment>[];
    final sent = _review.sent(path);
    final passage = _passage;
    emit(
      passage == null
          ? ReviewIdle(
              pending: pending,
              agent: told,
              agents: _bench,
              sent: sent,
              sending: _sending,
            )
          : _writing
          ? ReviewWriting(
              passage,
              pending: pending,
              agent: told,
              agents: _bench,
              sent: sent,
              sending: _sending,
            )
          : ReviewChoosing(
              passage,
              pending: pending,
              agent: told,
              agents: _bench,
              sent: sent,
            ),
    );
  }

  @override
  Future<void> close() async {
    await _changes.cancel();
    await _agents.cancel();
    return super.close();
  }
}
