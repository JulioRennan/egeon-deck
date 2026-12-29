import 'package:egeon_deck/commons/widgets/bench_glow.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_rooms.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_room.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_composer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_fixtures.dart';
import 'chat_page_test.dart' show deliver, mount;

const _back = {
  'id': 'back',
  'address': 'deck/back',
  'is_agent': true,
  'role': null,
};

/// Uma conversa privada com o back: o seu prompt e a resposta dele.
List<ChatBlock> _withBack(int i) => [
  ChatBlock.fromMap({
    'id': 'p|k$i',
    'message_key': 'p|k$i',
    'kind': 'prompt',
    'private': true,
    'first': true,
    'last': true,
    'depth': 0,
    'mention': false,
    'pending': false,
    'quote': null,
    'at': '1970-01-01T00:20:00.000Z',
    'from': null,
    'text': 'para o back $i',
    'to': _back,
  }),
  ChatBlock.fromMap({
    'id': 'h|k$i',
    'message_key': 'r|k$i',
    'kind': 'header',
    'private': true,
    'first': true,
    'last': false,
    'depth': 0,
    'at': '1970-01-01T00:20:05.000Z',
    'from': _back,
    'quote': null,
    'cost': null,
  }),
  ChatBlock.fromMap({
    'id': 'b|k$i|0',
    'message_key': 'r|k$i',
    'kind': 'prose',
    'private': true,
    'first': false,
    'last': true,
    'depth': 0,
    'from': _back,
    'blocks': [
      {
        'kind': 'paragraph',
        'spans': [
          {'kind': 'text', 'text': 'resposta\ndo back $i'},
        ],
      },
    ],
  }),
];

void main() {
  // O privado está guardado na tela (decisão 68); os testes dele seguem.
  setUp(() => privateRooms = true);
  tearDown(() => privateRooms = false);
  final thread = [...conversation(2), ..._withBack(0)];

  // Com o privado guardado (decisão 68), a coluna só tem a Geral e os
  // terminais, e o que foi privado aparece na Geral: nada some do chat.
  testWidgets('com o privado guardado, tudo fica na Geral, sem a coluna', (
    tester,
  ) async {
    privateRooms = false;
    final repository = await mount(tester, size: const Size(1100, 600));
    await deliver(
      tester,
      repository,
      1,
      thread,
      participants: const [frontInfo, backInfo, shellInfo],
    );
    expect(find.byKey(const ValueKey('participant-front')), findsNothing);
    expect(find.byKey(const ValueKey('participant-back')), findsNothing);
    expect(find.byKey(const ValueKey('chat-column')), findsNothing);
    expect(find.text('para o back 0'), findsOneWidget);
  });

  test('o privado de um agente é só o que foi direto com ele', () {
    expect(
      roomBlocks(thread, 'front'),
      isEmpty,
      reason: 'o que foi pela Geral não entra no privado',
    );
    final back = roomBlocks(thread, 'back').map((b) => b.id).toList();
    expect(back, ['p|k0', 'h|k0', 'b|k0|0']);
    final bench = benchBlocks(thread).map((b) => b.id).toList();
    expect(bench, ['p|u0', 'h|u0', 'b|u0|0', 'p|u1', 'h|u1', 'b|u1|0']);
  });

  test('só imagem: a prévia diz a imagem, e não há o que citar', () {
    final only = imagePrompt(1);
    expect(lastPreview([only])!.text, 'imagem');
    expect(quotableText(only), isNull);
    expect(
      lastPreview([imagePrompt(2, images: 3, text: 'olha')])!.text,
      'olha',
    );
  });

  test('a prévia é a última fala, numa linha, com quem falou e quando', () {
    final last = lastPreview(thread)!;
    expect(last.author, 'back');
    expect(last.text, 'resposta do back 0');
    expect(last.at, DateTime.utc(1970, 1, 1, 0, 20, 5));
    final mine = lastPreview(_withBack(1).take(1).toList())!;
    expect(mine.author, isNull, reason: 'a sua mensagem');
    expect(lastPreview(const []), isNull);
  });

  testWidgets(
    'abrir a conversa de um agente mostra só a dele e manda para ele',
    (tester) async {
      final repository = await mount(tester, size: const Size(1100, 600));
      await deliver(
        tester,
        repository,
        1,
        thread,
        participants: const [frontInfo, backInfo, shellInfo],
      );
      expect(find.byKey(const ValueKey('room-geral')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('chat-wallpaper')),
        findsOneWidget,
        reason: 'a textura no fundo da conversa',
      );
      expect(
        find.byKey(const ValueKey('participant-sh1')),
        findsOneWidget,
        reason: 'os terminais também têm conversa',
      );
      final front = tester.getTopLeft(
        find.byKey(const ValueKey('participant-front')),
      );
      final shell = tester.getTopLeft(
        find.byKey(const ValueKey('participant-sh1')),
      );
      expect(
        front.dy,
        lessThan(shell.dy),
        reason: 'agentes antes de terminais',
      );
      expect(
        find.text('para o back 0'),
        findsNothing,
        reason: 'a conversa privada não aparece na Geral',
      );
      expect(find.text('pergunta 1'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('participant-back')));
      await tester.pump();
      expect(find.text('para o back 0'), findsOneWidget);
      expect(find.text('pergunta 1'), findsNothing, reason: 'a do front não');

      await tester.enterText(find.byType(EditableText), 'oi, back');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pump();
      expect(repository.sent.single.to, ['back']);
      expect(repository.privateSends, ['oi, back'], reason: 'sai privado');

      await tester.tap(find.byKey(const ValueKey('room-geral')));
      await tester.pump();
      expect(
        find.text('pergunta 1'),
        findsOneWidget,
        reason: 'de volta à Geral',
      );
      expect(find.byType(ChatComposer), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'pra todos');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pump();
      expect(repository.privateSends, [
        'oi, back',
      ], reason: 'da Geral sai para todos');
    },
  );

  testWidgets('a cor da bancada contorna só a conversa, não a lista', (
    tester,
  ) async {
    final repository = await mount(
      tester,
      size: const Size(1100, 600),
      colorName: 'blue',
    );
    await deliver(
      tester,
      repository,
      1,
      thread,
      participants: const [frontInfo, backInfo],
    );
    final glow = tester.getRect(find.byType(BenchGlow));
    final list = tester.getRect(find.byType(ChatRooms));
    expect(glow.left, greaterThanOrEqualTo(list.right), reason: 'à direita');
  });
}
