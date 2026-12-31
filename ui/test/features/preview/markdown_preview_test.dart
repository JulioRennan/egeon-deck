import 'package:egeon_deck/features/home/presentation/widgets/bench_preview.dart';
import 'package:egeon_deck/commons/widgets/preview_slot.dart';
import 'package:egeon_deck/commons/widgets/eg/button.dart';
import 'package:egeon_deck/commons/widgets/eg/glass_surface.dart';
import 'package:egeon_deck/commons/widgets/eg/tooltip.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/domain/repository/composer_focus.dart';
import 'package:egeon_deck/core/domain/repository/conversation_requests.dart';
import 'package:egeon_deck/core/domain/repository/preview_reviews.dart';
import 'package:egeon_deck/core/domain/repository/web_previews.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_pending_reviews_cubit.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/pending_review_line.dart';
import 'package:egeon_deck/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/domain/errors/files_error.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_cubit.dart';
import 'package:egeon_deck/features/preview/domain/errors/preview_error.dart';
import 'package:egeon_deck/features/preview/domain/usecase/follow_reviews.dart';
import 'package:egeon_deck/features/preview/presentation/cubit/markdown_preview_cubit.dart';
import 'package:egeon_deck/features/preview/presentation/cubit/preview_review_cubit.dart';
import 'package:egeon_deck/features/files/presentation/page/files_scope.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_workbench.dart';
import 'package:egeon_deck/features/preview/presentation/widgets/markdown_preview.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_card_badge.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:egeon_deck/theme/egeon_preview.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_files_repository.dart';
import '../../support/files_fixtures.dart';
import '../../support/hand_cursor.dart';
import '../../support/inject_fakes.dart';
import '../../support/pump.dart';

const specPath = 'docs/spec-checkout.md';
const bench = '7f3c2a';

const specText = '''# Frete grátis no carrinho

Pedidos acima de um valor mínimo não pagam frete.

## Regras de frete

- Subtotal ≥ R\$ 299,00 → frete zero.
- Só para o Sudeste.

## CEP

> [!QUESTION]
> CEP vazio deve dar frete zero ou bloquear o checkout?

> [!WARNING]
> O desconto não soma com cupom.
''';

FileDocument spec({String text = specText, String node = 'claude'}) =>
    FileDocument.fromMap({
      ...contractFileEvent(text: text)..remove('topic'),
      'path': specPath,
      'language': 'markdown',
      'syntax': null,
      'last': {'at': '2026-12-14T14:02:11.000Z', 'kind': 'edit', 'node': node},
    });

/// Um grupo só, vazio: a prévia é a única coisa aberta.
FilesBoard board() =>
    FilesBoard.fromMap(contractFilesEvent()..remove('topic'))
        .withLayout(const EditorLayout());

FakeFilesRepository fakeWithSpec() {
  final repo = FakeFilesRepository(board: board(), files: {specPath: spec()});
  injectFakes(files: repo);
  return repo;
}

PreviewReviewCubit reviewCubit() => inject<PreviewReviewCubit>((
  workbenchId: bench,
  path: specPath,
  private: false,
));

ReviewDraft draftAt({
  String section = 'Regras de frete',
  int from = 7,
  int to = 7,
  String excerpt = 'frete zero',
}) => ReviewDraft(
  section: section,
  from: from,
  to: to,
  excerpt: excerpt,
  lastBlock: 3,
);

