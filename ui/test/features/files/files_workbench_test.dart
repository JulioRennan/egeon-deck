import 'package:egeon_deck/commons/widgets/eg/tooltip.dart';
import 'package:egeon_deck/commons/utils/code_highlights.dart';
import 'package:egeon_deck/commons/widgets/code_editor.dart';
import 'package:egeon_deck/commons/widgets/file_type_icon.dart';
import 'package:egeon_deck/commons/utils/app_shortcut.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/domain/repository/message_reveals.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_card_badge.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_step_chip.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/domain/entities/file_queries.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/presentation/cubit/file_cubit.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_cubit.dart';
import 'package:egeon_deck/features/files/presentation/page/files_scope.dart';
import 'package:egeon_deck/features/files/presentation/widgets/file_editor.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_workbench.dart';
import 'package:egeon_deck/features/preview/presentation/cubit/preview_review_cubit.dart';
import 'package:egeon_deck/features/preview/presentation/widgets/preview_comment_box.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_files_repository.dart';
import '../../support/files_fixtures.dart';
import '../../support/inject_fakes.dart';

import 'package:egeon_deck/features/files/presentation/cubit/files_session.dart';

const cartPath = 'src/checkout/cart.ts';

FileDocument cart({String version = '1', String? lockedBy}) =>
    FileDocument.fromMap(
      contractFileEvent(version: version, lockedBy: lockedBy)..remove('topic'),
    );

/// O quadro da fixture sem a janela de prévia à vista: estes testes são do
/// editor (a prévia tem os dela).
FilesBoard board() {
  final fixture = FilesBoard.fromMap(contractFilesEvent()..remove('topic'));
  var layout = fixture.layout;
  for (final tab in [...layout.preview.tabs]) {
    layout = layout.closingPreview(tab);
  }
  return fixture.withLayout(layout);
}

/// O re_editor agenda o piscar do cursor num `Future` fora do macOS.
final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

