import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/entities/message_quote.dart';
import '../../../../core/domain/repository/composer_focus.dart';
import '../../../../core/domain/repository/conversation_requests.dart';
import '../../domain/entities/chat_block.dart';
import '../../domain/entities/chat_completion.dart';
import '../../domain/entities/chat_participant.dart';
import '../../domain/entities/chat_room.dart';
import '../../domain/entities/chat_thread.dart';
import '../../domain/errors/chat_error.dart';
import '../../domain/usecase/chat_actions.dart';

part 'chat_composer_state.dart';

/// Um envio recusado: os trechos de arquivo que iam nele e o erro do core.
typedef ComposerRefusal = ({List<MessageQuote> quotes, ChatError error});

/// O composer do chat: para quem ele manda e o que está citando. O foco e a
/// citação são o que a pessoa escolheu; o destino é derivado deles e de quem
/// ainda vive na conversa, que chega pela thread da [ChatConversationCubit].
class ChatComposerCubit extends Cubit<ChatComposerState> {
  ChatComposerCubit({
    required this.workbenchId,
    required Stream<ChatThread> threads,
    required this._actions,
    required this._requests,
    ComposerFocus? focus,
  }) : _published = focus,
       super(const ComposerNobody()) {
    _subscription = threads.listen((thread) {
      _participants = thread.participants;
      _known |= thread.participants.isNotEmpty;
      _derive();
    });
    _asking = _requests.asked.listen((_) => _arrive());
    _arrive();
  }

  final String workbenchId;
  final ChatActions _actions;
  final ConversationRequests _requests;

  /// Onde o composer conta para quem fala (a revisão da prévia lê).
  final ComposerFocus? _published;
  StreamSubscription<ChatThread>? _subscription;
  StreamSubscription<void>? _asking;
  final _sent = StreamController<void>.broadcast();
  final _arrivals = StreamController<void>.broadcast();
  final _refusals = StreamController<ComposerRefusal>.broadcast();
  final _returned = StreamController<String>.broadcast();
  var _arrived = false;

  var _participants = const <ChatParticipantInfo>[];

  /// Já chegou uma thread com gente: antes dela não se sabe quem vive, e a
  /// thread vazia que abre a assinatura não pode matar a sala aberta ao nascer
  /// (o card do nó ACP). Depois, a lista vazia é "todos saíram".
  var _known = false;
  String? _focus;

  /// "todos" no Para da Geral: a mensagem vai a cada agente vivo.
  var _all = false;

  /// A conversa aberta na coluna: `null` é a Geral, a da bancada; um id é a
  /// conversa daquele participante, e o composer manda para ele.
  String? _room;
  ChatBlock? _quote;

  /// Cada mensagem que o usuário mandou: a thread desce até o fim, mesmo
  /// vindo de um ponto acima dele.
  Stream<void> get sent => _sent.stream;

  /// Cada conversa aberta a pedido de fora: o teclado vai ao composer e a
  /// thread ao fim.
  Stream<void> get arrivals => _arrivals.stream;

  /// A mensagem que o core recusou, com os trechos de arquivo que iam nela:
  /// a tela devolve os chips e mostra o porquê.
  Stream<ComposerRefusal> get refusals => _refusals.stream;

  /// O texto da mensagem recusada, de volta ao campo.
  Stream<String> get returned => _returned.stream;

  /// O chat que acabou de nascer busca a chegada de antes de ele ouvir
  /// [arrivals]: devolve se havia uma e a dá por atendida.
  bool takeArrival() {
    final arrived = _arrived;
    _arrived = false;
    return arrived;
  }

  /// Sem o privado na tela (decisão 68), falar com um agente é pô-lo no Para
  /// da Geral.
  void _arrive() {
    final request = _requests.take(workbenchId);
    if (request == null) return;
    final agent = request.agent;
    if (agent == null) {
      openRoom(null);
    } else if (privateRooms) {
      openRoom(agent);
    } else {
      _room = null;
      focusOn(agent);
    }
    _arrived = true;
    _arrivals.add(null);
  }

  /// Quem ainda roda: terminal fechado continua na coluna, mas não recebe.
  Iterable<ChatParticipantInfo> get _alive =>
      _participants.where((p) => !p.isDead);

  /// Quem o Tab percorre: só agentes vivos. Shell entra por clique — ciclar
  /// por ele no meio de uma conversa entre agentes é parada que não se quer.
  List<ChatParticipantInfo> get _cycleable => [
    for (final p in _alive)
      if (p.isAgent) p,
  ];

