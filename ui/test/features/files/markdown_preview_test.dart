import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/domain/repository/composer_focus.dart';
import 'package:egeon_deck/core/domain/repository/preview_reviews.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_pending_reviews_cubit.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/pending_review_line.dart';
import 'package:egeon_deck/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/domain/errors/files_error.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_cubit.dart';
import 'package:egeon_deck/features/files/presentation/cubit/markdown_preview_cubit.dart';
import 'package:egeon_deck/features/files/presentation/cubit/preview_review_cubit.dart';
import 'package:egeon_deck/features/files/presentation/page/files_scope.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_workbench.dart';
import 'package:egeon_deck/features/files/presentation/widgets/markdown_preview.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_files_repository.dart';
import '../../support/files_fixtures.dart';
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

PreviewReviewCubit reviewCubit() =>
    inject<PreviewReviewCubit>((workbenchId: bench, path: specPath));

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
      final cubit = reviewCubit();
      expect(cubit.state.agent, 'codex', reason: 'sem autor, o do composer');
      cubit.author('claude');
      expect(cubit.state.agent, 'claude');
      expect(cubit.state.agents, ['claude', 'codex', 'revisor']);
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
      expect(cubit.state.pendingIn(7, 8), 1);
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
      expect(cubit.state.sentIn(12, 12), isTrue, reason: 'vira ✓');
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
      final failures = <FilesError>[];
      final sub = cubit.failures.listen(failures.add);
      cubit.start(draftAt());
      cubit.add('x');
      await cubit.sendAll();
      await pump();
      expect(failures.single, isA<FilesRefused>());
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
          const FilesScope(
            workbenchId: bench,
            full: true,
            child: Focus(autofocus: true, child: FilesWorkbench(full: true)),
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
      expect(find.text('claude'), findsWidgets);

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
      expect(find.byKey(const ValueKey('marker-sent')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a leitura usa a largura do painel: 56 à esquerda, 40 à '
        'direita, e o índice só quando cabe', (tester) async {
      await mount(tester);
      files(tester).openPreview(specPath);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
      final view = tester.getRect(find.byType(SingleChildScrollView).first);
      final reading = find.byKey(const ValueKey('preview-reading'));
      final toc = tester.getRect(find.byKey(const ValueKey('preview-toc')));
      // Os 56 da esquerda contam os 30 do marcador, que o bloco desenha.
      expect(
        tester.widget<Padding>(reading).padding,
        const EdgeInsets.fromLTRB(56 - 30, 28, 40, 120),
      );
      expect(view.right, toc.left);
      expect(tester.getRect(reading).width, view.width);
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

      await tester.tap(find.byKey(const ValueKey('preview-source')));
      await tester.pump();
      expect(cubit.layout.activePath, specPath);
      await unmount(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });
}
