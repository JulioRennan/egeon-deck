import 'package:egeon_deck/features/home/presentation/widgets/bench_preview.dart';
import 'package:egeon_deck/commons/widgets/preview_slot.dart';
import 'package:egeon_deck/commons/widgets/web_preview/web_page.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/domain/entities/message_quote.dart';
import 'package:egeon_deck/core/domain/repository/file_quotes.dart';
import 'package:egeon_deck/core/domain/repository/web_previews.dart';
import 'package:egeon_deck/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/preview/domain/usecase/quote_preview.dart';
import 'package:egeon_deck/features/preview/domain/entities/picked_quote.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_cubit.dart';
import 'package:egeon_deck/features/preview/presentation/cubit/served_file_cubit.dart';
import 'package:egeon_deck/features/preview/presentation/cubit/web_preview_cubit.dart';
import 'package:egeon_deck/features/files/presentation/page/files_scope.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_card_badge.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_workbench.dart';
import 'package:egeon_deck/features/preview/presentation/widgets/web_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:egeon_deck/features/files/domain/errors/files_error.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_files_repository.dart';
import '../../support/fake_web_surface.dart';
import '../../support/files_fixtures.dart';
import '../../support/inject_fakes.dart';
import '../../support/pump.dart';
import '../../support/protocol_fixtures.dart';

const bench = '7f3c2a';

/// A página nativa só existe no macOS (`hasWebSurface`).
final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);
const site = 'http://localhost:5173/carrinho';

/// O quadro do core com o grupo vazio e [changes] no lugar das mudanças.
FilesBoard board({
  List<Map<String, Object?>>? changes,
  Map<String, Object?>? status,
}) {
  final map = contractFilesEvent()..remove('topic');
  if (changes != null) map['changes'] = changes;
  if (status != null) map['status'] = status;
  return FilesBoard.fromMap(map).withLayout(const EditorLayout());
}

/// `front` mudou `src/pages/Banner.tsx` (+[added]) em [at].
Map<String, Object?> frontWrote(int added, String at) => {
  'node': 'front',
  'files': [
    {'path': 'src/pages/Banner.tsx', 'added': added, 'removed': 0, 'at': at},
  ],
};

