import 'package:egeon_deck/features/chat/presentation/widgets/message_frame.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_face.dart';
import 'package:egeon_deck/commons/utils/agent_identity.dart';
import 'package:egeon_deck/commons/widgets/eg/info_pill.dart';
import 'package:egeon_deck/commons/widgets/eg/spinner.dart';
import 'package:egeon_deck/commons/widgets/eg/status_dot.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_room.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_block_view.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_thread_view.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_fixtures.dart';
import '../../support/eg_host.dart';

const _summary = 'conversa com revisor, chat-ui · 2 mensagens';

const _long =
    'Revisei o diff inteiro e achei três pontos: o primeiro está no bloco da '
    'conversa, o segundo na citação que aponta para dentro dele e o terceiro '
    'no teste que ainda esperava a troca antiga. Nenhum deles muda o que o '
    'usuário manda, mas os três precisam entrar antes do commit, e o último '
    'pede um caso novo cobrindo a conversa ainda em andamento, sem entrega.';

Map<String, Object?> message(
  String id, {
  String from = 'front',
  String to = 'revisor',
  String text = 'Revisar o diff',
  bool full = false,
  Map<String, Object?> extra = const {},
}) => {
  'id': 'cm|$id',
  'key': id,
  'from': from,
  'to': to,
  'at': '2026-11-19T23:31:00',
  'text': text,
  'full': full,
  ...extra,
};

Map<String, Object?> conversationMap({
  bool open = false,
  bool own = false,
  List<Map<String, Object?>> messages = const [],
  Map<String, Object?> extra = const {},
}) => {
  'kind': 'conversation',
  'id': 'c|r|u1',
  'message_key': own ? 'c|r|u1' : 'r|u1',
  'first': own,
  'last': true,
  'depth': own ? 0 : 1,
  'from': front,
  'peers': ['revisor', 'chat-ui'],
  'count': 2,
  'summary': _summary,
  'ongoing': false,
  'live': null,
  'live_by': null,
  'keys': ['p|k1', 'r|k1'],
  'open': open,
  'messages': messages,
  ...extra,
};

final toggled = <String>[];

Future<void> show(
  WidgetTester tester,
  Map<String, Object?> block, {
  double width = 700,
}) {
  toggled.clear();
  return tester.pumpWidget(
    egHost(
      SizedBox(
        width: width,
        child: SingleChildScrollView(
          child: ChatBlockView(
            block: ChatBlock.fromMap(block),
            actions: ChatRowActions(
              onToggleStep: toggled.add,
              onCycleGroup: (_) {},
              onQuote: (_) {},
            ),
          ),
        ),
      ),
      size: const Size(1000, 600),
    ),
  );
}

Finder pair(String text) => find.textContaining(text, findRichText: true);

