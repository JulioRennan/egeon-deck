import 'package:egeon_deck/commons/utils/code_highlights.dart';
import 'package:egeon_deck/commons/widgets/code_editor.dart';
import 'package:egeon_deck/commons/widgets/file_type_icon.dart';
import 'package:egeon_deck/commons/utils/app_shortcut.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/domain/repository/composer_focus.dart';
import 'package:egeon_deck/core/domain/entities/message_quote.dart';
import 'package:egeon_deck/core/domain/repository/conversation_requests.dart';
import 'package:egeon_deck/core/domain/repository/file_quotes.dart';
import 'package:egeon_deck/core/domain/repository/message_reveals.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_actions.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_card_badge.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_step_chip.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/domain/entities/file_queries.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/presentation/cubit/file_cubit.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_cubit.dart';
import 'package:egeon_deck/features/files/presentation/page/files_scope.dart';
import 'package:egeon_deck/features/files/presentation/page/files_split.dart';
import 'package:egeon_deck/features/files/presentation/widgets/file_editor.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_side_button.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_workbench.dart';
import 'package:egeon_deck/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_deck/features/files/domain/repository/files_repository.dart';
import 'package:egeon_deck/features/files/presentation/widgets/editor_drop.dart';
import 'package:egeon_deck/features/files/presentation/widgets/editor_group_view.dart';
import 'package:flutter/gestures.dart';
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