void main() {
  late FakeFilesRepository repo;
  late List<FakeWebSurface> pages;

  late List<String> createdIds;

  setUp(() {
    repo = FakeFilesRepository(board: board(changes: const []));
    pages = [];
    createdIds = [];
    injectFakes(
      files: repo,
      createWebController: (profile, id) {
        createdIds.add(id);
        final page = FakeWebSurface(profile);
        pages.add(page);
        return page;
      },
    );
  });

  WebPreviewCubit preview({String? opener, String? file}) => WebPreviewCubit(
    workbenchId: bench,
    url: file == null ? site : EditorTab.preview(file),
    script: 'SCRIPT',
    create: inject(),
    watch: inject(),
    serve: inject(),
    file: file,
    opener: opener,
  );

  test('o .html da bancada pede file_serve e carrega a url do servidor; '
      'quem recarrega é o script dele, não as mudanças da bancada', () async {
    const page = 'site/página inicial.html';
    final cubit = preview(file: page);
    await pump();
    final surface = pages.single;
    expect(surface.inspected, ['SCRIPT'], reason: 'o script antes da carga');
    expect(repo.served, [page]);
    expect(surface.loaded, [
      'http://127.0.0.1:43127/site/p%C3%A1gina%20inicial.html',
    ]);

    // Um agente grava e o git da bancada muda: a UI não recarrega.
    repo.push(board(changes: [frontWrote(3, '2026-12-15T10:00:00.000Z')]));
    await pump();
    repo.push(board(changes: const [], status: {'site/app.css': 'M'}));
    await Future<void>.delayed(const Duration(milliseconds: 450));
    expect(surface.reloads, 0);
    await cubit.close();
  });

  test('o core recusa servir: o motivo vai ao console da aba', () async {
    repo.serveError = const FilesRefused('fora da raiz da bancada');
    final cubit = preview(file: '../fora.html');
    await pump();
    expect(pages.single.loaded, isEmpty);
    expect(cubit.state.console.single.text, 'fora da raiz da bancada');
    expect(cubit.state.console.single.level, ConsoleLevel.error);
    await cubit.close();
  });

  test('fora do macOS, a url do file_serve espera, chega ou traz a recusa do '
      'core', () async {
    final ready = ServedFileCubit(
      workbenchId: bench,
      path: 'site/index.html',
      serve: inject(),
      browser: inject(),
    );
    expect(ready.state, isA<ServedWaiting>());
    await pump();
    expect(
      (ready.state as ServedReady).url,
      'http://127.0.0.1:43127/site/index.html',
    );
    await ready.close();

    repo.serveError = const FilesRefused('arquivo não existe');
    final failed = ServedFileCubit(
      workbenchId: bench,
      path: 'site/sumiu.html',
      serve: inject(),
      browser: inject(),
    );
    await pump();
    expect((failed.state as ServedFailed).message, 'arquivo não existe');
    await failed.close();
  });

  test('sem o webProfile (core antigo), a página nasce no perfil próprio da '
      'prévia', () async {
    repo.push(
      FilesBoard.fromMap(
        board(changes: const []).toMap()..remove('web_profile'),
      ),
    );
    final cubit = preview();
    expect(cubit.controller, isNull, reason: 'espera o quadro');
    await pump();
    expect(pages.single.profile, webPreviewProfile);
    expect(createdIds, [webPreviewProfileId]);
    await cubit.close();
  });

  test(
    'a página nasce no webProfile da bancada, com o script antes da carga',
    () async {
      final cubit = preview();
      await pump();
      final page = pages.single;
      expect(page.profile, 'pessoal', reason: 'o perfil logado dos nós web');
      expect(createdIds, ['6F1C2A9E-3B7D-4E21-9C58-0A4B7D2E91F3']);
      expect(cubit.controller, same(page));
      expect(page.inspected, ['SCRIPT']);
      expect(page.loaded, [site]);
      await cubit.close();
      expect(page.disposed, isTrue);
    },
  );

  test(
    'recarrega 300 ms depois de um agente gravar, uma vez por rajada',
    () async {
      final cubit = preview();
      await pump();
      final page = pages.single;
      // Mudar só o layout não é gravação.
      repo.push(
        board(changes: const []).withLayout(const EditorLayout(side: true)),
      );
      await pump();

      repo.push(board(changes: [frontWrote(3, '2026-12-15T10:00:00.000Z')]));
      await pump();
      expect(
        cubit.state.agent,
        'front',
        reason: '"recarrega quando front salva"',
      );
      repo.push(board(changes: [frontWrote(5, '2026-12-15T10:00:01.000Z')]));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(page.reloads, 0, reason: 'ainda na pausa');

      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(page.reloads, 1, reason: 'as duas gravações numa recarga só');
      expect(cubit.state.reloaded?.file, 'src/pages/Banner.tsx');

      // O mesmo quadro de novo (o core reenvia): nada mudou, nada recarrega.
      repo.push(board(changes: [frontWrote(5, '2026-12-15T10:00:01.000Z')]));
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(page.reloads, 1);
      await cubit.close();
    },
  );

  test(
    'o console conta avisos e erros e começa de novo a cada carga',
    () async {
      final cubit = preview();
      await pump();
      final page = pages.single
        ..say({'type': 'console', 'level': 'warn', 'text': 'key ausente'})
        ..say({'type': 'console', 'level': 'error', 'text': 'x is undefined'})
        ..say({'type': 'console', 'level': 'warn', 'text': 'de novo'});
      await pump();
      expect((cubit.state.warnings, cubit.state.errors), (2, 1));
      await cubit.reload();
      expect(cubit.state.console, isEmpty);
      expect(page.reloads, 1);
      await cubit.close();
    },
  );

  test(
    'escolher elemento: a mensagem da página vira a citação do core',
    () async {
      final cubit = preview(opener: 'front');
      await pump();
      final page = pages.single;
      await cubit.togglePick();
      expect(cubit.state, isA<WebPicking>());
      expect(page.evaluated.last, contains('pick(true)'));

      final fixture = [
        for (final q
            in loadProtocolFixture(
                  'commands',
                )['chat_send_quotes_comentario']!['quotes']!
                as List<Object?>)
          MessageQuote.fromMap(q! as Map<String, Object?>),
      ];
      MessageQuote uncommented(MessageQuote q) => MessageQuote(
        path: q.path,
        from: q.from,
        to: q.to,
        label: q.label,
        snippet: q.snippet,
        language: q.language,
      );

      // Sem arquivo de origem: o seletor e o HTML.
      page.say({
        'type': 'pick',
        'tag': 'button',
        'label': 'button.pagar',
        'selector': 'button.pagar',
        'html': '<button class="pagar">Pagar</button>',
      });
      await pump();
      final loose = (cubit.state as WebPicked).element;
      expect(loose.title, 'button.pagar');
      expect(loose.quote, uncommented(fixture[1]));

      // Com o _debugSource do React: o caminho absoluto vira o da bancada.
      page.say({
        'type': 'pick',
        'tag': 'button',
        'label': 'button.pagar',
        'selector': 'main > button.pagar',
        'html': '<button class="pagar">',
        'file': '/Users/x/loja/deck/src/checkout/Pay.tsx',
        'line': 12,
      });
      await pump();
      final sourced = (cubit.state as WebPicked).element;
      expect(sourced.title, 'button.pagar · Pay.tsx:12');
      expect(sourced.quote, fixture[2]);

      // Citar no composer: o chip espera o composer da bancada.
      inject<QuotePreview>(bench).cite(sourced.quote);
      expect(inject<FileQuotes>().of(bench).single.chip, 'Pay.tsx:12');

      await cubit.cancelPick();
      expect(cubit.state, isA<WebBrowsing>());
      expect(page.evaluated.last, contains('pick(false)'));
      await cubit.close();
    },
  );

  test('o endereço digitado: sem esquema, local vira http e o resto https; '
      'texto solto não vai', () {
    expect(normalizeUrl('localhost:5173'), 'http://localhost:5173');
    expect(normalizeUrl('127.0.0.1:8080/x'), 'http://127.0.0.1:8080/x');
    expect(normalizeUrl('192.168.0.12:3000'), 'http://192.168.0.12:3000');
    expect(normalizeUrl('loja.local'), 'http://loja.local');
    expect(
      normalizeUrl('claude.ai/public/artifacts/9c1e'),
      'https://claude.ai/public/artifacts/9c1e',
    );
    expect(
      normalizeUrl('www.figma.com/design/AbC/Loja?node-id=1-2'),
      'https://www.figma.com/design/AbC/Loja?node-id=1-2',
    );
    expect(normalizeUrl('http://claude.ai'), 'http://claude.ai');
    expect(normalizeUrl(' https://egeon.dev/x '), 'https://egeon.dev/x');
    expect(normalizeUrl('quanto custa'), isNull);
    expect(normalizeUrl('file:///etc/hosts'), isNull);
    expect(isLocalUrl('http://127.0.0.1:8080/'), isTrue);
    expect(isLocalUrl('https://egeon.dev'), isFalse);
  });

  test('quem abriu vai no openedBy do layout, e sai com a aba', () async {
    final files = inject<FilesCubit>(bench);
    await pump();
    inject<WebPreviews>().ask(bench, site, opener: 'front');
    await pump();
    expect(files.openerOf(site), 'front');
    expect(repo.layouts.last.toMap()['opened_by'], {site: 'front'});
    files.closeTab(files.layout.focused, site);
    await pump();
    expect(files.openerOf(site), isNull);
    expect(repo.layouts.last.toMap().containsKey('opened_by'), isFalse);

    // O layout do core (fixture files), com o nó que abriu cada aba: a web
    // do editor (decisão 98) e as da janela de prévia que os agentes abriram
    // com `egeon preview` (decisões 100 e 101).
    const checkout = 'http://localhost:5173/checkout';
    const plano = 'preview:docs/plano.md';
    const vite = 'http://localhost:4173/';
    final layout = FilesBoard.fromMap(contractFilesEvent()).layout;
    expect(layout.openerOf(checkout), 'claude');
    expect(layout.openerOf(plano), 'revisor');
    expect(layout.toMap()['opened_by'], {
      checkout: 'claude',
      plano: 'revisor',
      vite: 'claude',
    });
    expect(layout.replacing(checkout, 'http://localhost:3000/').openedBy, {
      'http://localhost:3000/': 'claude',
      plano: 'revisor',
      vite: 'claude',
    });
    await files.close();
  });

  test(
    '.md e .html abrem na prévia, ⌥ no texto, e ⌘⇧V troca no lugar',
    () async {
      final files = inject<FilesCubit>(bench);
      await pump();
      files
        ..openFile('docs/frete.md')
        ..openFile('site/index.htm')
        ..openFile('src/app.ts')
        ..openFile('README.md', text: true);
      await pump();
      expect(files.layout.focusedGroup.tabs, [
        'preview:docs/frete.md',
        'preview:site/index.htm',
        'src/app.ts',
        'README.md',
      ]);

      files.activate(0, 'preview:site/index.htm');
      expect(files.togglePreview(), isTrue);
      await pump();
      expect(files.layout.focusedGroup.tabs[1], 'site/index.htm');
      expect(files.layout.activePath, 'site/index.htm');
      expect(files.togglePreview(), isTrue);
      await pump();
      expect(files.layout.focusedGroup.tabs[1], 'preview:site/index.htm');

      // O texto e a prévia já abertos no grupo: fica uma aba só.
      files
        ..openFile('docs/frete.md', text: true)
        ..activate(0, 'preview:docs/frete.md');
      expect(files.togglePreview(), isTrue);
      await pump();
      expect(files.layout.focusedGroup.tabs, [
        'docs/frete.md',
        'preview:site/index.htm',
        'src/app.ts',
        'README.md',
      ]);
      files.activate(0, 'src/app.ts');
      expect(files.togglePreview(), isFalse);
      await files.close();
    },
  );

  group('tela', () {
    Future<void> mount(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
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
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }

    testWidgets('⌥-clique no chat abre a aba; a largura troca a moldura', (
      tester,
    ) async {
      await mount(tester);
      inject<WebPreviews>().ask(bench, site, opener: 'front');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final files = tester
          .element(find.byType(FilesWorkbench))
          .read<FilesCubit>();
      expect(files.layout.activePath, site);
      expect(find.byType(WebPreview), findsOneWidget);
      expect(find.text('localhost:5173/carrinho'), findsWidgets);
      expect(
        find.textContaining('recarrega quando front salva'),
        findsOneWidget,
      );
      expect(pages.single.loaded, [site]);
      await tester.pump(); // a página nasce com o quadro (o perfil)

      double frame() =>
          tester.getSize(find.byKey(const ValueKey('web-frame'))).width;
      expect(frame(), greaterThan(800));
      await tester.tap(find.byKey(const ValueKey('web-width-phone')));
      await tester.pump();
      expect(frame(), 390);
      await tester.tap(find.byKey(const ValueKey('web-width-tablet')));
      await tester.pump();
      expect(frame(), 768);

      pages.single.say({
        'type': 'pick',
        'label': 'div.free-shipping',
        'selector': 'div.free-shipping',
        'html': '<div class="free-shipping">',
        'file': 'src/pages/Banner.tsx',
        'line': 12,
      });
      await tester.pump();
      expect(find.text('div.free-shipping · Banner.tsx:12'), findsOneWidget);
      expect(find.text('Mandar para front'), findsOneWidget);
      expect(find.text('Abrir Banner.tsx'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('web-cite')));
      await tester.pump();
      expect(inject<FileQuotes>().of(bench).single.chip, 'Banner.tsx:12');
      expect(find.byKey(const ValueKey('web-picked')), findsNothing);

      pages.single.say({'type': 'console', 'level': 'warn', 'text': 'opa'});
      await tester.pump();
      expect(find.text('1 aviso'), findsOneWidget);
      expect(find.text('0 erros'), findsOneWidget);
      await unmount(tester);
    }, variant: macOS);

    testWidgets('colar um endereço da web (claude.ai, figma.com) no campo '
        'abre na prévia, em https', (tester) async {
      await mount(tester);
      inject<WebPreviews>().ask(bench, site);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final field = find.descendant(
        of: find.byKey(const ValueKey('web-address')),
        matching: find.byType(EditableText),
      );
      await tester.tap(field);
      await tester.pump();
      await tester.enterText(field, 'claude.ai/public/artifacts/9c1e');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      const artifact = 'https://claude.ai/public/artifacts/9c1e';
      final files = tester
          .element(find.byType(FilesWorkbench))
          .read<FilesCubit>();
      expect(
        files.layout.activePath,
        artifact,
        reason: 'a aba vira o endereço',
      );
      expect(pages.last.loaded.last, artifact);
      expect(find.text('claude.ai/public/artifacts/9c1e'), findsWidgets);
      await unmount(tester);
    }, variant: macOS);

    testWidgets(
      'o card de quem abriu mostra "localhost:5173 aberto à direita"',
      (tester) async {
        await mount(tester);
        inject<WebPreviews>().ask(bench, site, opener: 'front');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final files = tester
            .element(find.byType(FilesWorkbench))
            .read<FilesCubit>();
        await tester.pumpWidget(
          egHost(
            size: const Size(1600, 900),
            BlocProvider.value(
              value: files,
              child: const Column(
                children: [
                  FilesCardBadge(nodeId: 'front'),
                  FilesCardBadge(nodeId: 'claude'),
                ],
              ),
            ),
          ),
        );
        expect(find.text('localhost:5173 aberto à direita'), findsOneWidget);
        await unmount(tester);
      },
    );

    testWidgets('fora do macOS a aba diz que não há prévia e leva ao '
        'navegador', (tester) async {
      await mount(tester);
      inject<WebPreviews>().ask(bench, site, opener: 'front');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(WebPreview), findsNothing);
      expect(find.text('A prévia web ainda é só do macOS'), findsOneWidget);
      expect(pages, isEmpty, reason: 'nenhuma página nativa nasce');
      await tester.tap(find.byKey(const ValueKey('web-open-browser')));
      await tester.pump();
      expect(repo.browsed, [site]);
      await unmount(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets(
      'a prévia do .html mostra o caminho, sem editar, e carrega a url do '
      'servidor da bancada; fora do macOS, o navegador abre a mesma url',
      (tester) async {
        await mount(tester);
        tester
            .element(find.byType(FilesWorkbench))
            .read<FilesCubit>()
            .openFile('site/index.html');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        switch (defaultTargetPlatform) {
          case TargetPlatform.macOS:
            expect(repo.served, ['site/index.html']);
            expect(pages.single.loaded, [
              'http://127.0.0.1:43127/site/index.html',
            ]);
            expect(find.text('site/index.html'), findsWidgets);
            expect(
              find.textContaining('recarrega quando a bancada muda'),
              findsOneWidget,
            );
          case _:
            expect(pages, isEmpty);
            expect(find.text('site/index.html'), findsWidgets);
            await tester.pump(); // a url do file_serve chega
            await tester.tap(find.byKey(const ValueKey('web-open-browser')));
            await tester.pump();
            expect(repo.browsed, ['http://127.0.0.1:43127/site/index.html']);
        }
        await unmount(tester);
      },
      variant: TargetPlatformVariant(const {
        TargetPlatform.macOS,
        TargetPlatform.linux,
      }),
    );
  });
}