void main() {
  testWidgets('fechada é uma linha com o resumo; o clique pede para abrir', (
    tester,
  ) async {
    await show(tester, conversationMap());
    expect(pair(_summary), findsOneWidget);
    expect(pair(' para '), findsNothing);
    expect(find.byType(Spinner), findsNothing);
    expect(pair('em andamento'), findsNothing);
    final mouse = tester.widget<MouseRegion>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('conversation-cover')),
            matching: find.byType(MouseRegion),
          )
          .first,
    );
    expect(mouse.cursor, SystemMouseCursors.click);
    await tester.tap(find.byKey(const ValueKey('conversation-cover')));
    expect(toggled, ['c|r|u1']);
  });

  testWidgets('aberta: todas as mensagens em ordem, quem para quem e a hora', (
    tester,
  ) async {
    await show(
      tester,
      conversationMap(
        open: true,
        messages: [
          message('k1'),
          message('k2', from: 'revisor', to: 'front', text: 'Dois problemas'),
        ],
      ),
    );
    expect(pair('front para revisor'), findsOneWidget);
    expect(pair('revisor para front'), findsOneWidget);
    expect(find.text('23:31'), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.text('Revisar o diff')).dy,
      lessThan(tester.getTopLeft(find.text('Dois problemas')).dy),
    );
    expect(find.text('ver mais'), findsNothing, reason: 'cabe em duas linhas');
    final names = tester.widget<RichText>(pair('front para revisor'));
    TextSpan? name;
    names.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'revisor') name = span;
      return name == null;
    });
    expect(
      name!.style!.color,
      agentIdentity('revisor').color(EgeonColors.dark),
    );
    await tester.tap(find.byKey(const ValueKey('conversation-cover')));
    expect(toggled, ['c|r|u1']);
  });

  testWidgets('sem destinatário, só quem mandou', (tester) async {
    await show(
      tester,
      conversationMap(open: true, messages: [message('k1', to: '')]),
    );
    expect(find.text('front', findRichText: true), findsOneWidget);
    expect(pair('front para'), findsNothing);
  });

  testWidgets('texto longo: duas linhas e "ver mais"; aberto, "ver menos"', (
    tester,
  ) async {
    await show(
      tester,
      conversationMap(open: true, messages: [message('k1', text: _long)]),
    );
    expect(tester.widget<Text>(find.text(_long)).maxLines, 2);
    final cut = tester.getSize(find.text(_long)).height;
    await tester.tap(find.text('ver mais'));
    expect(toggled, ['cm|k1']);

    await show(
      tester,
      conversationMap(
        open: true,
        messages: [message('k1', text: _long, full: true)],
      ),
    );
    expect(tester.widget<Text>(find.text(_long)).maxLines, isNull);
    expect(tester.getSize(find.text(_long)).height, greaterThan(cut));
    await tester.tap(find.text('ver menos'));
    expect(toggled, ['cm|k1']);
  });

  testWidgets('o "ver mais" depende da largura', (tester) async {
    const text =
        'Uma frase de tamanho médio que numa coluna larga cabe folgada';
    final open = conversationMap(
      open: true,
      messages: [message('k1', text: text)],
    );
    await show(tester, open);
    expect(find.text('ver mais'), findsNothing);
    await show(tester, open, width: 260);
    expect(find.text('ver mais'), findsOneWidget);
  });

  testWidgets('em andamento: fechada, com spinner e quem faz o quê', (
    tester,
  ) async {
    await show(
      tester,
      conversationMap(
        extra: {
          'ongoing': true,
          'live': {'state': 'thinking'},
          'live_by': 'revisor',
        },
      ),
    );
    // A capa fica só com o resumo; quem trabalha, para quem e o quê vão na
    // linha de baixo, com a conversa fechada.
    expect(pair(_summary), findsOneWidget);
    expect(
      find.textContaining('revisor está trabalhando para front · pensando…'),
      findsOneWidget,
    );
    expect(find.byType(Spinner), findsOneWidget);

    await show(tester, conversationMap(extra: {'ongoing': true}));
    expect(pair('$_summary · em andamento'), findsOneWidget);
    expect(find.byType(Spinner), findsNothing, reason: 'ninguém rodando agora');
  });

  testWidgets('quem espera por você: o ponto de atenção, sem spinner', (
    tester,
  ) async {
    await show(
      tester,
      conversationMap(
        extra: {
          'ongoing': true,
          'live': {'state': 'asking'},
          'live_by': 'revisor',
        },
      ),
    );
    expect(find.textContaining('revisor precisa de você'), findsOneWidget);
    expect(find.byType(StatusDot), findsOneWidget);
    expect(find.byType(Spinner), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a mensagem sendo escrita mostra o que o agente faz; só imagem, '
      'a pastilha', (tester) async {
    await show(
      tester,
      conversationMap(
        open: true,
        messages: [
          message('k1', text: '', extra: {'images': 1}),
          message(
            'k2',
            text: '',
            extra: {
              'live': {'state': 'thinking'},
            },
          ),
        ],
      ),
    );
    expect(find.byType(InfoPill), findsOneWidget);
    expect(find.text('imagem'), findsOneWidget);
    expect(find.text('pensando…'), findsOneWidget);
    expect(find.byType(Spinner), findsOneWidget);
  });

  testWidgets('no balão de quem puxou, uma fatia; sem ele, uma pílula solta', (
    tester,
  ) async {
    await show(tester, conversationMap());
    expect(find.byKey(const ValueKey('bubble-tail')), findsNothing);
    expect(find.byType(ChatFaces), findsOneWidget, reason: 'quem conversa');
    expect(find.text('front'), findsNothing);
    await show(tester, conversationMap(own: true));
    expect(find.byKey(const ValueKey('bubble-tail')), findsNothing);
    expect(find.byType(BubbleSlice), findsNothing, reason: 'fora de balão');
    expect(pair(_summary), findsOneWidget);
  });

  testWidgets('a entrega de quem trabalhou para outro diz para quem foi', (
    tester,
  ) async {
    await show(tester, {
      ...header(1).raw,
      'to': 'revisor',
      'at': '2026-11-19T23:31:00',
    });
    expect(find.text('para revisor'), findsOneWidget);
  });

  test('a do balão próprio é de todos nela e não vira prévia nem citação', () {
    final block = ChatBlock.fromMap(conversationMap(own: true));
    expect(ownersByMessage([block])['c|r|u1'], {'front', 'revisor', 'chat-ui'});
    expect(quotableText(block), isNull);
    expect(lastPreview([prompt(1), block])!.text, 'pergunta 1');
    expect(ChatBlockView.speakerOf(block)!.id, 'front');
  });

  testWidgets('a citação de uma mensagem de dentro leva à conversa', (
    tester,
  ) async {
    final thread = GlobalKey<ChatThreadViewState>();
    final host = ChatBlock.fromMap(conversationMap());
    await tester.pumpWidget(
      egHost(
        ChatThreadView(
          key: thread,
          blocks: [header(1), host, ...conversation(12, start: 2)],
          onTop: () async {},
          actions: ChatRowActions(
            onToggleStep: (_) {},
            onCycleGroup: (_) {},
            onQuote: (_) {},
          ),
        ),
        size: const Size(900, 500),
      ),
    );
    expect(pair(_summary), findsNothing, reason: 'fora da tela');
    thread.currentState!.revealMessage('r|k1');
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(pair(_summary), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a resposta do agente traz o que ele fez: o clique abre o rastro '
      'e cada passo aparece', (tester) async {
    Map<String, Object?> reply({required bool open}) => message(
      'r|k1',
      from: 'revisor',
      to: 'front',
      text: 'Revisado.',
      extra: {
        'track': {
          'id': 'ct|r|k1',
          'summary': 'Pensou e executou 1 comando',
          'open': open,
          'steps': open
              ? [
                  {'glyph': '✻', 'text': 'Pensou'},
                  {'glyph': r'$', 'text': 'cargo test', 'error': true},
                  {'glyph': '⇄', 'text': 'Respondeu ao front'},
                ]
              : <Object?>[],
        },
      },
    );
    await show(
      tester,
      conversationMap(open: true, messages: [reply(open: false)]),
    );
    expect(pair('Pensou e executou 1 comando'), findsOneWidget);
    expect(pair('Respondeu ao front'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('track-ct|r|k1')));
    expect(toggled, ['ct|r|k1']);

    await show(
      tester,
      conversationMap(open: true, messages: [reply(open: true)]),
    );
    expect(pair('cargo test'), findsOneWidget);
    expect(pair('Respondeu ao front'), findsOneWidget);
  });

  testWidgets('o envio aberto na bolha é a mensagem, não o comando', (
    tester,
  ) async {
    await show(tester, {
      'kind': 'step',
      'id': 'b|u1|0',
      'message_key': 'r|u1',
      'first': false,
      'last': false,
      'depth': 1,
      'from': front,
      'expanded': true,
      'step': {
        'glyph': '⇄',
        'text': 'Pediu ao revisor',
        'send_to': 'deck/revisor',
        'detail': 'Revisa o diff, por favor.',
      },
    });
    expect(find.byType(SentMessage), findsOneWidget);
    expect(pair('front para revisor'), findsOneWidget);
    expect(pair('Revisa o diff, por favor.'), findsOneWidget);
  });
}