  /// O destino: o que está em foco, se ainda vive; senão o primeiro agente
  /// vivo e, sem agente, o primeiro que vive.
  ChatParticipantInfo? get _target =>
      _alive.where((p) => p.id == _focus).firstOrNull ??
      _cycleable.firstOrNull ??
      _alive.firstOrNull;

  void _derive() {
    if (isClosed) return;
    // A conversa de quem saiu da bancada fecha: volta a Geral.
    if (_room != null && _known && !_participants.any((p) => p.id == _room)) {
      _room = null;
    }
    final agents = _cycleable;
    if (_all && _room == null && agents.isNotEmpty) {
      emit(ComposerToAll(agents, quote: _quote));
      return;
    }
    emit(switch (_target) {
      null => ComposerNobody(room: _room),
      final agent when agent.isAgent => ComposerToAgent(
        agent,
        quote: _quote,
        room: _room,
      ),
      final shell => ComposerToShell(shell, quote: _quote, room: _room),
    });
  }

  /// Clicar num participante o põe em foco: é para ele que o composer manda.
  void focusOn(String id) {
    _focus = id;
    _all = false;
    _derive();
  }

  /// "todos" no Para da Geral: manda a cada agente vivo de uma vez.
  void focusAll() {
    _all = true;
    _derive();
  }

  /// Abre uma conversa da coluna: a Geral (`null`) mantém o foco de antes; a
  /// de um participante põe ele em foco.
  void openRoom(String? id) {
    _room = id;
    if (id != null) _focus = id;
    _derive();
  }

  /// Tab no composer alterna entre os agentes vivos; de um shell em foco, vai
  /// ao primeiro. Na conversa de um agente, passa à conversa do próximo.
  void focusNext() {
    final agents = _cycleable;
    if (agents.isEmpty) return;
    final at = agents.indexWhere((a) => a.id == _target?.id);
    final next = agents[(at + 1) % agents.length].id;
    if (_room != null) {
      openRoom(next);
    } else {
      focusOn(next);
    }
  }

  void quote(ChatBlock block) {
    _quote = block;
    _derive();
  }

  void clearQuote() {
    _quote = null;
    _derive();
  }

  /// As sugestões do menu do composer para o texto e o cursor; falha vira
  /// "sem sugestões" — o menu é conforto, não pode atrapalhar quem digita.
  Future<ChatCompletion> complete(String text, int caret, {String? search}) =>
      _actions
          .complete(
            workbenchId,
            text,
            caret,
            to: state.target?.id,
            search: search,
          )
          .catchError(
            (_) => ChatCompletion.none(caret),
            test: (error) => error is ChatError,
          );

  /// Manda a mensagem. Texto vazio não vai; a citação sai junto e se esvazia.
  /// [takeQuotes] entrega os trechos de arquivo dos chips (decisão 94), só
  /// quando a mensagem vai mesmo: sem destino, os chips ficam.
  void send(String text, {List<MessageQuote> Function()? takeQuotes}) {
    final typed = text.trim();
    final to = switch (state) {
      ComposerToAll(:final agents) => [for (final a in agents) a.id],
      final s => [?s.target?.id],
    };
    if (typed.isEmpty || to.isEmpty) return;
    final quotes = takeQuotes?.call() ?? const <MessageQuote>[];
    final quoted = _quote;
    unawaited(
      _actions
          .send(
            workbenchId,
            to: to,
            text: typed,
            quoteKey: _quote?.messageKey,
            quotes: quotes,
            // Da conversa de um agente sai privado; da Geral, para todos.
            private: _room != null,
          )
          .catchError((Object error) {
            if (_refusals.isClosed) return;
            if (_quote == null && quoted != null) {
              _quote = quoted;
              _derive();
            }
            _returned.add(typed);
            _refusals.add((quotes: quotes, error: error as ChatError));
          }, test: (error) => error is ChatError),
    );
    _quote = null;
    _derive();
    _sent.add(null);
  }

  @override
  void onChange(Change<ChatComposerState> change) {
    super.onChange(change);
    final target = change.nextState.target;
    _published?.publish(
      workbenchId,
      agent: target != null && target.isAgent ? target.id : null,
      agents: [for (final p in _cycleable) p.id],
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _asking?.cancel();
    await _sent.close();
    await _arrivals.close();
    await _refusals.close();
    await _returned.close();
    return super.close();
  }
}