void main() {
  group('EditorTab', () {
    test('as três espécies de aba pelo texto', () {
      expect(EditorTab.of('src/a.ts'), isA<FileTab>());
      expect(EditorTab.of(EditorTab.preview(specPath)), isA<PreviewTab>());
      expect(EditorTab.of('https://egeon.dev/x'), isA<WebTab>());
      expect(EditorTab.of('preview:$specPath').filePath, specPath);
      expect(EditorTab.of('preview:$specPath').title, 'spec-checkout.md');
      expect(EditorTab.of('http://127.0.0.1:5173/').filePath, isNull);
      expect(isMarkdownPath('README.MD'), isTrue);
      expect(isMarkdownPath('a.ts'), isFalse);
    });

    test('a prévia ativa conta como documento, não como arquivo', () {
      final layout = const EditorLayout().opening(EditorTab.preview(specPath));
      expect(layout.activeDocument, specPath);
      expect(layout.activeFile, isNull);
    });
  });

  group('MarkdownPreviewCubit', () {
    test(
      'blocos, índice com a pergunta aberta e o texto novo do disco',
      () async {
        final repo = fakeWithSpec();
        final cubit = inject<MarkdownPreviewCubit>((
          workbenchId: bench,
          path: specPath,
        ));
        await pump();
        final shown = cubit.state as PreviewShown;
        expect(
          [for (final s in shown.sections) s.title],
          ['Frete grátis no carrinho', 'Regras de frete', 'CEP'],
        );
        expect(
          [for (final s in shown.sections) s.question],
          [false, false, true],
        );
        expect(shown.last?.node, 'claude');

        repo.pushFile(spec(text: '$specText\n## Prazo\n\nDois dias.\n'));
        await pump();
        expect((cubit.state as PreviewShown).sections.last.title, 'Prazo');

        repo.pushFile(
          FileDocument.fromMap({
            ...contractFileEvent()..remove('topic'),
            'path': specPath,
            'exists': false,
            'text': null,
          }),
        );
        await pump();
        expect(cubit.state, isA<PreviewMissing>());
        await cubit.close();
      },
    );
  });

  group('PreviewReviewCubit', () {
    test('quem editou por último recebe; o composer é a reserva', () async {
      fakeWithSpec();
      inject<ComposerFocus>().publish(
        bench,
        agent: 'codex',
        agents: ['codex', 'revisor'],
      );
      final cubit = reviewCubit()..bench(['revisor', 'claude', 'codex']);
      expect(cubit.state.agent, 'codex', reason: 'sem autor, o do composer');
      cubit.author('claude');
      expect(cubit.state.agent, 'claude');
      expect(cubit.state.agents, [
        'claude',
        'revisor',
        'codex',
      ], reason: 'o destino e depois os agents do core, na ordem dele');
      cubit.retarget('revisor');
      expect(cubit.state.agent, 'revisor', reason: 'a escolha vence');
      await cubit.close();
    });

    test('juntar dois e enviar a revisão num chat_send só, com as citações '
        'na ordem', () async {
      final repo = fakeWithSpec();
      final cubit = reviewCubit()..author('claude');
      cubit.start(draftAt());
      expect(cubit.state, isA<ReviewWriting>());
      cubit.add('  e no Sul?  ');
      cubit.start(
        draftAt(section: 'CEP', from: 12, to: 13, excerpt: 'CEP vazio'),
      );
      cubit.add('bloquear');
      expect(cubit.state, isA<ReviewIdle>());
      expect(cubit.state.pending, hasLength(2));
      expect(cubit.state.numbersIn(7, 8), [1]);
      expect(cubit.state.numbersIn(12, 13), [2]);
      expect(repo.reviews, isEmpty, reason: 'juntar não manda');

      await cubit.sendAll();
      final sent = repo.reviews.single;
      expect(sent.to, 'claude');
      expect(sent.text, isEmpty, reason: 'tudo vai nos comentários');
      expect(
        [for (final q in sent.quotes) q.toMap()],
        [
          {
            'path': specPath,
            'from': 7,
            'to': 7,
            'label': 'spec-checkout.md › Regras de frete',
            'comment': 'e no Sul?',
            'snippet': 'frete zero',
          },
          {
            'path': specPath,
            'from': 12,
            'to': 13,
            'label': 'spec-checkout.md › CEP',
            'comment': 'bloquear',
            'snippet': 'CEP vazio',
          },
        ],
      );
      expect(cubit.state.pending, isEmpty);
      expect(
        [for (final s in cubit.state.sent) (s.from, s.to)],
        [(7, 7), (12, 13)],
      );
      expect(inject<PreviewReviews>().pending(bench), isEmpty);
      await cubit.close();
    });

    test('enviar agora manda só o aberto; descartar limpa a revisão', () async {
      final repo = fakeWithSpec();
      final cubit = reviewCubit()..author('claude');
      cubit.start(draftAt());
      cubit.add('primeiro');
      cubit.start(draftAt(section: 'CEP', from: 12, to: 13));
      await cubit.sendNow('agora');
      final quote = repo.reviews.single.quotes.single;
      expect(
        (quote.from, quote.label, quote.comment),
        (12, 'spec-checkout.md › CEP', 'agora'),
      );
      expect(cubit.state.pending, hasLength(1), reason: 'o juntado fica');
      cubit.discard();
      expect(cubit.state.pending, isEmpty);
      await cubit.close();
    });

    test('recusado: o erro sai uma vez e os comentários ficam', () async {
      fakeWithSpec().refuseReview = const FilesRefused(
        'claude saiu da conversa',
      );
      final cubit = reviewCubit()..author('claude');
      final failures = <PreviewError>[];
      final sub = cubit.failures.listen(failures.add);
      cubit.start(draftAt());
      cubit.add('x');
      await cubit.sendAll();
      await pump();
      expect(failures.single, isA<PreviewRefused>());
      expect(cubit.state.pending, hasLength(1));
      await sub.cancel();
      await cubit.close();
    });

    test('a conversa do agente vê a revisão esperando', () async {
      fakeWithSpec();
      final chat = inject<ChatPendingReviewsCubit>(bench);
      final cubit = reviewCubit()..author('claude');
      cubit.start(draftAt());
      cubit.add('x');
      await pump();
      expect(chat.state.single.agent, 'claude');
      expect(
        PendingReviewLine.text(chat.state.single),
        '1 comentário esperando na revisão de spec-checkout.md',
      );
      cubit.discard();
      await pump();
      expect(chat.state, isEmpty);
      await chat.close();
      await cubit.close();
    });
  });

  group('tela', () {
    Future<FakeFilesRepository> mount(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = fakeWithSpec();
      await tester.pumpWidget(
        egHost(
          size: const Size(1600, 900),
          PreviewSlot(
            builder: benchPreviewView,
            child: const FilesScope(
              workbenchId: bench,
              full: true,
              child: Focus(autofocus: true, child: FilesWorkbench(full: true)),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      return repo;
    }

    FilesCubit files(WidgetTester tester) =>
        tester.element(find.byType(FilesWorkbench)).read<FilesCubit>();

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }

    testWidgets('alertas, índice e a revisão do "Responder" ao envio', (
      tester,
    ) async {
      final repo = await mount(tester);
      files(tester).openPreview(specPath);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(MarkdownPreview), findsOneWidget);
      await tester.pump();
      expect(find.text('Neste documento'), findsOneWidget);
      expect(find.byKey(const ValueKey('toc-2')), findsOneWidget);
      expect(find.text('Atenção'), findsOneWidget, reason: 'WARNING');
      expect(find.byKey(const ValueKey('preview-answer')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('preview-answer')));
      await tester.pump();
      expect(find.textContaining('Comentário em'), findsOneWidget);
      expect(find.textContaining('claude'), findsWidgets);

      await tester.enterText(
        find.byKey(const ValueKey('comment-field')),
        'bloquear',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.byKey(const ValueKey('review-bar')), findsOneWidget);
      expect(find.byKey(const ValueKey('marker-count')), findsOneWidget);
      expect(find.text('1 comentário'), findsOneWidget, reason: 'na trilha');

      await tester.tap(find.byKey(const ValueKey('review-send')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(repo.reviews.single.to, 'claude');
      final quote = repo.reviews.single.quotes.single;
      expect((quote.from, quote.comment), (12, 'bloquear'));
      expect(quote.snippet, isNull, reason: 'o bloco inteiro, sem trecho');
      expect(find.byKey(const ValueKey('review-bar')), findsNothing);
      expect(find.byKey(const ValueKey('marker-working')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('o sinal do pedido segue o agente e, terminado, some; o que '
        'mudou fica destacado', (tester) async {
      final repo = await mount(tester);
      files(tester).openPreview(specPath);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('preview-answer')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('comment-field')),
        'bloquear',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('comment-send-now')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      Finder mark(String name) => find.byKey(ValueKey('marker-$name'));
      expect(mark('working'), findsOneWidget);

      Future<void> tell(String state) async {
        repo.agentStates.add(('claude', state));
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
      }

      await tell('working');
      await tell('asking');
      await tester.tap(mark('asking'));
      expect(
        inject<ConversationRequests>().take(bench)?.agent,
        'claude',
        reason: 'abre a conversa com ele',
      );

      await tell('working');
      expect(mark('asking'), findsNothing);
      final before = tester.getTopLeft(mark('working')).dy;
      // Aberto por você, sem seguir ninguém: o que mudou se destaca assim
      // mesmo, e o sinal desce com o bloco.
      repo.pushFile(spec(text: 'Uma linha nova.\n\n$specText'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.getTopLeft(mark('working')).dy, greaterThan(before));
      double glow() => tester
          .widgetList<DecoratedBox>(
            find.byKey(const ValueKey('preview-arrival')),
          )
          .map((b) => (b.decoration as BoxDecoration).color!.a)
          .reduce((a, b) => a > b ? a : b);
      expect(glow(), closeTo(0.2, 0.01));

      await tell('waiting');
      await tester.pump(FollowReviews.settle);
      await tester.pump(const Duration(milliseconds: 50));
      expect(mark('done'), findsOneWidget);
      expect(glow(), inExclusiveRange(0, 0.2), reason: 'sumindo aos poucos');
      await tester.pump(const Duration(seconds: 2));
      expect(mark('done'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump();
      expect(mark('done'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      expect(glow(), 0);
      await unmount(tester);
    });

    /// Arrasta o mouse de verdade sobre [text], do começo ao fim, em passos.
    /// O começo e o fim de [text] na tela, no meio da linha.
    (Offset, Offset) spanOf(String text) {
      final hit = find.textRange.ofSubstring(text).evaluate().first;
      final boxes = hit.renderObject.getBoxesForSelection(
        TextSelection(
          baseOffset: hit.textRange.start,
          extentOffset: hit.textRange.end,
        ),
      );
      Offset at(TextBox b, double x) =>
          hit.renderObject.localToGlobal(Offset(x, (b.top + b.bottom) / 2));
      return (
        at(boxes.first, boxes.first.left + 1),
        at(boxes.last, boxes.last.right - 1),
      );
    }

    /// Arrasta o mouse de verdade de [from] a [to], em passos.
    Future<void> drag(
      WidgetTester tester,
      Offset from,
      Offset to, {
      void Function()? during,
    }) async {
      final mouse = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      for (var i = 1; i <= 8; i++) {
        await mouse.moveTo(Offset.lerp(from, to, i / 8)!);
        await tester.pump(const Duration(milliseconds: 16));
        during?.call();
      }
      await mouse.up();
      await tester.pump();
      await tester.pump();
    }

    /// Arrasta sobre [text], do começo ao fim.
    Future<void> dragOver(
      WidgetTester tester,
      String text, {
      void Function()? during,
    }) {
      final (from, to) = spanOf(text);
      return drag(tester, from, to, during: during);
    }

    Future<void> openSpec(WidgetTester tester) async {
      files(tester).openPreview(specPath);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
    }

    Future<void> click(WidgetTester tester, Object target) async {
      final mouse = await tester.startGesture(
        target is Offset ? target : tester.getCenter(target as Finder),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.up();
      await tester.pump();
      await tester.pump();
    }

    final box = find.byKey(const ValueKey('comment-field'));

    testWidgets('arrastar sobre o texto abre a caixa ao soltar, uma vez; '
        '↵ e o botão juntam à revisão', (tester) async {
      await mount(tester);
      await openSpec(tester);

      // A caixa espera o mouse soltar e abre sem precisar de outro gesto
      // (o quadro seguinte ao soltar era o de um hover qualquer).
      await dragOver(
        tester,
        'valor mínimo',
        during: () {
          expect(box, findsNothing, reason: 'não abre durante o arrasto');
        },
      );
      expect(box, findsOneWidget);
      expect(find.textContaining('Comentário em'), findsOneWidget);
      await tester.enterText(box, 'trocar por 300');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(box, findsNothing);
      expect(find.text('1 comentário'), findsOneWidget);

      await dragOver(tester, 'Só para o Sudeste');
      expect(box, findsOneWidget);
      await click(tester, box);
      expect(box, findsOneWidget, reason: 'clicar no campo não fecha');
      await tester.enterText(box, 'e o Sul?');
      await tester.pump();
      await click(tester, find.byKey(const ValueKey('comment-add')));
      expect(box, findsNothing);
      expect(find.text('2 comentários'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('o marcador do bloco abre a caixa e ↵ junta', (tester) async {
      await mount(tester);
      await openSpec(tester);
      final row = find.text(
        'Pedidos acima de um valor mínimo não pagam frete.',
        findRichText: true,
      );
      final hover = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await hover.addPointer(location: tester.getCenter(row));
      await tester.pump();
      await click(tester, find.byKey(const ValueKey('marker-comment')));
      expect(box, findsOneWidget);
      await tester.enterText(box, 'citar o valor');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.text('1 comentário'), findsOneWidget);
      await hover.removePointer();
      await unmount(tester);
    });

    FileDocument unauthored(String text) => FileDocument.fromMap({
      ...contractFileEvent(text: text)..remove('topic'),
      'path': specPath,
      'language': 'markdown',
      'syntax': null,
      'last': null,
    });

    Future<void> comment(WidgetTester tester, String text) async {
      await tester.enterText(box, text);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
    }

    /// Os pedaços de texto pintados na leitura, com o estilo de cada um.
    List<TextSpan> painted(WidgetTester tester) {
      final out = <TextSpan>[];
      for (final text in tester.widgetList<RichText>(
        find.descendant(
          of: find.byKey(const ValueKey('preview-scroll')),
          matching: find.byType(RichText),
        ),
      )) {
        text.text.visitChildren((span) {
          if (span is TextSpan && span.text != null) out.add(span);
          return true;
        });
      }
      return out;
    }

    List<TextSpan> tinted(WidgetTester tester) => [
      for (final s in painted(tester))
        if (s.style?.backgroundColor != null && s.style?.fontSize != 13) s,
    ];

    testWidgets('a caixa aberta mantém o trecho selecionado realçado, também '
        'com o campo em foco', (tester) async {
      await mount(tester);
      await openSpec(tester);
      await dragOver(tester, 'valor mínimo');
      final mark = tester.element(find.byType(MarkdownPreview)).eg.previewMark;
      List<String> marked() => [
        for (final s in tinted(tester))
          if (s.style!.backgroundColor == mark) s.text!,
      ];
      expect(marked(), ['valor mínimo']);
      await tester.tap(box);
      await tester.pump();
      expect(marked(), ['valor mínimo'], reason: 'o foco não apaga');
      await unmount(tester);
    });

    testWidgets('juntado, o trecho exato fica na cor do agente com '
        'sublinhado; hover reforça, clique reabre; enviado ou descartado, '
        'some', (tester) async {
      await mount(tester);
      await openSpec(tester);
      final preview = tester.element(find.byType(MarkdownPreview));
      final c = preview.eg;
      await dragOver(tester, 'valor mínimo');
      await comment(tester, 'trocar por R\$ 299');
      expect(find.text('1 comentário'), findsOneWidget);
      TextSpan only() => tinted(tester).single;
      expect(only().text, 'valor mínimo', reason: 'só o intervalo');
      expect(
        only().style!.backgroundColor,
        c.previewPending(hot: false).backgroundColor,
      );
      expect(only().style!.decoration, TextDecoration.underline);
      expect(
        find.byKey(const ValueKey('marker-count')),
        findsOneWidget,
        reason: 'o selo continua',
      );

      final hot = c.previewPending(hot: true).backgroundColor;
      // O mouse do arrasto continua na tela: o hover é ele andando.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      final (start, end) = spanOf('valor mínimo');
      await mouse.moveTo(Offset.lerp(start, end, 0.5)!);
      await tester.pump();
      expect(only().style!.backgroundColor, hot, reason: 'hover no trecho');
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('marker-count'))),
      );
      await tester.pump();
      expect(only().style!.backgroundColor, hot, reason: 'hover no selo');
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(
        only().style!.backgroundColor,
        c.previewPending(hot: false).backgroundColor,
      );

      // Clique no trecho: a caixa volta com o comentário, e cancelar não o
      // perde.
      await click(tester, Offset.lerp(start, end, 0.5)!);
      expect(box, findsOneWidget);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: box, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        r'trocar por R$ 299',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('1 comentário'), findsOneWidget);

      // Editado e juntado de novo: troca no lugar, sem duplicar.
      await click(tester, Offset.lerp(start, end, 0.5)!);
      await comment(tester, 'trocar por R\$ 199');
      expect(find.text('1 comentário'), findsOneWidget);
      expect(
        preview.read<PreviewReviewCubit>().state.pending.single.text,
        r'trocar por R$ 199',
      );

      await preview.read<PreviewReviewCubit>().sendAll();
      await tester.pump();
      expect(tinted(tester), isEmpty, reason: 'enviado, o destaque sai');

      await dragOver(tester, 'valor mínimo');
      await comment(tester, 'de novo');
      expect(tinted(tester), hasLength(1));
      preview.read<PreviewReviewCubit>().discard();
      await tester.pump();
      expect(tinted(tester), isEmpty, reason: 'descartado, sai também');
      await unmount(tester);
    });

    /// O número de cada selo da coluna do marcador, de cima para baixo.
    List<String> numbers(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('marker-count')),
          matching: find.byType(Text),
        ),
      ))
        text.data!,
    ];

    testWidgets('cada comentário tem o seu número, na ordem em que foi feito, '
        'e o último bate com a barra', (tester) async {
      await mount(tester);
      await openSpec(tester);
      await dragOver(tester, 'valor mínimo');
      await comment(tester, 'um');
      await dragOver(tester, 'Só para o Sudeste');
      await comment(tester, 'dois');
      await dragOver(tester, 'frete zero.');
      await comment(tester, 'três');
      expect(find.text('3 comentários'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('review-bar')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      // De cima para baixo: o parágrafo, o "Subtotal" (3º) e o "Sudeste" (2º).
      expect(numbers(tester), ['1', '3', '2']);
      await unmount(tester);
    });

    testWidgets('cada comentário juntado tem o seu Apagar, na caixa dele e com '
        'a mão; o Descartar da barra continua apagando todos', (tester) async {
      await mount(tester);
      await openSpec(tester);
      final preview = tester.element(find.byType(MarkdownPreview));
      await dragOver(tester, 'valor mínimo');
      await comment(tester, 'um');
      expect(
        find.byKey(const ValueKey('comment-delete')),
        findsNothing,
        reason: 'comentário novo só cancela',
      );
      await dragOver(tester, 'Só para o Sudeste');
      await comment(tester, 'dois');
      await dragOver(tester, 'frete zero.');
      await comment(tester, 'três');
      expect(find.text('3 comentários'), findsOneWidget);

      // Reabre o segundo e apaga só ele.
      final (start, end) = spanOf('Só para o Sudeste');
      await click(tester, Offset.lerp(start, end, 0.5)!);
      expect(box, findsOneWidget);
      final delete = find.byKey(const ValueKey('comment-delete'));
      expect(delete, findsOneWidget);
      expectHandOnEveryClickable(tester);
      await click(tester, delete);
      expect(box, findsNothing);
      expect(find.text('2 comentários'), findsOneWidget);
      expect(
        [
          for (final c in preview.read<PreviewReviewCubit>().state.pending)
            c.text,
        ],
        ['um', 'três'],
      );
      expect(numbers(tester), ['1', '2'], reason: 'o terceiro vira o 2');

      await tester.tap(find.byKey(const ValueKey('review-discard')));
      await tester.pump();
      expect(find.byKey(const ValueKey('review-bar')), findsNothing);
      expect(tinted(tester), isEmpty);
      await unmount(tester);
    });

    testWidgets('um comentário que cobre vários blocos é um só: um selo no '
        'último bloco, uma faixa contínua, o hover acende tudo junto, o '
        'clique em qualquer bloco e o selo o reabrem no fim do trecho, e a '
        'lixeira da caixa apaga só ele', (tester) async {
      await mount(tester);
      await openSpec(tester);
      final preview = tester.element(find.byType(MarkdownPreview));
      List<String> pending() => [
        for (final c in preview.read<PreviewReviewCubit>().state.pending)
          c.text,
      ];
      // De "valor mínimo" (parágrafo) a "frete zero" (1º item), passando pelo
      // título: três blocos.
      final (from, _) = spanOf('valor mínimo');
      final (_, to) = spanOf('frete zero.');
      await drag(tester, from, to);
      await comment(tester, 'três blocos');
      await dragOver(tester, 'Só para o Sudeste');
      await comment(tester, 'outro');
      expect(numbers(tester), ['1', '2'], reason: 'um selo por comentário');
      final selo = find.byKey(const ValueKey('marker-count')).first;
      final (startLine, _) = spanOf('valor mínimo');
      expect(
        (tester.getCenter(selo).dy - startLine.dy).abs(),
        lessThan(12),
        reason: 'o selo vai no topo, onde a marcação começa',
      );

      // A faixa liga os três blocos sem buraco, do texto do 1º ao fim do
      // último, ao lado do selo; o outro comentário tem a dele, depois.
      final all = [
        for (final e in find.byKey(const ValueKey('rail-0')).evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ]..sort((a, b) => a.top.compareTo(b.top));
      expect(all, hasLength(4));
      final rails = all.take(3).toList();
      for (var i = 1; i < rails.length; i++) {
        expect(
          rails[i].top,
          lessThanOrEqualTo(rails[i - 1].bottom + 0.5),
          reason: 'contínua',
        );
      }
      final (firstLine, _) = spanOf('valor mínimo');
      expect(rails.first.top, lessThan(firstLine.dy));
      expect(rails.last.bottom, greaterThan(tester.getCenter(selo).dy));
      expect(
        rails.first.left,
        greaterThanOrEqualTo(tester.getRect(selo).right),
        reason: 'ao lado do selo, sem passar por cima',
      );
      expect(
        (tester.getRect(selo).top - rails.first.top).abs(),
        lessThan(4),
        reason: 'o selo e a faixa começam juntos',
      );

      // O hover num bloco acende o trecho inteiro, nos três; o outro
      // comentário fica como está.
      Color? background(String text) =>
          tinted(tester)
              .firstWhere((t) => t.text!.contains(text))
              .style!
              .backgroundColor;
      final calm = background('frete zero');
      final other = background('Só para o Sudeste');
      final hover = await tester.createGesture(kind: PointerDeviceKind.mouse);
      final (h0, h1) = spanOf('Regras de frete');
      await hover.moveTo(Offset.lerp(h0, h1, 0.5)!);
      await tester.pump();
      expect(background('frete zero'), isNot(calm), reason: 'acende o 3º');
      expect(background('valor mínimo'), background('frete zero'));
      expect(background('Só para o Sudeste'), other);
      await hover.moveTo(Offset.zero);
      await tester.pump();
      expect(background('frete zero'), calm);
      await hover.moveTo(tester.getCenter(selo));
      await tester.pump();
      expect(background('valor mínimo'), isNot(calm), reason: 'o selo também');
      await hover.moveTo(Offset.zero);
      await tester.pump();

      String field() => tester
          .widget<EditableText>(
            find.descendant(of: box, matching: find.byType(EditableText)),
          )
          .controller
          .text;

      // O clique de verdade anda um pouco entre apertar e soltar: até 3 px
      // ainda é clique no trecho, e não seleção.
      for (final wobble in [0.0, 1.0, 2.0, 3.0]) {
        final (a, z) = spanOf('Regras de frete');
        final at = Offset.lerp(a, z, 0.5)!;
        final m = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
        await tester.pump(const Duration(milliseconds: 30));
        await m.moveTo(at + Offset(wobble, wobble / 2));
        await tester.pump(const Duration(milliseconds: 30));
        await m.up();
        await tester.pump();
        await tester.pump();
        expect(box, findsOneWidget, reason: 'clique com $wobble px reabre');
        expect(field(), 'três blocos', reason: 'clique com $wobble px');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(box, findsNothing);
      }

      // O clique no meio do trecho, no 2º bloco (o título).
      final (start, end) = spanOf('Regras de frete');
      await click(tester, Offset.lerp(start, end, 0.5)!);
      expect(box, findsOneWidget, reason: 'o clique no 2º bloco reabre');
      expect(field(), 'três blocos');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(box, findsNothing);

      // E o selo do número, no 1º bloco.
      await click(tester, selo);
      expect(box, findsOneWidget, reason: 'o selo reabre');
      expect(field(), 'três blocos');
      expect(
        tester.getTopLeft(box).dy,
        greaterThan(spanOf('frete zero.').$1.dy),
        reason: 'a caixa no fim do trecho',
      );

      await click(tester, find.byKey(const ValueKey('comment-delete')));
      expect(box, findsNothing);
      expect(pending(), ['outro']);
      expect(numbers(tester), ['1']);
      await unmount(tester);
    });

    testWidgets('o contador da barra abre a lista dos comentários: número, '
        'trecho e texto, a lixeira apaga só aquele e a linha reabre a caixa', (
      tester,
    ) async {
      await mount(tester);
      await openSpec(tester);
      final preview = tester.element(find.byType(MarkdownPreview));
      List<String> pending() => [
        for (final c in preview.read<PreviewReviewCubit>().state.pending)
          c.text,
      ];
      await dragOver(tester, 'valor mínimo');
      await comment(tester, 'um');
      await dragOver(tester, 'Só para o Sudeste');
      await comment(tester, 'dois');
      await dragOver(tester, 'frete zero.');
      await comment(tester, 'três');
      final list = find.byKey(const ValueKey('review-list'));
      expect(list, findsNothing);

      await click(tester, find.byKey(const ValueKey('review-count')));
      expect(list, findsOneWidget);
      expectHandOnEveryClickable(tester);
      Finder inList(Finder f) => find.descendant(of: list, matching: f);
      expect(inList(find.text('“valor mínimo”')), findsOneWidget);
      expect(inList(find.text('dois')), findsOneWidget);
      for (final n in [1, 2, 3]) {
        expect(find.byKey(ValueKey('review-item-$n')), findsOneWidget);
      }

      await click(tester, find.byKey(const ValueKey('review-delete-2')));
      expect(pending(), ['um', 'três']);
      expect(find.text('2 comentários'), findsOneWidget);
      expect(find.byKey(const ValueKey('review-item-3')), findsNothing);
      expect(numbers(tester), ['1', '2']);
      expect(list, findsOneWidget, reason: 'a lista fica aberta');

      await click(tester, find.byKey(const ValueKey('review-item-2')));
      expect(list, findsNothing);
      expect(box, findsOneWidget);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: box, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        'três',
      );
      expect(find.textContaining('Comentário 2 em'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('o selo de um bloco com dois comentários pergunta qual '
        'abrir', (tester) async {
      await mount(tester);
      await openSpec(tester);
      await dragOver(tester, 'Pedidos acima');
      await comment(tester, 'um');
      await dragOver(tester, 'valor mínimo');
      await comment(tester, 'dois');
      expect(numbers(tester), ['1,2']);

      await click(tester, find.byKey(const ValueKey('marker-count')));
      expect(box, findsNothing, reason: 'primeiro a escolha');
      await click(tester, find.text('Comentário 2'));
      expect(box, findsOneWidget);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: box, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        'dois',
      );
      await unmount(tester);
    });

    testWidgets('modo Arquivos sem chat e .md sem autor: a revisão vai a um '
        'agente da bancada (o 1º de agents), pelo ↵ e pelo botão; sem '
        'nenhum, a caixa diz; um agente que entra vira o destino', (
      tester,
    ) async {
      final repo = await mount(tester);
      repo.pushFile(unauthored(specText));
      await openSpec(tester);
      await dragOver(tester, 'valor mínimo');
      expect(
        find.textContaining('para claude', findRichText: true),
        findsOneWidget,
        reason: 'o 1º de agents',
      );
      await comment(tester, 'ok');
      expect(find.text('1 comentário'), findsOneWidget);
      await dragOver(tester, 'Só para o Sudeste');
      await tester.enterText(box, 'e o Sul?');
      await tester.pump();
      await click(tester, find.byKey(const ValueKey('comment-add')));
      expect(find.text('2 comentários'), findsOneWidget);
      tester
          .element(find.byType(MarkdownPreview))
          .read<PreviewReviewCubit>()
          .discard();

      // Mudanças e leituras não fazem destino: só o `agents` do core.
      FilesBoard boardWith(List<String> agents) => FilesBoard.fromMap({
        ...contractFilesEvent()..remove('topic'),
        'agents': agents,
      }).withLayout(repo.layouts.last);
      repo.push(boardWith(const []));
      await tester.pump();
      await dragOver(tester, 'valor mínimo');
      expect(box, findsOneWidget);
      expect(find.text('nenhum agente na bancada'), findsOneWidget);
      final add = tester.widget<Button>(
        find.byKey(const ValueKey('comment-add')),
      );
      expect(add.onPressed, isNull, reason: 'desabilitado à vista');
      await comment(tester, 'ok');
      expect(box, findsOneWidget, reason: 'o ↵ não some com o texto');
      expect(find.textContaining('comentário'), findsNothing);

      // Um nó de agente entra na bancada: o core republica o quadro.
      repo.push(boardWith(const ['revisor']));
      await tester.pump();
      await tester.pump();
      expect(find.text('nenhum agente na bancada'), findsNothing);
      expect(
        find.textContaining('para revisor', findRichText: true),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.text('1 comentário'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a caixa tem largura própria, alinhada ao texto, e o campo '
        'cresce de 3 a 8 linhas', (tester) async {
      await mount(tester);
      await openSpec(tester);
      await dragOver(tester, 'valor mínimo');
      final glass = find.ancestor(of: box, matching: find.byType(GlassSurface));
      final frame = tester.getRect(glass);
      expect(frame.width, 480);
      final (text, _) = spanOf('Pedidos acima');
      expect(frame.left, closeTo(text.dx, 2), reason: 'no recuo do texto');

      Future<double> fieldWith(int lines) async {
        tester
            .state<EditableTextState>(find.byType(EditableText))
            .updateEditingValue(
              TextEditingValue(text: List.filled(lines, 'linha').join('\n')),
            );
        await tester.pump();
        return tester.getSize(box).height;
      }

      final three = await fieldWith(1);
      expect(await fieldWith(3), three, reason: 'começa com 3 linhas');
      final eight = await fieldWith(8);
      expect(eight, greaterThan(three));
      expect(await fieldWith(15), eight, reason: 'passa de 8, rola');
      await unmount(tester);
    });

    testWidgets('o arrasto que termina sobre o índice abre a caixa', (
      tester,
    ) async {
      await mount(tester);
      await openSpec(tester);
      final (from, _) = spanOf('Pedidos acima');
      final toc = tester.getRect(find.byKey(const ValueKey('preview-toc')));
      await drag(tester, from, toc.center);
      expect(box, findsOneWidget);
      await comment(tester, 'tudo isso');
      expect(find.text('1 comentário'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('clique simples depois de uma seleção não reabre a caixa', (
      tester,
    ) async {
      await mount(tester);
      await openSpec(tester);
      await dragOver(tester, 'valor mínimo');
      expect(box, findsOneWidget);
      await click(tester, find.byKey(const ValueKey('comment-cancel')));
      expect(box, findsNothing);
      final (at, _) = spanOf('Pedidos acima');
      final mouse = await tester.startGesture(
        at,
        kind: PointerDeviceKind.mouse,
      );
      await mouse.up();
      await tester.pump();
      await tester.pump();
      expect(box, findsNothing);
      await unmount(tester);
    });

    testWidgets('apertar na caixa e soltar fora não engole a próxima '
        'seleção', (tester) async {
      await mount(tester);
      await openSpec(tester);
      await dragOver(tester, 'valor mínimo');
      // Aperta no campo e solta sobre o índice, fora da leitura.
      final toc = tester.getRect(find.byKey(const ValueKey('preview-toc')));
      await drag(tester, tester.getCenter(box), toc.center);
      expect(box, findsOneWidget, reason: 'soltar fora da caixa não fecha');
      await click(tester, find.byKey(const ValueKey('comment-cancel')));
      await dragOver(tester, 'Só para o Sudeste');
      expect(box, findsOneWidget);
      await unmount(tester);
    });

    testWidgets('lista numerada, tabela e código inline abrem a caixa', (
      tester,
    ) async {
      const text = '''# Lista

1. Primeiro item numerado
2. Segundo item numerado

| Campo | Valor |
|---|---|
| célula um | célula dois |

Chame `calcFrete()` antes do total.
''';
      final repo = await mount(tester);
      repo.pushFile(spec(text: text));
      await openSpec(tester);

      await dragOver(tester, 'Primeiro item');
      expect(box, findsOneWidget, reason: 'lista numerada');
      await comment(tester, 'um');

      final (from, _) = spanOf('célula um');
      final (_, to) = spanOf('célula dois');
      await drag(tester, from, to);
      expect(box, findsOneWidget, reason: 'tabela, entre colunas');
      await comment(tester, 'dois');

      final (start, _) = spanOf('Chame');
      final (_, end) = spanOf('antes do total');
      await drag(tester, start, end);
      expect(box, findsOneWidget, reason: 'código inline');
      await comment(tester, 'três');
      expect(find.text('3 comentários'), findsOneWidget);

      final pending = inject<PreviewReviews>().pending(bench).single.comments;
      expect([for (final c in pending) c.from], [3, 6, 10]);
      await unmount(tester);
    });

    testWidgets('o índice respira: 232 com borda, linhas de 28, subnível '
        'recuado e apagado, tooltip no cortado e segue a leitura', (
      tester,
    ) async {
      const long =
          'Uma seção com um título comprido demais para caber na coluna';
      final text = StringBuffer('# Documento\n\n## $long\n\ntexto\n\n');
      for (var i = 1; i <= 40; i++) {
        text.write('## Seção $i\n\n### Detalhe $i\n\n');
        text.write('Parágrafo da seção $i.\n\n' * 3);
      }
      final repo = await mount(tester);
      repo.pushFile(spec(text: text.toString()));
      await openSpec(tester);

      final toc = find.byKey(const ValueKey('preview-toc'));
      expect(tester.getSize(toc).width, 232);
      final frame = tester.widget<Container>(toc).decoration! as BoxDecoration;
      expect((frame.border! as Border).left.width, greaterThan(0));
      expect(tester.getSize(find.byKey(const ValueKey('toc-3'))).height, 28);
      // O título do documento é a margem; ## recua 12 e ### mais 12.
      Finder entry(String title) =>
          find.descendant(of: toc, matching: find.text(title));
      double x(String title) => tester.getTopLeft(entry(title)).dx;
      expect(x('Seção 1') - x('Documento'), 12);
      expect(x('Detalhe 1') - x('Seção 1'), 12);
      final muted = tester.widget<Text>(entry('Seção 1')).style!.color;
      final strong = tester.widget<Text>(entry('Documento')).style!.color;
      expect(muted, isNot(strong), reason: 'subnível mais apagado');

      Finder tip(String title) =>
          find.ancestor(of: entry(title), matching: find.byType(Tooltip));
      // O corte só se mede com o mouse em cima.
      expect(tip(long), findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(entry(long)));
      await tester.pump();
      expect(tip(long), findsOneWidget, reason: 'cortado: o título inteiro');
      await mouse.moveTo(tester.getCenter(entry('Seção 1')));
      await tester.pump();
      expect(tip('Seção 1'), findsNothing);
      await mouse.removePointer();
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('toc-0')),
          matching: find.byKey(const ValueKey('toc-current')),
        ),
        findsOneWidget,
      );

      // A leitura desce até o fim: o índice rola para a seção dela.
      final reading = find.byKey(const ValueKey('preview-scroll'));
      await tester.drag(reading, const Offset(0, -100000));
      await tester.pumpAndSettle();
      final mark = tester.getRect(find.byKey(const ValueKey('toc-current')));
      final column = tester.getRect(toc);
      expect(mark.top, greaterThanOrEqualTo(column.top));
      expect(mark.bottom, lessThanOrEqualTo(column.bottom));
      await unmount(tester);
    });

    /// 40 seções; [change] no lugar do primeiro parágrafo da seção 30.
    String doc(String change) {
      final text = StringBuffer('# Documento\n\n');
      for (var i = 1; i <= 40; i++) {
        text.write('## Seção $i\n\n');
        text.write('Parágrafo da seção $i.\n\n' * 4);
      }
      return text.toString().replaceFirst('Parágrafo da seção 30.', change);
    }

    testWidgets('aberta por um agente (egeon preview), a prévia segue a '
        'escrita dele e o card dele diz que ela está aberta', (tester) async {
      final repo = await mount(tester);
      repo.pushFile(spec(text: doc('Parágrafo da seção 30.')));
      inject<WebPreviews>().ask(
        bench,
        EditorTab.preview(specPath),
        opener: 'revisor',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
      expect(files(tester).openerOf(EditorTab.preview(specPath)), 'revisor');
      final scroll = find.byKey(const ValueKey('preview-scroll'));
      Finder text(String t) => find.descendant(
        of: scroll,
        matching: find.text(t, findRichText: true),
      );
      expect(text('Escrito agora.'), findsNothing);

      repo.pushFile(spec(text: doc('Escrito agora.'), node: 'revisor'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      final view = tester.getRect(scroll);
      final changed = tester.getRect(text('Escrito agora.'));
      expect(changed.top, greaterThanOrEqualTo(view.top));
      expect(changed.bottom, lessThanOrEqualTo(view.bottom));

      final cubit = files(tester);
      await tester.pumpWidget(
        egHost(
          size: const Size(1600, 900),
          BlocProvider.value(
            value: cubit,
            child: const Column(
              children: [
                FilesCardBadge(nodeId: 'revisor'),
                FilesCardBadge(nodeId: 'codex'),
              ],
            ),
          ),
        ),
      );
      expect(find.text('spec-checkout.md aberto à direita'), findsOneWidget);
      expect(find.byKey(const ValueKey('card-file-codex')), findsNothing);
      await unmount(tester);
    });

    testWidgets('aberta pela pessoa, a prévia não rola sozinha quando o '
        'arquivo muda', (tester) async {
      final again = await mount(tester);
      final scroll = find.byKey(const ValueKey('preview-scroll'));
      Finder text(String t) => find.descendant(
        of: scroll,
        matching: find.text(t, findRichText: true),
      );
      again.pushFile(spec(text: doc('Parágrafo da seção 30.')));
      await openSpec(tester);
      again.pushFile(spec(text: doc('Escrito agora.')));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(text('Escrito agora.'), findsNothing);
      await unmount(tester);
    });

    testWidgets('o índice leva a um título que a lista preguiçosa nunca '
        'montou, e a seção atual vem com ele', (tester) async {
      final text = StringBuffer('# Documento\n\n');
      for (var i = 1; i <= 40; i++) {
        text.write('## Seção $i\n\n');
        text.write('Parágrafo da seção $i.\n\n' * 6);
      }
      final repo = await mount(tester);
      repo.pushFile(spec(text: text.toString()));
      await openSpec(tester);
      final scroll = find.byKey(const ValueKey('preview-scroll'));
      Finder heading(String title) => find.descendant(
        of: scroll,
        matching: find.text(title, findRichText: true),
      );
      expect(heading('Seção 18'), findsNothing, reason: 'fora da tela');

      await tester.tap(find.byKey(const ValueKey('toc-18')));
      await tester.pumpAndSettle();
      final view = tester.getRect(scroll);
      final top = tester.getRect(heading('Seção 18'));
      expect(top.top, greaterThanOrEqualTo(view.top));
      expect(top.top, lessThan(view.top + 120), reason: 'no topo da leitura');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('toc-18')),
          matching: find.byKey(const ValueKey('toc-current')),
        ),
        findsOneWidget,
      );
      await unmount(tester);
    });

    testWidgets('o índice segue a leitura com folga: parado entre 35% e 65%, '
        'saindo leva a seção ao centro, e no fim para no limite; o clique não '
        'rola o índice', (tester) async {
      final text = StringBuffer('# Documento\n\n');
      for (var i = 1; i <= 60; i++) {
        text.write('## Seção $i\n\n');
        text.write('Parágrafo da seção $i.\n\n' * 3);
      }
      final repo = await mount(tester);
      repo.pushFile(spec(text: text.toString()));
      await openSpec(tester);
      final tocList = find.descendant(
        of: find.byKey(const ValueKey('preview-toc')),
        matching: find.byType(Scrollable),
      );
      ScrollPosition toc() => tester.state<ScrollableState>(tocList).position;
      final reading = find.byKey(const ValueKey('preview-scroll'));
      int current() {
        final item = find.ancestor(
          of: find.byKey(const ValueKey('toc-current')),
          matching: find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                RegExp(r'^toc-\d+$')
                    .hasMatch((w.key! as ValueKey<String>).value),
          ),
        );
        final key = tester.widget(item.first).key! as ValueKey<String>;
        return int.parse(key.value.substring(4));
      }

      /// Onde o meio da seção atual está, em fração da altura do índice.
      double share() {
        final view = tester.getRect(tocList);
        final row = tester.getRect(find.byKey(ValueKey('toc-${current()}')));
        return (row.center.dy - view.top) / view.height;
      }

      expect(toc().maxScrollExtent, greaterThan(0), reason: 'índice maior');
      var stayed = false;
      var moved = false;
      while (toc().pixels < toc().maxScrollExtent) {
        final before = toc().pixels;
        final was = current();
        await tester.drag(reading, const Offset(0, -60));
        await tester.pumpAndSettle();
        if (current() == was) continue;
        if (toc().pixels == before) {
          // Não rolou: a seção nova ficou dentro da folga (ou no topo).
          expect(share(), lessThanOrEqualTo(0.65 + 0.05));
          if (share() > 0.35) stayed = true;
        } else {
          moved = true;
          // Rolou: a seção no centro, ou o índice no fim.
          if (toc().pixels < toc().maxScrollExtent) {
            expect(share(), closeTo(0.5, 0.03));
          }
        }
      }
      expect(stayed, isTrue, reason: 'houve troca dentro da faixa sem rolar');
      expect(moved, isTrue, reason: 'saindo da faixa, rolou');
      // A leitura até o fim: o índice para no limite, sem passar.
      await tester.drag(reading, const Offset(0, -100000));
      await tester.pumpAndSettle();
      expect(toc().pixels, toc().maxScrollExtent);

      // Clicar num item do índice não o rola atrás da seção.
      final at = toc().pixels;
      final visible = tester.getRect(tocList);
      final target = [
        for (var i = 1; i <= 60; i++)
          if (find.byKey(ValueKey('toc-$i')).evaluate().isNotEmpty &&
              tester.getRect(find.byKey(ValueKey('toc-$i'))).bottom <
                  visible.bottom &&
              tester.getRect(find.byKey(ValueKey('toc-$i'))).top > visible.top)
            i,
      ].first;
      await tester.tap(find.byKey(ValueKey('toc-$target')));
      await tester.pumpAndSettle();
      expect(current(), target);
      expect(toc().pixels, at, reason: 'o clique não rola o índice');
      await unmount(tester);
    });

    testWidgets('a leitura usa a largura do painel: 56 à esquerda, 40 à '
        'direita, e o índice só quando cabe', (tester) async {
      await mount(tester);
      files(tester).openPreview(specPath);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
      final view = tester.getRect(find.byKey(const ValueKey('preview-scroll')));
      final reading = find.byKey(const ValueKey('preview-reading'));
      final toc = tester.getRect(find.byKey(const ValueKey('preview-toc')));
      // Os 56 da esquerda contam os 30 do marcador, que o bloco desenha.
      expect(
        tester.widget<SliverPadding>(reading).padding,
        const EdgeInsets.fromLTRB(56 - 30, 28, 40, 120),
      );
      expect(view.right, toc.left);
      expect(view.width, greaterThan(620), reason: 'sem a coluna de 620');

      tester.view.physicalSize = const Size(900, 900);
      await tester.pump();
      expect(find.byKey(const ValueKey('preview-toc')), findsNothing);
      await unmount(tester);
    });

    testWidgets('⌘⇧V alterna entre o .md e a prévia; a trilha abre o texto', (
      tester,
    ) async {
      await mount(tester);
      final cubit = files(tester)..open(specPath);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
      expect(find.byKey(const ValueKey('file-open-preview')), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(cubit.layout.activePath, EditorTab.preview(specPath));
      expect(find.byType(MarkdownPreview), findsOneWidget);

      expect(find.byKey(const ValueKey('preview-source')), findsNothing);
      await unmount(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });
}
