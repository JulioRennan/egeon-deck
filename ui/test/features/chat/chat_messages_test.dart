import 'package:egeon_deck/commons/widgets/eg/diff_view.dart';
import 'package:egeon_deck/commons/widgets/eg/info_pill.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_block_view.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_palette.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/diff_rows.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/message_frame.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:egeon_deck/commons/widgets/eg/spinner.dart';
import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

const _who = {'id': 'front', 'address': 'deck/front', 'isAgent': true};

Map<String, Object?> map(Map<String, Object?> extra) => {
  'id': 'x',
  'messageKey': 'm',
  'first': true,
  'last': true,
  'depth': 0,
  ...extra,
};

Future<void> show(WidgetTester tester, Map<String, Object?> block) =>
    tester.pumpWidget(
      egHost(
        SizedBox(
          width: 900,
          child: ChatBlockView(
            block: ChatBlock.fromMap(map(block)),
            actions: ChatRowActions(
              onToggleStep: (_) {},
              onCycleGroup: (_) {},
              onQuote: (_) {},
            ),
          ),
        ),
        size: const Size(1000, 600),
      ),
    );

void main() {
  group('diffRowsOf', () {
    test('pareia remoções e adições e numera as linhas a partir do hunk', () {
      final d = diffRowsOf([
        '@@ -10,2 +20,3 @@',
        ' ctx',
        '-velha',
        '+nova 1',
        '+nova 2',
      ]);
      expect(d.added, 2);
      expect(d.removed, 1);
      expect(d.rows.first.fold, '@@ -10,2 +20,3 @@');
      final ctx = d.rows[1];
      expect(ctx.left!.n, 10);
      expect(ctx.right!.n, 20);
      expect(ctx.left!.sign, isNull);
      final pair = d.rows[2];
      expect(pair.left!.text, 'velha');
      expect(pair.left!.n, 11);
      expect(pair.right!.text, 'nova 1');
      expect(pair.right!.n, 21);
      final extra = d.rows[3];
      expect(extra.left, isNull);
      expect(extra.right!.text, 'nova 2');
    });

    test(
      'ignora "No newline", "diff --git" e "index": não andam os contadores',
      () {
        final d = diffRowsOf([
          'diff --git a/x b/x',
          'index 1..2 100644',
          '--- a/x',
          '+++ b/x',
          '@@ -1,2 +1,2 @@',
          '-a',
          r'\ No newline at end of file',
          '+b',
          ' c',
        ]);
        expect(d.removed, 1);
        expect(d.added, 1);
        // O contexto depois do aviso continua na linha 2 dos dois lados.
        final ctx = d.rows.last;
        expect(ctx.left!.n, 2);
        expect(ctx.right!.n, 2);
        expect(d.rows.where((r) => r.fold != null), hasLength(1));
      },
    );

    test('sem hunk, conta de 1 e ignora os cabeçalhos de arquivo', () {
      final d = diffRowsOf(['--- a', '+++ b', '-x', '+y']);
      expect(d.rows, hasLength(1));
      expect(d.rows.single.left!.n, 1);
    });
  });

  testWidgets(
    'a sua mensagem é o balão azul do Telegram, com o bico curvo em cima',
    (tester) async {
      await show(tester, {
        'kind': 'prompt',
        'to': _who,
        'text': 'Monte o time',
        'at': '2026-11-19T22:40:00',
        'pending': false,
        'mention': false,
      });
      final bubble = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((d) => d.decoration as BoxDecoration)
          .firstWhere((d) => d.color == EgeonColors.outgoing);
      final r = bubble.borderRadius! as BorderRadius;
      expect(r.topRight, Radius.zero, reason: 'o canto do bico é reto');
      expect(r.topLeft, const Radius.circular(12));
      expect(find.byKey(const ValueKey('bubble-tail')), findsOneWidget);
      expect(find.text('Monte o time'), findsOneWidget);
      expect(find.textContaining('você · '), findsOneWidget);
      expect(
        tester.getSize(find.byType(DecoratedBox).first).width,
        lessThanOrEqualTo(520),
      );
    },
  );

  group('prompt com imagem', () {
    Map<String, Object?> mine(String text, {int? images}) => {
      'kind': 'prompt',
      'to': _who,
      'text': text,
      'images': ?images,
      'at': '2026-11-19T22:40:00',
      'pending': false,
      'mention': false,
    };

    /// Os textos soltos vazios: um balão com linha em branco.
    Finder blank() => find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().isEmpty,
    );

    testWidgets('sem imagem, não há pastilha', (tester) async {
      await show(tester, mine('Monte o time'));
      expect(find.byType(InfoPill), findsNothing);
    });

    testWidgets('com texto, a pastilha fica em cima dele', (tester) async {
      await show(tester, mine('Veja isto', images: 2));
      expect(find.text('2 imagens'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.byType(InfoPill)).dy,
        lessThan(tester.getTopLeft(find.text('Veja isto')).dy),
      );
    });

    testWidgets('só imagem: a pastilha, sem linha de texto vazia', (
      tester,
    ) async {
      await show(tester, mine('', images: 1));
      expect(find.text('imagem'), findsOneWidget);
      expect(blank(), findsNothing);
      expect(find.textContaining('você · '), findsOneWidget);
    });

    testWidgets('entre agentes, a linha e o corpo aberto dizem a imagem', (
      tester,
    ) async {
      await show(tester, {
        ...mine('', images: 1),
        'from': 'maestro',
        'open': true,
      });
      expect(find.text('imagem'), findsNWidgets(2));
      expect(find.byType(InfoPill), findsOneWidget);
      expect(blank(), findsNothing);
    });
  });

  testWidgets('o prompt de um agente para outro é uma linha: quem para quem', (
    tester,
  ) async {
    await show(tester, {
      'kind': 'prompt',
      'from': 'maestro',
      'to': _who,
      'text': 'Revisar o diff',
      'at': '2026-11-19T23:31:00',
      'pending': false,
      'mention': false,
    });
    expect(
      find.textContaining('maestro para front', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Revisar o diff'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is EgIcon && w.icon == EgIcons.arrowRight,
      ),
      findsNothing,
      reason: 'sem seta',
    );
    final pair = tester.widget<RichText>(
      find.textContaining('maestro para front', findRichText: true),
    );
    TextSpan? name;
    pair.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'maestro') name = span;
      return name == null;
    });
    expect(name!.style!.color, ChatPalette.ofId(EgeonColors.dark, 'maestro'));
  });

  testWidgets('o cabeçalho da resposta: nome na cor, hora e custo em mono', (
    tester,
  ) async {
    await show(tester, {
      'kind': 'header',
      'from': _who,
      'at': '2026-11-19T23:08:00',
      'cost': {'text': 'US\$ 1,12', 'detail': 'x'},
    });
    final name = tester.widget<Text>(find.text('front'));
    expect(name.style!.fontWeight, FontWeight.w600);
    expect(
      name.style!.color,
      ChatPalette.identityOfId('front').color(EgeonColors.dark),
    );
    expect(find.textContaining('US\$ 1,12'), findsOneWidget);
  });

  testWidgets('a capa é uma linha só, sem caixa, com o resumo no cinza claro', (
    tester,
  ) async {
    await show(tester, {
      'kind': 'group',
      'from': _who,
      'count': 3,
      'summary': 'Pensou e executou 2 comandos',
      'lastStep': 'ligou a fila',
      'level': 'summary',
    });
    expect(
      tester
          .widget<Text>(find.text('Pensou e executou 2 comandos'))
          .style!
          .color,
      EgeonColors.dark.textSecondary,
    );
    expect(find.text('ligou a fila'), findsNothing);
  });

  testWidgets('o pensamento aberto é texto corrido, não a caixa de comando', (
    tester,
  ) async {
    await show(tester, {
      'kind': 'step',
      'from': _who,
      'depth': 1,
      'expanded': true,
      'step': {'glyph': '✻', 'text': 'Pensou', 'output': 'conferir a rota'},
    });
    expect(find.text('Pensou'), findsOneWidget);
    final body = tester.widget<Text>(find.text('conferir a rota'));
    expect(body.style!.fontFamily, isNot(contains('Mono')));
  });

  testWidgets('a edição aberta na capa mostra o título que fecha e o diff', (
    tester,
  ) async {
    await show(tester, {
      'kind': 'diff',
      'from': _who,
      'depth': 1,
      'file': 'lib/a.dart',
      'diff': ['@@ -1 +1 @@', '-a', '+b'],
    });
    expect(find.byKey(const ValueKey('step-title')), findsOneWidget);
    expect(find.byType(DiffView), findsOneWidget);
  });

  testWidgets('o trabalho para outro agente é uma linha; ao vivo, o spinner', (
    tester,
  ) async {
    await show(tester, {
      'kind': 'exchange',
      'from': _who,
      'to': 'claude-2',
      'text': 'Achei dois problemas.',
      'live': {
        'state': 'step',
        'step': {'glyph': r'$', 'text': 'Lista'},
      },
      'open': false,
    });
    expect(find.byKey(const ValueKey('exchange-line')), findsOneWidget);
    expect(
      find.textContaining('para claude-2', findRichText: true),
      findsOneWidget,
      reason: 'os nomes ligados por "para", sem seta',
    );
    expect(
      find.textContaining('Lista'),
      findsOneWidget,
      reason: 'o que faz agora',
    );
    expect(find.byType(Spinner), findsOneWidget);
    await show(tester, {
      'kind': 'exchange',
      'from': _who,
      'to': 'claude-2',
      'text': 'Achei dois problemas.',
      'open': false,
    });
    expect(find.text('Achei dois problemas.'), findsOneWidget);
    expect(find.byType(Spinner), findsNothing);
  });

  testWidgets('a resposta do agente é um balão: avatar com a inicial e nome', (
    tester,
  ) async {
    await show(tester, {
      'kind': 'header',
      'from': _who,
      'at': '2026-11-19T23:08:00',
      'first': true,
      'last': false,
    });
    expect(find.byKey(const ValueKey('chat-avatar')), findsOneWidget);
    expect(find.byKey(const ValueKey('bubble-tail')), findsOneWidget);
    expect(find.text('F'), findsOneWidget, reason: 'a inicial do front');
    expect(find.text('front'), findsOneWidget);
  });

  testWidgets('a fala depois do trabalho é outro balão, encostado e sem '
      'avatar (decisão 70)', (tester) async {
    await show(tester, {
      'kind': 'prose',
      'from': _who,
      'bubble': 1,
      'blocks': [
        {
          'kind': 'paragraph',
          'spans': [
            {'kind': 'text', 'text': 'pronto'},
          ],
        },
      ],
    });
    expect(find.text('pronto'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-avatar')), findsNothing);
    expect(find.byKey(const ValueKey('bubble-tail')), findsNothing);
  });

  testWidgets('a resposta que não segue a pergunta leva o quadradinho da '
      'citação em cima', (tester) async {
    await show(tester, {
      'kind': 'header',
      'from': _who,
      'at': '2026-11-19T23:08:00',
      'first': true,
      'last': false,
      'quote': {
        'authorId': null,
        'text': 'faz a coluna',
        'at': '2026-11-19T23:07:00',
        'targetKey': 'p|f1',
      },
    });
    expect(find.byKey(const ValueKey('quote-box')), findsOneWidget);
    expect(find.text('faz a coluna'), findsOneWidget);
  });

  testWidgets('a mensagem sua não ganha avatar', (tester) async {
    await show(tester, {
      'kind': 'prompt',
      'to': _who,
      'text': 'oi',
      'at': '2026-11-19T23:31:00',
      'pending': false,
      'mention': false,
    });
    expect(find.byKey(const ValueKey('chat-avatar')), findsNothing);
  });

  testWidgets('sem resumo do core, a capa conta os passos', (tester) async {
    await show(tester, {
      'kind': 'group',
      'from': _who,
      'count': 3,
      'lastStep': 'ligou a fila',
      'level': 'summary',
    });
    expect(find.text('3 passos'), findsOneWidget);
  });

  test('a coluna da conversa: 760 com 32 de respiro, 28 e 10 de vão', () {
    expect(MessageFrame.maxWidth, 760);
    expect(MessageFrame.side, 32);
    expect(MessageFrame.messageGap, 28);
    expect(MessageFrame.pieceGap, 10);
  });

  testWidgets('o diff usa o DiffView do DS com +n −n', (tester) async {
    await show(tester, {
      'kind': 'diff',
      'from': _who,
      'file': 'lib/a.dart',
      'diff': ['@@ -1 +1 @@', '-a', '+b'],
    });
    final v = tester.widget<DiffView>(find.byType(DiffView));
    expect([v.added, v.removed], [1, 1]);
  });

  testWidgets(
    'a citação é um tom abaixo do balão, com o fio na cor do citado',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        egHost(
          SizedBox(
            width: 900,
            child: QuoteView(
              quote: ChatQuote(
                authorId: 'maestro',
                text: 'um texto bem comprido ' * 20,
                at: DateTime(2026, 11, 19, 23, 31),
                targetKey: 'p|1',
              ),
              onTap: () => taps++,
            ),
          ),
          size: const Size(1000, 600),
        ),
      );
      final box =
          tester
                  .widget<DecoratedBox>(find.byKey(const ValueKey('quote-box')))
                  .decoration
              as BoxDecoration;
      expect(
        box.color,
        EgeonColors.dark.graphite,
        reason: 'mais escura que o balão',
      );
      expect(
        (box.border! as Border).left.color,
        ChatPalette.ofId(EgeonColors.dark, 'maestro'),
      );
      expect(
        tester.getSize(find.byType(QuoteView)).width,
        lessThanOrEqualTo(900),
      );
      final text = tester.widget<Text>(find.textContaining('um texto bem'));
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      await tester.tap(find.byType(QuoteView));
      expect(taps, 1);
    },
  );

  testWidgets('o cabeçalho põe a hora e o custo colados ao nome, sempre', (
    tester,
  ) async {
    await tester.pumpWidget(
      egHost(
        SizedBox(
          width: 900,
          child: ChatBlockView(
            block: ChatBlock.fromMap(
              map({
                'kind': 'header',
                'from': _who,
                'at': '2026-11-19T23:08:00',
                'cost': {'text': 'US\$ 1,12', 'detail': 'x'},
              }),
            ),
            actions: ChatRowActions(
              onToggleStep: (_) {},
              onCycleGroup: (_) {},
              onQuote: (_) {},
            ),
          ),
        ),
        size: const Size(1000, 600),
      ),
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('message-meta'))).data,
      '23:08 · US\$ 1,12',
    );
    expect(find.text('deck/front'), findsNothing);
  });
}