Future<FakeFilesRepository> mount(
  WidgetTester tester, {
  FileDocument? file,
  bool full = false,
  Map<String, List<FileEntry>>? dirs,
}) async {
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeFilesRepository(
    board: board(),
    files: {cartPath: file ?? cart()},
    dirs: dirs,
  );
  injectFakes(files: repo);
  await tester.pumpWidget(
    egHost(
      size: const Size(1600, 900),
      FilesScope(
        workbenchId: '7f3c2a',
        full: full,
        // Na casca o foco está sempre em algum lugar abaixo do escopo.
        child: Focus(
          autofocus: true,
          child: full
              ? const FilesWorkbench(full: true)
              : const Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: SizedBox.expand()),
                    SizedBox(width: 940, child: FilesWorkbench(full: false)),
                  ],
                ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return repo;
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

FileCubit fileCubit(WidgetTester tester) =>
    tester.element(find.byType(FileEditor).first).read<FileCubit>();

void main() {
  testWidgets(
    'ao lado: trilho, só o projeto na lateral, abas, caminho e status',
    (tester) async {
      await mount(tester);
      expect(find.byKey(const ValueKey('files-rail-changes')), findsOneWidget);
      expect(find.text('Projeto'), findsOneWidget);
      expect(find.text('Não commitado'), findsNothing);
      expect(
        find.byKey(const ValueKey('files-rail-search')),
        findsNothing,
        reason: 'a busca é pelo ⌘⇧F (decisão 123)',
      );
      expect(find.byKey(const ValueKey('tab-0-$cartPath')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('tab-1-src/checkout/types.ts')),
        findsOneWidget,
        reason: 'a divisão empilha o segundo grupo',
      );
      expect(find.textContaining('deck-frete'), findsWidgets);
      expect(find.textContaining('TypeScript'), findsWidgets);
      expect(find.textContaining('editado por '), findsOneWidget);
      await unmount(tester);
    },
    variant: macOS,
  );

  testWidgets('o trilho conta e lista o que não foi commitado, de quem for', (
    tester,
  ) async {
    await mount(tester);
    final status = board().status;
    expect(status, isNotEmpty);
    await tester.tap(find.byKey(const ValueKey('files-rail-changes')));
    await tester.pump();
    expect(find.text('Não commitado'), findsOneWidget);
    for (final path in status.keys) {
      expect(find.byKey(ValueKey('pending-$path')), findsOneWidget);
    }
    await unmount(tester);
  }, variant: macOS);

  testWidgets(
    'ícone pelo tipo na árvore, na aba e nas mudanças (decisão 97)',
    (tester) async {
      await mount(
        tester,
        dirs: {
          '': const [
            FileEntry(name: 'src', dir: true),
            FileEntry(name: 'Cargo.toml', dir: false),
          ],
          'src': const [FileEntry(name: 'main.rs', dir: false)],
        },
      );
      Iterable<FileTypeIcon> icons() =>
          tester.widgetList<FileTypeIcon>(find.byType(FileTypeIcon));
      expect(
        icons().where((i) => i.path == cartPath && !i.folder),
        hasLength(1),
        reason: 'a aba',
      );

      FileTypeIcon src() => icons().singleWhere((i) => i.path == 'src');
      expect((src().folder, src().open), (true, false));
      expect(icons().where((i) => i.path == 'Cargo.toml'), hasLength(1));

      await tester.tap(find.byKey(const ValueKey('tree-src')));
      await tester.pump();
      await tester.pump();
      expect(src().open, isTrue, reason: 'pasta aberta, ícone aberto');
      expect(icons().where((i) => i.path == 'src/main.rs'), hasLength(1));
      await unmount(tester);
    },
    variant: macOS,
  );

  testWidgets('⌘⇧E fecha e abre o painel', (tester) async {
    final repo = await mount(tester);
    Future<void> side() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
    }

    await side();
    expect(repo.layouts.last.side, isFalse);
    await side();
    expect(repo.layouts.last.side, isTrue);
    await unmount(tester);
  }, variant: macOS);

  testWidgets('clique numa mudança abre a aba; ⌘\\ junta a divisão', (
    tester,
  ) async {
    final repo = await mount(tester);
    await tester.tap(find.byKey(const ValueKey('files-rail-changes')));
    await tester.pump();
    // O clique mostra o diff (decisão 124); com ⌥, o texto.
    await tester.tap(find.byKey(const ValueKey('pending-README.md')));
    await tester.pump();
    expect(find.byKey(const ValueKey('changes-view')), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.tap(find.byKey(const ValueKey('pending-README.md')));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    expect(find.byKey(const ValueKey('tab-0-README.md')), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.meta);
    await tester.sendKeyEvent(LogicalKeyboardKey.backslash);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.meta);
    await tester.pump();
    expect(repo.layouts.last.split, isFalse);
    await unmount(tester);
  }, variant: macOS);

  testWidgets('editar marca a aba; salvar grava com a versão de base', (
    tester,
  ) async {
    final repo = await mount(tester);
    expect(find.byKey(const ValueKey('tab-unsaved')), findsNothing);
    fileCubit(tester).edit('${cartText}x');
    await tester.pump();
    expect(find.byKey(const ValueKey('tab-unsaved')), findsOneWidget);
    tester.element(find.byType(FileEditor).first).read<FilesCubit>()
      ..focus(0)
      ..requestSave();
    await tester.pump();
    await tester.pump();
    expect(repo.writes.single.version, '1');
    expect(repo.writes.single.text, '${cartText}x');
    expect(find.byKey(const ValueKey('tab-unsaved')), findsNothing);
    await unmount(tester);
  }, variant: macOS);

  testWidgets(
    'fechar a aba com edição não salva pergunta: Cancelar, Descartar, Salvar',
    (tester) async {
      final repo = await mount(tester);
      final tab = find.byKey(const ValueKey('tab-0-$cartPath'));
      Future<void> closeByMenu() async {
        await tester.tap(find.byKey(const ValueKey('more-0')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Fechar a aba'));
        await tester.pumpAndSettle();
      }

      fileCubit(tester).edit('${cartText}x');
      await tester.pump();
      await closeByMenu();
      expect(find.text('Salvar cart.ts antes de fechar?'), findsOne);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(tab, findsOne, reason: 'Cancelar não fecha');

      await closeByMenu();
      await tester.tap(find.byKey(const ValueKey('close-tab-save')));
      await tester.pumpAndSettle();
      expect(repo.writes.single.text, '${cartText}x');
      expect(tab, findsNothing);
      expect(inject<FilesSession>().buffer('7f3c2a', cartPath), isNull);

      await unmount(tester);
    },
    variant: macOS,
  );

  testWidgets('Descartar fecha e joga fora; sem edição não pergunta', (
    tester,
  ) async {
    final repo = await mount(tester);
    final tab = find.byKey(const ValueKey('tab-0-$cartPath'));
    fileCubit(tester).edit('${cartText}x');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('more-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fechar a aba'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('close-tab-discard')));
    await tester.pumpAndSettle();
    expect(tab, findsNothing);
    expect(repo.writes, isEmpty);
    expect(inject<FilesSession>().buffer('7f3c2a', cartPath), isNull);
    await unmount(tester);
  }, variant: macOS);

  testWidgets('as cores do tópico chegam ao editor; editar pede as do texto '
      'novo (decisão 96)', (tester) async {
    final colored = FileDocument.fromMap({
      ...cart().toMap(),
      'syntax': {
        'spans': [1, 0, 6, 1],
      },
    });
    final repo = await mount(tester, file: colored);
    CodeHighlights? shown() => tester
        .widget<CodeEditorView>(find.byType(CodeEditorView).first)
        .highlights;
    expect(shown()!.runs(0).single.token, CodeToken.keyword);
    expect(shown()!.lines.first, startsWith('import'));

    repo.syntaxOf = (text) => [1, 0, 1, 0];
    fileCubit(tester).edit('// x\n$cartText');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(repo.syntaxAsked.single.text, '// x\n$cartText');
    expect(shown()!.lines.first, '// x');
    expect(shown()!.runs(0).single.token, CodeToken.comment);
    await unmount(tester);
  }, variant: macOS);

  testWidgets('travado: nada escrito na tela; quem tenta digitar é avisado', (
    tester,
  ) async {
    await mount(tester, file: cart(lockedBy: 'claude'));
    const warning = 'claude está editando este arquivo';
    expect(find.textContaining('somente leitura'), findsNothing);
    final code = find.byType(CodeEditorView).first;
    await tester.tap(code);
    await tester.pump();
    expect(find.text(warning), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await tester.pump();
    expect(find.text(warning), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await unmount(tester);
  }, variant: macOS);

  testWidgets('⌘P busca pelo core e ↵ abre o arquivo', (tester) async {
    final repo = await mount(tester);
    repo.found = const [
      FoundFile(path: 'src/lib/money.ts', hits: [8, 9]),
    ];
    await tester.sendKeyDownEvent(LogicalKeyboardKey.meta);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.meta);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('files-palette-field')), findsOneWidget);
    expect(find.textContaining('abrir ao lado', findRichText: true), findsOne);
    await tester.enterText(
      find.byKey(const ValueKey('files-palette-field')),
      'mon',
    );
    await tester.pump();
    await tester.pump();
    expect(repo.queries, contains('mon'));
    expect(find.byKey(const ValueKey('palette-item-0')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('files-palette-field')), findsNothing);
    expect(repo.layouts.last.openPaths, contains('src/lib/money.ts'));
    await unmount(tester);
  }, variant: macOS);

  testWidgets(
    'fora do macOS: Ctrl+P abre a paleta e Ctrl+Shift+E fecha o painel',
    (tester) async {
      debugUsesCommandKey = false;
      addTearDown(() => debugUsesCommandKey = true);
      final repo = await mount(tester);
      expect(find.text('Ctrl+P'), findsWidgets);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(repo.layouts.last.side, isFalse);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('files-palette-field')), findsOneWidget);
      await unmount(tester);
    },
    variant: macOS,
  );

  testWidgets('tela inteira: grupos lado a lado e o histórico à direita', (
    tester,
  ) async {
    await mount(tester, full: true);
    expect(find.byKey(const ValueKey('files-divider')), findsNothing);
    final a = tester.getTopLeft(find.byKey(const ValueKey('tab-0-$cartPath')));
    final b = tester.getTopLeft(
      find.byKey(const ValueKey('tab-1-src/checkout/types.ts')),
    );
    expect(a.dy, b.dy, reason: 'lado a lado na tela inteira');
    await tester.tap(find.byKey(const ValueKey('files-history-0')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Histórico do arquivo'), findsOneWidget);
    expect(find.textContaining('Editou linhas'), findsWidgets);
    await unmount(tester);
  }, variant: macOS);

  testWidgets(
    'o chip do passo: contas do agente, "aberto ao lado" e clique abre',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeFilesRepository(
        board: board(),
        files: {cartPath: cart()},
      );
      injectFakes(files: repo);
      const root = '/Users/x/loja/deck';
      await tester.pumpWidget(
        egHost(
          size: const Size(1600, 900),
          FilesScope(
            workbenchId: '7f3c2a',
            child: const Column(
              children: [
                FilesStepChip(
                  path: '$root/$cartPath',
                  counts: (added: 3, removed: 1),
                ),
                FilesStepChip(path: '$root/README.md'),
                FilesStepChip(
                  path: '/fora/x.ts',
                  counts: (added: 1, removed: 0),
                ),
                FilesCardBadge(nodeId: 'claude'),
                FilesCardBadge(nodeId: 'codex'),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('step-file-$cartPath')), findsOne);
      expect(find.text('+3'), findsOne);
      expect(find.text('−1'), findsOne);
      expect(find.byKey(const ValueKey('step-file-open')), findsOne);
      expect(find.byKey(const ValueKey('step-file-x.ts')), findsNothing);
      expect(find.text('cart.ts aberto à direita'), findsOne);
      expect(find.byKey(const ValueKey('card-file-codex')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('step-file-README.md')));
      await tester.pump();
      expect(repo.layouts.last.activePath, 'preview:README.md');
      expect(find.byKey(const ValueKey('card-file-codex')), findsOne);

      // Painel fechado: sem o files/ assinado, o chip segue com as contas
      // do passo; a pastilha some.
      tester
          .element(find.byType(FilesCardBadge).first)
          .read<FilesCubit>()
          .setSide(false);
      // O aviso do cubit chega numa microtarefa, depois do primeiro quadro.
      await tester.pump();
      await tester.pump();
      expect(repo.boardWatchers, 0);
      expect(find.byKey(const ValueKey('step-file-$cartPath')), findsOne);
      expect(find.text('+3'), findsOne);
      expect(find.text('−1'), findsOne);
      expect(find.byKey(const ValueKey('card-file-codex')), findsNothing);
      await unmount(tester);
    },
    variant: macOS,
  );

  testWidgets(
    'os chips do trecho: um por arquivo, com as contas do core e a dica',
    (tester) async {
      final repo = FakeFilesRepository(board: board());
      injectFakes(files: repo);
      await tester.pumpWidget(
        egHost(
          FilesScope(
            workbenchId: '7f3c2a',
            child: const FilesTurnChips(
              files: [
                (path: cartPath, added: 3, removed: 1),
                (path: 'src/checkout/cart.test.ts', added: 18, removed: 0),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('+18'), findsOne);
      expect(find.text('−0'), findsOne);
      expect(find.byKey(const ValueKey('step-file-open')), findsOne);
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message.startsWith('Clique abre ao lado'),
        ),
        findsNWidgets(2),
      );
      await tester.tap(
        find.byKey(const ValueKey('step-file-src/checkout/cart.test.ts')),
      );
      await tester.pump();
      expect(repo.layouts.last.activePath, 'src/checkout/cart.test.ts');
    },
  );

  testWidgets(
    '"Ver turno na conversa" pede a mensagem ao chat e troca para ele',
    (tester) async {
      final chat = <String>[];
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      injectFakes(
        files: FakeFilesRepository(board: board(), files: {cartPath: cart()}),
      );
      await tester.pumpWidget(
        egHost(
          size: const Size(1600, 900),
          FilesScope(
            workbenchId: '7f3c2a',
            full: true,
            onShowChat: () => chat.add('chat'),
            child: const FilesWorkbench(full: true),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('files-history-0')));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Ver turno na conversa').first);
      await tester.pump();
      expect(inject<MessageReveals>().take('7f3c2a'), 'r|u9');
      expect(chat, ['chat']);
      await unmount(tester);
    },
    variant: macOS,
  );

  test('o injector monta o cubit dos arquivos da bancada', () {
    injectFakes();
    expect(inject<FilesCubit>('w'), isA<FilesCubit>());
  });

  testWidgets('a seleção vira pedido: Tab troca o agente, a marca anda com o '
      'texto e diz quem resolve', (tester) async {
    final repo = await mount(tester, full: true);
    final editor = find.byType(CodeEditorView).first;
    CodeEditorController code() =>
        tester.widget<CodeEditorView>(editor).controller;
    code().selectLines((from: 3, to: 4));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('comment-field')),
      findsNothing,
      reason: 'selecionar para copiar não abre a caixa',
    );
    await tester.tap(find.byKey(const ValueKey('ask-change')));
    await tester.pump();
    String agent() => tester
        .element(find.byKey(const ValueKey('comment-field')))
        .read<PreviewReviewCubit>()
        .state
        .agent!;
    final first = agent();
    expect(
      tester.getSize(find.byType(PreviewCommentBox)).height,
      lessThan(240),
      reason: 'do tamanho do conteúdo',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('comment-field')),
        matching: find.byType(EditableText),
      ),
      'tira isso',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final other = agent();
    expect(other, isNot(first));
    await tester.tap(find.byKey(const ValueKey('comment-send-now')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('ask-change')), findsNothing);
    final sent = repo.reviews.single;
    expect((sent.to, repo.privateReviews), (other, 1));
    expect(sent.quotes.single.toMap(), {
      'path': cartPath,
      'from': 3,
      'to': 4,
      'label': 'cart.ts › linhas 3–4',
      'comment': 'tira isso',
    });
    repo.agentStates.add((other, 'working'));
    await tester.pump();
    expect(find.text('$other resolvendo…', findRichText: true), findsOneWidget);
    double y() =>
        tester.getTopLeft(find.byKey(const ValueKey('note-working'))).dy;
    final before = y();
    code().replaceText('// nova\n${code().text}');
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(y(), greaterThan(before), reason: 'uma linha entrou antes');
    repo.agentStates.add((other, 'waiting'));
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const ValueKey('note-done')), findsOneWidget);
    await unmount(tester);
  }, variant: macOS);
}
