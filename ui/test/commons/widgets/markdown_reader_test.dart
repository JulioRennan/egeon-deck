import 'package:egeon_deck/commons/utils/markdown.dart';
import 'package:egeon_deck/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:egeon_deck/commons/widgets/md_text.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

const spec = '''
# Frete

O valor mínimo do frete grátis é R\$ 200.

## Prazo

> [!QUESTION]
> Em quantos dias?

Entrega em [até 5 dias](https://exemplo.com/prazo).

## Devolução

Sete dias para devolver.
''';

/// Um documento longo: 40 seções com parágrafos, para a leitura rolar.
String long() => [
  for (var i = 0; i < 40; i++) ...[
    '## Seção $i',
    '',
    for (var p = 0; p < 4; p++) ...['Parágrafo $p da seção $i.', ''],
  ],
].join('\n');

void main() {
  group('MarkdownDocument', () {
    test('o primeiro bloco que mudou, pelas linhas', () {
      final a = MarkdownDocument.parse(spec);
      expect(MarkdownDocument.parse(spec).firstChangeFrom(a), isNull);
      final edited = MarkdownDocument.parse(
        spec.replaceFirst('Sete dias', 'Oito dias'),
      );
      expect(edited.firstChangeFrom(a), edited.blocks.length - 1);
      final more = MarkdownDocument.parse('$spec\nNovo parágrafo.\n');
      expect(more.firstChangeFrom(a), a.blocks.length);
      final less = MarkdownDocument.parse('# Frete\n');
      expect(less.firstChangeFrom(a), 0, reason: 'só sobrou o título');
      final cut = MarkdownDocument.parse(
        spec.substring(0, spec.indexOf('## Devolução')),
      );
      expect(cut.firstChangeFrom(a), cut.blocks.length - 1);
    });

    test('o lugar de cada bloco na versão anterior; o novo ou mudado fica '
        'nulo, mesmo com mudanças separadas', () {
      final a = MarkdownDocument.parse(spec);
      final n = a.blocks.length;
      expect(MarkdownDocument.parse(spec).matchFrom(a), [
        for (var i = 0; i < n; i++) i,
      ]);
      final two = MarkdownDocument.parse(
        spec
            .replaceFirst('R\$ 200', 'R\$ 250')
            .replaceFirst('## Devolução', 'Um.\n\n## Devolução'),
      );
      expect(two.matchFrom(a), [
        0,
        null,
        for (var i = 2; i < n - 2; i++) i,
        null,
        n - 2,
        n - 1,
      ]);
      final cut = MarkdownDocument.parse(
        spec.replaceFirst('O valor mínimo do frete grátis é R\$ 200.\n', ''),
      );
      expect(cut.matchFrom(a), [0, for (var i = 2; i < n; i++) i]);
    });

    test('o selo diz o número, dois juntos ou o primeiro com o resto', () {
      expect(const ReaderNumbers([2]).label, '2');
      expect(const ReaderNumbers([1, 3]).label, '1,3');
      expect(const ReaderNumbers([2, 4, 5]).label, '2+');
    });

    test('os títulos em ordem, a pergunta aberta na seção e a seção de cada '
        'bloco', () {
      final doc = MarkdownDocument.parse(spec);
      expect(doc.text, spec);
      expect(
        [for (final s in doc.sections) s.title],
        ['Frete', 'Prazo', 'Devolução'],
      );
      expect([for (final s in doc.sections) s.question], [false, true, false]);
      expect(doc.sectionOf(1)?.title, 'Frete');
      expect(doc.sectionOf(doc.blocks.length - 1)?.title, 'Devolução');
      expect(MarkdownDocument.parse('só texto').sectionOf(0), isNull);
    });
  });

  group('MarkdownReader', () {
    Future<void> show(
      WidgetTester tester,
      Widget reader, {
      Size size = const Size(1000, 700),
    }) async {
      await tester.pumpWidget(egHost(size: size, fill: true, reader));
      await tester.pump();
    }

    /// O texto pintado de um bloco.
    Finder block(String text) => find.descendant(
      of: find.byKey(const ValueKey('preview-scroll')),
      matching: find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains(text),
      ),
    );

    MdBlockView view(WidgetTester tester, String text) => tester.widget(
      find.ancestor(of: block(text), matching: find.byType(MdBlockView)).first,
    );

    testWidgets('lê o texto direto e o índice só aparece quando cabe', (
      tester,
    ) async {
      await show(tester, const MarkdownReader.text(spec));
      expect(block('valor mínimo'), findsOneWidget);
      expect(find.byKey(const ValueKey('preview-toc')), findsOneWidget);
      expect(find.byKey(const ValueKey('toc-1')), findsOneWidget);

      await show(
        tester,
        const MarkdownReader.text(spec),
        size: const Size(500, 700),
      );
      expect(find.byKey(const ValueKey('preview-toc')), findsNothing);

      await show(tester, const MarkdownReader.text('só um parágrafo'));
      expect(find.byKey(const ValueKey('preview-toc')), findsNothing);
    });

    testWidgets('realces: o dado na cor dele, que devolve o clique; o '
        'rascunho só pinta', (tester) async {
      const tint = Color(0xff4d8eff);
      final tapped = <ReaderMark>[];
      final comment = Object();
      await show(
        tester,
        MarkdownReader(
          document: MarkdownDocument.parse(spec),
          marks: [
            ReaderMark(
              id: comment,
              block: 1,
              range: (start: 2, end: 7),
              tint: tint,
            ),
            const ReaderMark.draft(block: 1, range: (start: 9, end: 14)),
          ],
          onMarkTap: tapped.add,
        ),
      );
      final highlights = view(tester, 'valor mínimo').highlights;
      expect(highlights, hasLength(2));
      expect(highlights.first.mark, (start: 2, end: 7));
      expect(highlights.first.onTap, isNotNull);
      expect(highlights.last.onTap, isNull, reason: 'o rascunho não responde');
      highlights.first.onTap!();
      expect(tapped.single.id, same(comment));
      expect(view(tester, 'Sete dias').highlights, isEmpty);
    });

    testWidgets('selos: o número e o ✓; o balão e o "Responder" só com '
        'onBlock', (tester) async {
      final acted = <int>[];
      final doc = MarkdownDocument.parse(spec);
      Widget reader({ValueChanged<int>? onBlock}) => MarkdownReader(
        document: doc,
        badgeOf: (i) => switch (i) {
          1 => const ReaderNumbers([2, 3]),
          6 => const ReaderDone('claude terminou'),
          _ => null,
        },
        onBlock: onBlock,
      );
      await show(tester, reader());
      expect(find.byKey(const ValueKey('marker-count')), findsOneWidget);
      expect(find.text('2,3'), findsOneWidget);
      expect(find.byKey(const ValueKey('marker-done')), findsOneWidget);
      expect(find.byKey(const ValueKey('preview-answer')), findsNothing);

      await show(tester, reader(onBlock: acted.add));
      final question = doc.blocks.indexWhere((b) => b.block is MdAlert);
      await tester.tap(find.byKey(const ValueKey('preview-answer')));
      expect(acted, [question]);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      // O bloco 6 já tem o ✓: o balão é o de um bloco sem selo.
      await mouse.moveTo(tester.getCenter(block('Entrega em')));
      await tester.pump();
      expect(find.byKey(const ValueKey('marker-comment')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('marker-comment')));
      expect(acted.last, 4);

      await tester.tap(find.byKey(const ValueKey('marker-count')));
      expect(acted.last, 1, reason: 'o selo também age sobre o bloco');
    });

    testWidgets('o que vai embaixo de um bloco aparece alinhado ao texto', (
      tester,
    ) async {
      await show(
        tester,
        MarkdownReader(
          document: MarkdownDocument.parse(spec),
          belowOf: (context, i) => i == 1
              ? const SizedBox(key: ValueKey('below'), height: 40)
              : null,
        ),
      );
      final below = tester.getRect(find.byKey(const ValueKey('below')));
      final text = tester.getRect(block('valor mínimo'));
      expect(below.top, greaterThanOrEqualTo(text.bottom));
      expect(below.left, text.left);
      expect(below.top, lessThan(tester.getRect(block('Prazo')).top));
    });

    testWidgets('arrastar sobre o texto entrega a seleção ao soltar, com o '
        'trecho de cada bloco, e a fecha', (tester) async {
      final selections = <MarkdownSelection>[];
      final doc = MarkdownDocument.parse(spec);
      await show(
        tester,
        MarkdownReader(document: doc, onSelect: selections.add),
      );
      final hit = find.textRange.ofSubstring('valor mínimo').evaluate().first;
      final boxes = hit.renderObject.getBoxesForSelection(
        TextSelection(
          baseOffset: hit.textRange.start,
          extentOffset: hit.textRange.end,
        ),
      );
      Offset at(TextBox b, double x) =>
          hit.renderObject.localToGlobal(Offset(x, (b.top + b.bottom) / 2));
      final from = at(boxes.first, boxes.first.left + 1);
      final to = at(boxes.last, boxes.last.right - 1);
      final mouse = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      for (var i = 1; i <= 8; i++) {
        await mouse.moveTo(Offset.lerp(from, to, i / 8)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(selections, isEmpty, reason: 'só ao soltar');
      await mouse.up();
      await tester.pump();
      await tester.pump();
      final s = selections.single;
      expect((s.first, s.last), (1, 1));
      expect(s.text, 'valor mínimo');
      final mark = s.marks[1]!;
      final plain = doc.blocks[1].block.plain;
      expect(plain.substring(mark.start, mark.end), s.text);
    });

    testWidgets('o link chama onLink com o endereço do texto', (tester) async {
      final links = <String>[];
      await show(
        tester,
        MarkdownReader(
          document: MarkdownDocument.parse(spec),
          onLink: links.add,
        ),
      );
      view(tester, 'Entrega em').onLink!('https://exemplo.com/prazo');
      expect(links, ['https://exemplo.com/prazo']);
    });

    testWidgets('o controller leva a uma seção, segue a do topo e guarda a '
        'posição: trocar o texto e remontar o leitor não a perdem', (
      tester,
    ) async {
      final controller = MarkdownReaderController();
      addTearDown(controller.dispose);
      final text = ValueNotifier(long());
      addTearDown(text.dispose);
      await show(
        tester,
        ValueListenableBuilder(
          valueListenable: text,
          builder: (context, value, _) =>
              MarkdownReader.text(value, controller: controller),
        ),
      );
      expect(controller.section.value, 0);
      controller.jumpToSection(20);
      await tester.pumpAndSettle();
      expect(controller.section.value, 20);
      expect(block('Seção 20'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('toc-20')),
          matching: find.byKey(const ValueKey('toc-current')),
        ),
        findsOneWidget,
      );
      final offset = controller.offset;
      expect(offset, greaterThan(0));

      // O agente reescreve um parágrafo: a leitura fica onde estava.
      text.value = long().replaceFirst('Parágrafo 0 da seção 0.', 'Outro.');
      await tester.pump();
      expect(block('Outro.'), findsNothing, reason: 'fora da tela');
      expect(controller.offset, offset);
      expect(block('Seção 20'), findsOneWidget);

      // Montado de novo (outra aba, o painel que fechou e abriu).
      await tester.pumpWidget(const SizedBox());
      await show(tester, MarkdownReader.text(long(), controller: controller));
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const ValueKey('preview-scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollable.position.pixels, offset);
      expect(block('Seção 20'), findsOneWidget);
    });

    testWidgets('seguindo a escrita, cada versão nova leva ao primeiro bloco '
        'que mudou; rolar pausa, e voltar ao fim retoma', (tester) async {
      final controller = MarkdownReaderController(follow: true);
      addTearDown(controller.dispose);
      final text = ValueNotifier(long());
      addTearDown(text.dispose);
      await show(
        tester,
        ValueListenableBuilder(
          valueListenable: text,
          builder: (context, value, _) =>
              MarkdownReader.text(value, controller: controller),
        ),
      );
      expect(controller.following.value, isTrue);
      expect(controller.offset, 0, reason: 'abrir não rola');

      // O agente reescreve a seção 25.
      text.value = long().replaceFirst(
        'Parágrafo 2 da seção 25.',
        'Reescrito pelo agente.',
      );
      await tester.pumpAndSettle();
      final changed = tester.getRect(block('Reescrito pelo agente.'));
      final view = tester.getRect(find.byKey(const ValueKey('preview-scroll')));
      expect(view.contains(changed.topLeft), isTrue, reason: 'à vista');
      expect(changed.top - view.top, lessThan(view.height * 0.3));

      // Mudança perto, já à vista: a leitura não pula.
      final before = controller.offset;
      text.value = text.value.replaceFirst(
        'Parágrafo 3 da seção 25.',
        'Mais um.',
      );
      await tester.pumpAndSettle();
      expect(controller.offset, before);

      // O usuário rola para cima: o seguir pausa e a próxima versão não o
      // tira de onde está.
      await tester.drag(
        find.byKey(const ValueKey('preview-scroll')),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      expect(controller.following.value, isFalse);
      final mine = controller.offset;
      text.value = text.value.replaceFirst(
        'Parágrafo 1 da seção 38.',
        'Lá embaixo.',
      );
      await tester.pumpAndSettle();
      expect(controller.offset, mine);

      // De volta ao fim do documento: segue de novo.
      final position = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('preview-scroll')),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(controller.following.value, isTrue);
      text.value = text.value.replaceFirst(
        'Parágrafo 0 da seção 30.',
        'De novo.',
      );
      await tester.pumpAndSettle();
      expect(block('De novo.'), findsOneWidget);
    });

    testWidgets('o índice também pausa o seguir; sem follow, trocar o texto '
        'não rola', (tester) async {
      final controller = MarkdownReaderController(follow: true);
      addTearDown(controller.dispose);
      await show(tester, MarkdownReader.text(long(), controller: controller));
      await tester.tap(find.byKey(const ValueKey('toc-10')));
      await tester.pumpAndSettle();
      expect(controller.following.value, isFalse);

      final still = MarkdownReaderController();
      addTearDown(still.dispose);
      final text = ValueNotifier(long());
      addTearDown(text.dispose);
      await show(
        tester,
        ValueListenableBuilder(
          valueListenable: text,
          builder: (context, value, _) =>
              MarkdownReader.text(value, controller: still),
        ),
      );
      text.value = long().replaceFirst('Parágrafo 1 da seção 30.', 'Novo.');
      await tester.pumpAndSettle();
      expect(still.offset, 0);
      expect(still.following.value, isFalse);
    });

    testWidgets('seguindo a escrita, o que chega entra com fade e uma leve '
        'subida sobre um destaque que some; o resto e a abertura não '
        'animam', (tester) async {
      final controller = MarkdownReaderController(follow: true);
      addTearDown(controller.dispose);
      final text = ValueNotifier(spec);
      addTearDown(text.dispose);
      await show(
        tester,
        ValueListenableBuilder(
          valueListenable: text,
          builder: (context, value, _) =>
              MarkdownReader.text(value, controller: controller),
        ),
      );
      double opacity(String t) => tester
          .widget<Opacity>(
            find.ancestor(of: block(t), matching: find.byType(Opacity)).first,
          )
          .opacity;
      double rise(String t) => tester
          .widget<Transform>(
            find.ancestor(of: block(t), matching: find.byType(Transform)).first,
          )
          .transform
          .getTranslation()
          .y;
      double glow(String t) =>
          (tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: find
                                  .ancestor(
                                    of: block(t),
                                    matching: find.byType(Opacity),
                                  )
                                  .first,
                              matching: find.byKey(
                                const ValueKey('preview-arrival'),
                              ),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration)
              .color!
              .a;

      // A abertura não anima: nada transparente, nada com destaque.
      for (final t in ['Frete', 'O valor mínimo', 'Sete dias']) {
        expect(opacity(t), 1, reason: t);
        expect(glow(t), 0, reason: t);
      }
      expect(tester.hasRunningAnimations, isFalse);

      // O agente muda o valor e escreve um parágrafo no fim.
      text.value = spec
          .replaceFirst('R\$ 200', 'R\$ 250')
          .replaceFirst('devolver.', 'devolver.\n\nO cliente paga a volta.');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      for (final t in ['O valor mínimo', 'O cliente paga']) {
        expect(opacity(t), inExclusiveRange(0, 1), reason: t);
        expect(rise(t), greaterThan(0), reason: t);
        expect(glow(t), greaterThan(0), reason: t);
      }
      for (final t in ['Frete', 'Em quantos dias', 'Sete dias']) {
        expect(opacity(t), 1, reason: t);
        expect(glow(t), 0, reason: t);
      }

      // Entrou em ~200 ms; o destaque fica inteiro por 3 s e some aos 10.
      await tester.pump(const Duration(milliseconds: 200));
      expect(opacity('O cliente paga'), 1);
      expect(rise('O cliente paga'), 0);
      expect(glow('O cliente paga'), greaterThan(0));
      final full = glow('O cliente paga');
      await tester.pump(const Duration(milliseconds: 2700));
      expect(glow('O cliente paga'), full);
      await tester.pump(const Duration(seconds: 4));
      expect(glow('O cliente paga'), inExclusiveRange(0, full));
      await tester.pump(const Duration(seconds: 4));
      expect(glow('O cliente paga'), 0);
      expect(glow('O valor mínimo'), 0);
      expect(tester.hasRunningAnimations, isFalse);

      // Sem seguir (a pessoa abriu), a versão nova só aparece.
      controller.follow = false;
      text.value = '${text.value}\nMais um.\n';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(opacity('Mais um.'), 1);
      expect(glow('Mais um.'), 0);
    });
  });
}