FilesBoard board() => FilesBoard.fromMap(contractFilesEvent()..remove('topic'));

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
              : const FilesSplit(
                  child: Center(child: FilesSideButton(toolbar: true)),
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
  testWidgets('ao lado: trilho, mudanças por agente, abas, caminho e status', (
    tester,
  ) async {
    await mount(tester);
    expect(find.byKey(const ValueKey('files-divider')), findsOneWidget);
    expect(find.byKey(const ValueKey('files-rail-changes')), findsOneWidget);
    expect(find.byKey(const ValueKey('changes-claude')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('change-claude-$cartPath')),
      findsOneWidget,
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
  }, variant: macOS);

  testWidgets('ícone pelo tipo na árvore, na aba e nas mudanças (decisão 97)', (
    tester,
  ) async {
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
      hasLength(2),
      reason: 'a aba e a linha da mudança',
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
  }, variant: macOS);

  testWidgets('o botão "Arquivos ao lado" fecha e abre o painel', (
    tester,
  ) async {
    final repo = await mount(tester);
    await tester.tap(find.byKey(const ValueKey('files-side')));
    await tester.pump();
    expect(find.byKey(const ValueKey('files-divider')), findsNothing);
    expect(repo.layouts.last.side, isFalse);
    await tester.tap(find.byKey(const ValueKey('files-side')));
    await tester.pump();
    expect(find.byKey(const ValueKey('files-divider')), findsOneWidget);
    await unmount(tester);
  }, variant: macOS);

  testWidgets('clique numa mudança abre a aba; ⌘\\ junta a divisão', (
    tester,
  ) async {
    final repo = await mount(tester);
    // O markdown abre na prévia (decisão 98); com ⌥, no texto.
    await tester.tap(find.byKey(const ValueKey('change-codex-README.md')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('tab-0-preview:README.md')),
      findsOneWidget,
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.tap(find.byKey(const ValueKey('change-codex-README.md')));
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

  testWidgets('travado: somente leitura enquanto o agente edita', (
    tester,
  ) async {
    await mount(tester, file: cart(lockedBy: 'claude'));
    expect(find.byKey(const ValueKey('file-locked')), findsOneWidget);
    expect(find.text('somente leitura enquanto claude edita'), findsOne);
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
    await tester.tap(find.byKey(const ValueKey('files-rail-history')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Histórico do arquivo'), findsOneWidget);
    expect(find.textContaining('Editou linhas'), findsWidgets);
    await unmount(tester);
  }, variant: macOS);

  testWidgets(
    'citar põe o chip na caixa do composer; mandar põe o agente no Para',
    (tester) async {
      await mount(tester);
      final actions = FilesActions.maybeOf(
        tester.element(find.byType(FileEditor).first),
      )!;
      const quote = MessageQuote(path: cartPath, from: 14, to: 16);
      actions.onQuote!(quote);
      expect(inject<FileQuotes>().of('7f3c2a'), [quote]);
      actions.onSendTo!('revisor', quote);
      expect(inject<FileQuotes>().of('7f3c2a'), [quote]);
      expect(inject<ConversationRequests>().take('7f3c2a')?.agent, 'revisor');

      // Linhas sem autor: o composer do chat e, sem ele, o 1º de agents.
      final files = tester
          .element(find.byType(FileEditor).first)
          .read<FilesCubit>();
      expect(files.defaultAgent, 'claude', reason: 'o 1º de agents');
      inject<ComposerFocus>().publish(
        '7f3c2a',
        agent: 'revisor',
        agents: const ['revisor'],
      );
      expect(files.defaultAgent, 'revisor', reason: 'a conversa em foco');
      await unmount(tester);
    },
    variant: macOS,
  );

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
    'os chips do trecho: um por arquivo, com as contas do core e a legenda',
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
      expect(find.textContaining('Clique abre ao lado'), findsOne);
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
      await tester.tap(find.byKey(const ValueKey('files-rail-history')));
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

  group('arrastar e soltar abas (como no VS Code)', () {
    const types = 'src/checkout/types.ts';
    const notes = 'src/checkout/notes.ts';

    FilesCubit files(WidgetTester tester) =>
        tester.element(find.byType(EditorGroupView).first).read<FilesCubit>();

    List<List<String>> tabs(WidgetTester tester) => [
      for (final g in files(tester).layout.groups) g.tabs,
    ];

    Future<void> only(WidgetTester tester, List<String> tabs) async {
      files(tester);
      final repo = inject<FilesRepository>() as FakeFilesRepository;
      repo.push(
        board().withLayout(
          EditorLayout(
            side: true,
            groups: [EditorGroup(tabs: tabs, active: tabs.first)],
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    /// Arrasta com o mouse de [from] a [to], em passos; [during] olha a tela
    /// antes de soltar.
    Future<void> dragMouse(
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
      for (var i = 1; i <= 10; i++) {
        await mouse.moveTo(Offset.lerp(from, to, i / 10)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      during?.call();
      await mouse.up();
      await tester.pump();
      await tester.pump();
    }

    Rect body(WidgetTester tester, int group) => tester.getRect(
      find.descendant(
        of: find.byKey(ValueKey('group-$group')),
        matching: find.byType(GroupDropZone),
      ),
    );

    testWidgets('a borda divide do lado dela (o tom na metade); o meio de '
        'outro grupo move para ele, e o grupo vazio fecha', (tester) async {
      await mount(tester, full: true);
      await only(tester, [cartPath, types]);
      final area = body(tester, 0);
      await dragMouse(
        tester,
        tester.getCenter(find.byKey(const ValueKey('tab-0-$types'))),
        Offset(area.right - 40, area.center.dy),
        during: () {
          final zone = tester.getRect(
            find.byKey(const ValueKey('drop-zone-after')),
          );
          expect(zone.width, closeTo(area.width / 2, 1), reason: 'a metade');
          expect(zone.right, closeTo(area.right, 1));
          final cursor = tester.widget<MouseRegion>(
            find.descendant(
              of: find.byType(EditorDragCursor),
              matching: find.byType(MouseRegion),
            ),
          );
          expect(cursor.cursor, SystemMouseCursors.grabbing);
        },
      );
      expect(tabs(tester), [
        [cartPath],
        [types],
      ]);
      expect(files(tester).layout.focused, 1);

      // De volta, no meio do primeiro grupo: o segundo fica vazio e fecha.
      final first = body(tester, 0);
      await dragMouse(
        tester,
        tester.getCenter(find.byKey(const ValueKey('tab-1-$types'))),
        first.center,
        during: () => expect(
          tester.getRect(find.byKey(const ValueKey('drop-zone-center'))),
          first,
        ),
      );
      expect(tabs(tester), [
        [cartPath, types],
      ]);
      await unmount(tester);
    }, variant: macOS);

    testWidgets('com dois grupos, a borda vizinha vai ao outro grupo e a de '
        'fora é o meio; a única aba do único grupo não divide', (tester) async {
      await mount(tester, full: true);
      await only(tester, [cartPath]);
      final area = body(tester, 0);
      await dragMouse(
        tester,
        tester.getCenter(find.byKey(const ValueKey('tab-0-$cartPath'))),
        Offset(area.right - 40, area.center.dy),
        during: () => expect(
          find.byKey(const ValueKey('drop-zone-center')),
          findsOneWidget,
          reason: 'sem o que sobrar, a borda é o meio',
        ),
      );
      expect(tabs(tester), [
        [cartPath],
      ]);
      await unmount(tester);
    }, variant: macOS);

    testWidgets('na faixa, o marcador mostra onde a aba entra; soltar '
        'reordena, e vinda do outro grupo entra ali', (tester) async {
      await mount(tester, full: true);
      await only(tester, [cartPath, types, notes]);
      final cart = tester.getRect(
        find.byKey(const ValueKey('tab-0-$cartPath')),
      );
      await dragMouse(
        tester,
        tester.getCenter(find.byKey(const ValueKey('tab-0-$notes'))),
        Offset(cart.left + 6, cart.center.dy),
        during: () {
          final marker = tester.getRect(
            find.byKey(const ValueKey('drop-marker')),
          );
          expect(marker.center.dx, closeTo(cart.left, 2), reason: 'antes dela');
        },
      );
      expect(tabs(tester), [
        [notes, cartPath, types],
      ]);

      // Divide com types à direita e a traz de volta entre notes e cart.
      final area = body(tester, 0);
      await dragMouse(
        tester,
        tester.getCenter(find.byKey(const ValueKey('tab-0-$types'))),
        Offset(area.right - 40, area.center.dy),
      );
      expect(tabs(tester), [
        [notes, cartPath],
        [types],
      ]);
      final target = tester.getRect(
        find.byKey(const ValueKey('tab-0-$cartPath')),
      );
      await dragMouse(
        tester,
        tester.getCenter(find.byKey(const ValueKey('tab-1-$types'))),
        Offset(target.left + 6, target.center.dy),
      );
      expect(tabs(tester), [
        [notes, types, cartPath],
      ], reason: 'o grupo vazio fechou');
      await unmount(tester);
    }, variant: macOS);

    testWidgets('um arquivo da árvore solto na borda de cima abre num grupo '
        'novo em cima (ao lado, os grupos empilham); a edição não salva vai '
        'junto da aba', (tester) async {
      await mount(
        tester,
        dirs: {
          '': const [FileEntry(name: 'Cargo.toml', dir: false)],
        },
      );
      await only(tester, [cartPath, types]);
      inject<FilesSession>().keep('7f3c2a', types, (text: 'x', base: '1'));
      await tester.pump();
      final area = body(tester, 0);
      await dragMouse(
        tester,
        tester.getCenter(find.byKey(const ValueKey('tree-Cargo.toml'))),
        Offset(area.center.dx, area.top + 20),
        during: () => expect(
          find.byKey(const ValueKey('drop-zone-before')),
          findsOneWidget,
        ),
      );
      expect(tabs(tester), [
        ['Cargo.toml'],
        [cartPath, types],
      ]);

      // types, não salva, vai para o grupo de cima com o ponto.
      final top = body(tester, 0);
      await dragMouse(
        tester,
        tester.getCenter(find.byKey(const ValueKey('tab-1-$types'))),
        top.center,
      );
      expect(tabs(tester), [
        ['Cargo.toml', types],
        [cartPath],
      ]);
      expect(inject<FilesSession>().buffer('7f3c2a', types)?.text, 'x');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tab-0-$types')),
          matching: find.byKey(const ValueKey('tab-unsaved')),
        ),
        findsOneWidget,
        reason: 'o ponto de não salvo foi junto',
      );
      await unmount(tester);
    }, variant: macOS);
  });
}
