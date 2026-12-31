import 'package:egeon_client/features/chat/domain/errors/chat_error.dart';
import 'package:egeon_client/features/chat/domain/repository/socket_chat_repository.dart';
import 'package:egeon_client/features/node/queue/domain/repository/socket_queue_repository.dart';
import 'package:egeon_mobile/core/domain/repository/owner_check.dart';
import 'package:egeon_mobile/features/bench/presentation/page/bench_page.dart';
import 'package:egeon_mobile/features/chat/presentation/cubit/chat_cubit.dart';
import 'package:egeon_mobile/features/queue/presentation/cubit/queues_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/design_team.dart';
import '../support/fake_computer.dart';
import '../support/phone.dart';

void main() {
  group('a conversa', () {
    late FakeComputer computer;
    late ChatCubit chat;

    ChatShown shown() => chat.state as ChatShown;

    setUp(() async {
      computer = FakeComputer();
      chat = ChatCubit(
        benchId: 'w1',
        chat: SocketChatRepository(computer.client),
      );
      await computer.client.whenConnected;
      computer.chat(
        'w1',
        people: [person('front'), person('back', maestro: true)],
        blocks: [
          prompt('m1', 'front', 'arruma o botão'),
          prose('m2', 'front', 'arrumado'),
          prompt('m3', 'back', 'cria a rota'),
        ],
      );
      await chat.stream.firstWhere((s) => s is ChatShown);
    });
    tearDown(() async {
      await chat.close();
      await computer.client.dispose();
    });

    test('mostra a bancada inteira e escreve ao maestro', () {
      expect(shown().messages, hasLength(3));
      expect(shown().to.single.id, 'back');
    });

    test('escolher um agente muda para quem vai, não o que se vê', () {
      chat.sendTo('front');
      expect(shown().to.single.id, 'front');
      expect(shown().messages, hasLength(3));
    });

    test('manda a quem está escolhido, ou a todos', () async {
      await chat.send('oi');
      expect(computer.of('chat_send').single['to'], ['back']);
      chat.sendTo(ChatCubit.everyone);
      await chat.send('todos');
      expect(computer.of('chat_send').last['to'], ['front', 'back']);
    });

    test('a recusa sai como erro da conversa', () async {
      computer.refusals['chat_send'] = 'o agente saiu';
      await expectLater(chat.send('oi'), throwsA(isA<ChatError>()));
    });

    test('mexer na conversa apaga o "terminou"', () async {
      chat.touched();
      expect(computer.of('chat_seen'), isEmpty);
      computer.chat(
        'w1',
        rev: 2,
        people: [person('back', activity: 'waiting')],
      );
      await chat.stream.firstWhere(
        (s) => s is ChatShown && s.agents.length == 1,
      );
      chat.touched();
      await pumpEventQueue();
      expect(computer.of('chat_seen'), hasLength(1));
    });

    test('a fila de um agente nasce no primeiro item, já andando', () async {
      computer.replies['chat_new_queue'] = {'node': 'fila'};
      final queues = QueuesCubit(
        'w1',
        SocketQueueRepository(computer.client, 'w1'),
        SocketChatRepository(computer.client),
      );
      await queues.add('depois', 'back');
      expect(computer.of('chat_new_queue').single['agent'], 'back');
      expect(computer.of('queue_add').single['text'], 'depois');
      expect(computer.of('queue_set').single['auto'], isTrue);
      await queues.close();
    });
  });

  group('na tela', () {
    late FakeComputer computer;
    setUp(() => computer = designComputer());

    Future<void> open(
      WidgetTester tester, {
      String bench = 'loja',
      bool guarded = false,
      OwnerAnswer owner = OwnerAnswer.yes,
    }) => showPhone(
      tester,
      BenchPage(benchId: bench),
      computer: computer,
      guarded: guarded,
      owner: owner,
    );

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)).last, warnIfMissed: false);
      await settle(tester);
    }

    testWidgets('permitir manda a resposta do pedido uma vez', (tester) async {
      await open(tester);
      expect(find.text('npm run build'), findsOneWidget);
      await tap(tester, 'allow');
      final sent = computer.of('permission_answer').single;
      expect((sent['request'], sent['answer']), ('p1', 'allow'));
      await leavePhone(tester);
    });

    testWidgets('com a biometria recusada, permitir não vai e negar vai', (
      tester,
    ) async {
      await open(tester, guarded: true, owner: OwnerAnswer.no);
      await tap(tester, 'allow');
      await tap(tester, 'always');
      expect(computer.of('permission_answer'), isEmpty);
      await tap(tester, 'deny');
      expect(computer.of('permission_answer').single['answer'], 'deny');
      await leavePhone(tester);
    });

    testWidgets('pergunta só vai depois de escolher', (tester) async {
      await open(tester, bench: 'pagamentos');
      await tap(tester, 'answer');
      expect(computer.of('permission_answer'), isEmpty);
      await tester.tap(find.text('Produção'));
      await settle(tester);
      await tap(tester, 'answer');
      expect(computer.of('permission_answer').single['choice'], 'Produção');
      await leavePhone(tester);
    });

    testWidgets('outra resposta recusa a pergunta e vira mensagem', (
      tester,
    ) async {
      await open(tester, bench: 'pagamentos');
      await tester.enterText(
        find.byKey(const ValueKey('other-answer')),
        'usa o de homologação',
      );
      await settle(tester);
      await tap(tester, 'answer');
      expect(computer.of('permission_answer').single['answer'], 'deny');
      final sent = computer.of('chat_send').single;
      expect(sent['to'], ['gateway']);
      expect(sent['text'], contains('usa o de homologação'));
      await leavePhone(tester);
    });

    testWidgets('o texto recusado volta para o campo', (tester) async {
      computer.refusals['chat_send'] = 'não';
      await open(tester);
      await tester.enterText(find.byKey(const ValueKey('composer')), 'oi');
      await settle(tester);
      await tap(tester, 'send');
      expect(find.text('oi'), findsOneWidget);
      await leavePhone(tester);
    });
  });
}
