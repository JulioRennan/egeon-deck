import 'dart:async';

import 'package:egeon_deck/core/domain/entities/message_quote.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/errors/chat_error.dart';
import 'package:egeon_deck/core/domain/repository/file_quotes.dart';
import 'package:egeon_deck/core/domain/repository/message_reveals.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_file_quotes_cubit.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_room.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_thread.dart';
import 'package:egeon_deck/core/domain/repository/conversation_requests.dart';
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

    test('o chat não fala com shell: pedir um não muda o destino', () async {
      final cubit = composer();
      await people(const [sh, front]);
      cubit.focusOn('sh');
      expect(cubit.state.target?.id, 'front');
      await people(const [sh]);
      expect(cubit.state, isA<ComposerNobody>());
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

    test(
      'os trechos de arquivo saem com a mensagem; sem destino, ficam',
      () async {
        final quotes = FileQuotes();
        final chips = ChatFileQuotesCubit(workbenchId: 'wb', quotes: quotes);
        addTearDown(chips.close);
        const cart = MessageQuote(path: 'src/cart.ts', from: 14, to: 16);
        quotes
          ..add('wb', cart)
          ..add('wb', cart)
          ..add('outra', cart);
        await pump();
        expect(chips.state, [cart], reason: 'a mesma citação entra uma vez');

        final cubit = composer();
        await people(const [deadBack]);
        cubit.send('isto', takeQuotes: chips.take);
        expect(chips.state, [cart], reason: 'sem ninguém, o chip fica');

        await people(const [front]);
        cubit.send('isto', takeQuotes: chips.take);
        await pump();
        expect(repository.fileQuotes.single, [cart]);
        expect(chips.state, isEmpty);
        expect(quotes.of('outra'), [cart], reason: 'cada bancada com as suas');
      },
    );

    test(
      'envio recusado: o texto e os chips voltam, com o erro do core',
      () async {
        final quotes = FileQuotes();
        final chips = ChatFileQuotesCubit(workbenchId: 'wb', quotes: quotes);
        addTearDown(chips.close);
        const cart = MessageQuote(path: 'src/cart.ts', from: 14, to: 16);
        quotes.add('wb', cart);
        await pump();
        final cubit = composer();
        await people(const [front]);
        final refusals = <ComposerRefusal>[];
        final returned = <String>[];
        cubit.refusals.listen(refusals.add);
        cubit.returned.listen(returned.add);
        repository.refuseSend = const ChatRefused('o arquivo não existe mais');
        cubit.send('olha isto', takeQuotes: chips.take);
        await pump();
        expect(chips.state, isEmpty, reason: 'saíram com a mensagem');
        expect(returned, ['olha isto']);
        expect(refusals.single.quotes, [cart]);
        expect(
          (refusals.single.error as ChatRefused).message,
          'o arquivo não existe mais',
        );
        chips.restore(refusals.single.quotes);
        await pump();
        expect(chips.state, [cart]);
      },
    );
  });

  test('"Ver turno": o pedido de antes e o de depois viram chat_reveal; só '
      'quem segue gasta o pedido', () async {
    final reveals = MessageReveals()..ask('wb', 'r|u9');
    ChatConversationCubit make() {
      final cubit = ChatConversationCubit(
        workbenchId: 'wb',
        watch: WatchChat(repository),
        actions: ChatActions(repository),
        reveals: reveals,
      );
      addTearDown(cubit.close);
      return cubit;
    }

    final dock = make();
    final page = make();
    final shown = <String>[];
    final failed = <ChatError>[];
    page.revealed.listen(shown.add);
    page.revealFailures.listen(failed.add);
    page.followReveals();
    await pump();
    expect(shown, ['r|u9'], reason: 'o pedido de antes de nascer');
    reveals
      ..ask('outra', 'r|u1')
      ..ask('wb', 'r|u12');
    await pump();
    expect(shown, ['r|u9', 'r|u12']);
    expect(repository.reveals, ['r|u9', 'r|u12']);
    expect(reveals.take('outra'), 'r|u1', reason: 'cada bancada com o seu');

    repository.refuseReveal = const ChatRefused('não está nesta conversa');
    reveals.ask('wb', 'r|u99');
    await pump();
    expect(shown, hasLength(2));
    expect(failed.single, isA<ChatRefused>());
    expect(dock.state, isA<ChatConversationState>());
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
