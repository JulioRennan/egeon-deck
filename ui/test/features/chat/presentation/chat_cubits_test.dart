import 'dart:async';

import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_room.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_thread.dart';
import 'package:egeon_deck/features/chat/domain/repository/conversation_requests.dart';
import 'package:egeon_deck/features/chat/domain/usecase/chat_actions.dart';
import 'package:egeon_deck/features/chat/domain/usecase/watch_chat.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_composer_cubit.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_conversation_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_chat_repository.dart';
import '../../../support/pump.dart';

/// Os três cubits do chat: a conversa assina o core; composer e painel seguem
/// a thread dela, e o que passa (mandou, a fila foi recusada) sai como evento.
void main() {
  const front = ChatParticipantInfo(
    id: 'front',
    address: 'deck/front',
    isAgent: true,
  );
  const back = ChatParticipantInfo(
    id: 'back',
    address: 'deck/back',
    isAgent: true,
  );
  const sh = ChatParticipantInfo(
    id: 'sh',
    address: 'deck/sh',
    isAgent: false,
    screen: 'wb.sh',
  );
  const deadBack = ChatParticipantInfo(
    id: 'back',
    address: 'deck/back',
    isAgent: true,
    activity: 'dead',
  );

  late FakeChatRepository repository;
  late StreamController<ChatThread> threads;
  late ConversationRequests requests;

  setUp(() {
    repository = FakeChatRepository();
    threads = StreamController<ChatThread>.broadcast();
    requests = ConversationRequests();
  });
  tearDown(() => threads.close());

  ChatComposerCubit composer() {
    final cubit = ChatComposerCubit(
      workbenchId: 'wb',
      threads: threads.stream,
      actions: ChatActions(repository),
      requests: requests,
    );
    addTearDown(cubit.close);
    return cubit;
  }

  Future<void> people(List<ChatParticipantInfo> list) async {
    threads.add(ChatThread(participants: list));
    await pump();
  }

  group('o composer', () {
    test(
      'a sala aberta ao nascer espera a gente; sumir todo mundo a fecha',
      () async {
        final cubit = composer()..openRoom('front');
        await people(const []);
        expect(cubit.state.room, 'front');
        await people(const [front]);
        expect(cubit.state.room, 'front');
        await people(const []);
        expect(cubit.state.room, isNull);
      },
    );

    test('sem ninguém vivo não manda para ninguém', () async {
      final cubit = composer();
      await people(const [deadBack]);
      expect(cubit.state, isA<ComposerNobody>());
      cubit.send('oi');
      expect(repository.sent, isEmpty);
    });

    test('vai ao primeiro agente vivo; o Tab passa pelos agentes', () async {
      final cubit = composer();
      await people(const [sh, front, back]);
      expect(cubit.state, isA<ComposerToAgent>());
      expect(cubit.state.target?.id, 'front');
      cubit.focusNext();
      expect(cubit.state.target?.id, 'back');
      cubit.focusNext();
      expect(cubit.state.target?.id, 'front', reason: 'o shell fica fora');
    });

    test('shell em foco é o terminal no lugar da thread', () async {
      final cubit = composer();
      await people(const [front, sh]);
      cubit.focusOn('sh');
      expect(
        cubit.state,
        isA<ComposerToShell>().having((s) => s.target?.screen, 'tela', 'wb.sh'),
      );
    });

    test('o foco que morre cai no primeiro agente vivo', () async {
      final cubit = composer();
      await people(const [front, back]);
      cubit.focusOn('back');
      expect(cubit.state.target?.id, 'back');
      await people(const [front, deadBack]);
      expect(cubit.state.target?.id, 'front');
    });

    test('mandar avisa a thread e leva a citação junto, uma vez', () async {
      final cubit = composer();
      final sent = <void>[];
      final listening = cubit.sent.listen(sent.add);
      await people(const [front]);
      cubit.send('  ');
      expect(sent, isEmpty, reason: 'texto vazio não vai');
      cubit.send('oi');
      await pump();
      expect(sent, hasLength(1));
      expect(repository.sent.single.to, ['front']);
      await listening.cancel();
    });
  });

  test('quem segue a conversa começa pela thread de agora', () async {
    final conversation = ChatConversationCubit(
      workbenchId: 'wb',
      watch: WatchChat(repository),
      actions: ChatActions(repository),
    );
    addTearDown(conversation.close);
    expect(conversation.state, isA<ChatOpening>());
    final first = await conversation.threads.first;
    expect(first.blocks, isEmpty);
  });

  group('conversa pedida de fora', () {
    test('com o privado guardado, o agente vai ao Para da Geral', () async {
      final cubit = composer();
      await people([front, back]);
      var arrivals = 0;
      final heard = cubit.arrivals.listen((_) => arrivals++);
      addTearDown(heard.cancel);
      requests.ask(const ConversationRequest('wb', agent: 'back'));
      await pump();
      expect(arrivals, 1);
      expect(cubit.state.room, isNull);
      expect(cubit.state.target?.id, 'back');
    });

    test('pedida antes do chat nascer, vale quando a thread chega', () async {
      requests.ask(const ConversationRequest('wb', agent: 'back'));
      final cubit = composer();
      expect(cubit.takeArrival(), isTrue);
      expect(cubit.takeArrival(), isFalse);
      await people([front, back]);
      expect(cubit.state.target?.id, 'back');
    });

    test('a de outra bancada não é deste chat', () async {
      final cubit = composer();
      requests.ask(const ConversationRequest('outra', agent: 'back'));
      await pump();
      expect(cubit.takeArrival(), isFalse);
      expect(requests.take('outra')?.agent, 'back', reason: 'segue esperando');
    });

    test('a conversa fecha quando saem todos, não antes de chegarem', () async {
      privateRooms = true;
      addTearDown(() => privateRooms = false);
      requests.ask(const ConversationRequest('wb', agent: 'back'));
      final cubit = composer();
      await people([]);
      expect(cubit.state.room, 'back', reason: 'a thread ainda não chegou');
      await people([front, back]);
      await people([]);
      expect(cubit.state.room, isNull);
    });

    test('com o privado na tela, abre a conversa do agente', () async {
      privateRooms = true;
      addTearDown(() => privateRooms = false);
      requests.ask(const ConversationRequest('wb', agent: 'back'));
      final cubit = composer();
      await people([front, back]);
      expect(cubit.state.room, 'back');
      requests.ask(const ConversationRequest('wb'));
      await pump();
      expect(cubit.state.room, isNull);
    });
  });
}
