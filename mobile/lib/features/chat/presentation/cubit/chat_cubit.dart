import 'dart:async';

import 'package:egeon_client/core/domain/entities/message_quote.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_room.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_thread.dart';
import 'package:egeon_client/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_client/features/chat/domain/errors/chat_error.dart';
import 'package:egeon_client/features/chat/domain/repository/chat_repository.dart';
import 'package:egeon_client/features/chat/domain/usecase/watch_chat.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/doing.dart';
import '../../domain/chat_message.dart';

part 'chat_state.dart';

/// A conversa de uma bancada no celular: o que se disse, quem trabalha agora e
/// para quem vai o que se escreve.
class ChatCubit extends Cubit<ChatState> {
  ChatCubit({required this.benchId, required this._chat, this._to})
    : super(const ChatOpening()) {
    _subscription = WatchChat(_chat)(benchId).listen((thread) {
      _thread = thread;
      _derive();
    });
  }

  /// O valor de [sendTo] que manda a todos.
  static const everyone = '*';

  final String benchId;
  final ChatRepository _chat;
  late final StreamSubscription<ChatThread> _subscription;

  var _thread = const ChatThread();
  String? _to;
  var _queued = false;
  var _quotes = const <MessageQuote>[];

  /// Para quem vai o que se escreve; [everyone], para todos.
  void sendTo(String id) {
    _to = id;
    _derive();
  }

  void queueNext({required bool on}) {
    _queued = on;
    _derive();
  }

  void cite(MessageQuote quote) {
    if (_quotes.contains(quote)) return;
    _quotes = [..._quotes, quote];
    _derive();
  }

  void uncite(MessageQuote quote) {
    _quotes = [..._quotes]..remove(quote);
    _derive();
  }

  /// Vai com o que se citou. Recusado, falha com o `ChatError`.
  Future<void> send(String text) async {
    final now = state;
    if (now is! ChatShown || now.to.isEmpty) return;
    await _chat.send(
      benchId,
      to: [for (final agent in now.to) agent.id],
      text: text,
      quotes: now.quotes,
    );
    _quotes = [
      for (final quote in _quotes)
        if (!now.quotes.contains(quote)) quote,
    ];
    _derive();
  }

  Future<void> sendNow(String messageKey) => _chat.sendNow(benchId, messageKey);

  void toggle(String block) => _quiet(_chat.toggleStep(benchId, block));

  void cycle(String block) => _quiet(_chat.cycleGroup(benchId, block));

  void loadMore() => _quiet(_chat.loadMore(benchId));

  /// Você mexeu na conversa: o "terminou" dos agentes sai daqui e do
  /// computador.
  void touched() {
    if (_thread.participants.any((p) => p.activity == 'waiting')) {
      _quiet(_chat.seen(benchId));
    }
  }

  /// O que a tela pede sozinha, ou que se refaz com outro toque: falhar não
  /// merece aviso.
  Future<void> _quiet(Future<void> sent) async {
    try {
      await sent;
    } on ChatError {
      return;
    }
  }

  void _derive() {
    if (isClosed) return;
    final agents = [
      for (final p in _thread.participants)
        if (p.isAgent) p,
    ];
    final to = _recipients(agents);
    emit(
      ChatShown(
        messages: messagesOf(benchBlocks(_thread.blocks, withPrivate: true)),
        agents: agents,
        busy: [
          for (final agent in agents)
            if (_busy.contains(agent.activity))
              (agent: agent, doing: doing(_thread, agent.id) ?? _status(agent)),
        ],
        to: to,
        everyone: _to == everyone,
        permissions: _thread.permissions,
        queued: _queued,
        queues: [for (final queue in _thread.queues) queue.id],
        quotes: _quotes,
      ),
    );
  }

  static const _busy = {'starting', 'working', 'retrying', 'background'};

  static String _status(ChatParticipantInfo agent) =>
      agent.status.isEmpty ? 'trabalhando' : agent.status;

  List<ChatParticipantInfo> _recipients(List<ChatParticipantInfo> agents) {
    final alive = [
      for (final a in agents)
        if (!a.isDead) a,
    ];
    if (_to == everyone) return alive;
    return [
      ?(alive.where((a) => a.id == _to).firstOrNull ??
          alive.where((a) => a.maestro).firstOrNull ??
          alive.firstOrNull),
    ];
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
