import 'package:egeon_deck/commons/widgets/preview_slot.dart';
import 'package:egeon_deck/commons/widgets/web_preview/web_unavailable.dart';
import 'package:egeon_deck/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/presentation/cubit/files_cubit.dart';
import 'package:egeon_deck/features/files/presentation/page/files_scope.dart';
import 'package:egeon_deck/features/preview/presentation/cubit/preview_review_cubit.dart';
import 'package:egeon_deck/features/home/presentation/widgets/bench_preview.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_card_badge.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_workbench.dart';
import 'package:egeon_deck/features/preview/presentation/widgets/markdown_preview.dart';
import 'package:egeon_deck/features/preview/presentation/widgets/preview_window.dart';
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

const plano = 'docs/plano.md';
const planoTab = 'preview:docs/plano.md';
const vite = 'http://localhost:4173/';

const planoText = '''# Plano do frete

O frete grátis vale acima de R\$ 299.

## Prazo

Entrega em até 5 dias úteis.
''';

FileDocument planoDoc(String text) => FileDocument.fromMap({
  ...contractFileEvent(text: text)..remove('topic'),
  'path': plano,
  'language': 'markdown',
  'syntax': null,
});

/// O quadro da fixture: o agente abriu a janela de prévia (decisão 101) com
/// o plano e o servidor de dev; o editor guardado tem os grupos dele.
FilesBoard board() => FilesBoard.fromMap(contractFilesEvent()..remove('topic'));

Future<FakeFilesRepository> mount(
  WidgetTester tester, {
  FilesBoard? from,
}) async {
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeFilesRepository(
    board: from ?? board(),
    files: {plano: planoDoc(planoText)},
  );
  injectFakes(files: repo);
  await tester.pumpWidget(
    egHost(
      size: const Size(1600, 900),
      PreviewSlot(
        builder: benchPreviewView,
        child: FilesScope(
          workbenchId: '7f3c2a',
          child: Focus(
            autofocus: true,
            child: BenchPreview(
              child: Column(
                children: [
                  const FilesCardBadge(nodeId: 'revisor'),
                  const FilesCardBadge(nodeId: 'claude'),
                  Builder(
                    builder: (context) =>
                        Text('pane ${context.watch<FilesCubit>().layout.pane}'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump();
  return repo;
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

/// ⌘⇧E: o atalho de "Arquivos ao lado".
Future<void> side(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

FilesCubit filesOf(WidgetTester tester) =>
    tester.element(find.byType(BenchPreview)).read<FilesCubit>();

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('o egeon preview mostra só a janela: as abas dela e a prévia, '
      'sem trilho, árvore, busca nem grupos do editor', (tester) async {
    await mount(tester);
    expect(find.byType(PreviewWindow), findsOneWidget);
    expect(find.byType(FilesWorkbench), findsNothing);
    expect(find.byKey(const ValueKey('files-rail-changes')), findsNothing);
    expect(find.byKey(const ValueKey('group-0')), findsNothing);
    expect(find.byKey(const ValueKey('window-tab-$planoTab')), findsOneWidget);
    expect(find.byKey(const ValueKey('window-tab-$vite')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('window-tab-$planoTab')),
        matching: find.text('plano.md'),
      ),
      findsOneWidget,
      reason: 'o nome da aba',
    );
    expect(
      find.text('O frete grátis vale acima de R\$ 299.', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(PreviewWindow),
        matching: find.byType(MarkdownPreview),
      ),
      findsOneWidget,
      reason: 'a mesma prévia do editor, com comentários e revisão',
    );
    expect(find.byKey(const ValueKey('window-comment')), findsNothing);
    expectHandOnEveryClickable(tester);

    // A outra aba: a web, aqui sem página nativa.
    await tap(tester, find.byKey(const ValueKey('window-tab-$vite')));
    expect(filesOf(tester).layout.preview.active, vite);
    expect(find.byType(WebUnavailable), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a janela tem a revisão da prévia: a seleção de três blocos '
      'vira um comentário só (um selo, no fim), o clique no meio o reabre, a '
      'lixeira o apaga e a barra envia', (tester) async {
    final repo = await mount(tester);
    final box = find.byKey(const ValueKey('comment-field'));
    final window = find.byType(PreviewWindow);
    Offset start(String text) =>
        tester.getTopLeft(find.text(text, findRichText: true)) +
        const Offset(2, 8);
    Offset end(String text) =>
        tester.getBottomRight(find.text(text, findRichText: true)) -
        const Offset(2, 8);
    Future<void> dragFrom(Offset from, Offset to) async {
      final mouse = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      for (var i = 1; i <= 8; i++) {
        await mouse.moveTo(Offset.lerp(from, to, i / 8)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await mouse.up();
      await tester.pump();
      await tester.pump();
    }

    Future<void> comment(String text) async {
      await tester.enterText(box, text);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
    }

    // Do parágrafo ao último, passando pelo título "Prazo": três blocos.
    await dragFrom(
      start('O frete grátis vale acima de R\$ 299.'),
      end('Entrega em até 5 dias úteis.'),
    );
    expect(box, findsOneWidget, reason: 'soltar abre a caixa na janela');
    await comment('três blocos');
    final review = tester
        .element(
          find.descendant(of: window, matching: find.byType(MarkdownPreview)),
        )
        .read<PreviewReviewCubit>();
    expect(review.state.pending, hasLength(1));
    final selos = find.byKey(const ValueKey('marker-count'));
    expect(selos, findsOneWidget, reason: 'um comentário, um selo');
    expect(
      (tester.getCenter(selos).dy -
              tester
                  .getCenter(
                    find.text(
                      'O frete grátis vale acima de R\$ 299.',
                      findRichText: true,
                    ),
                  )
                  .dy)
          .abs(),
      lessThan(14),
      reason: 'o selo no primeiro bloco, onde a marcação começa',
    );
    expect(find.byKey(const ValueKey('rail-0')), findsNWidgets(3));
    expect(find.byKey(const ValueKey('review-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('review-send')), findsOneWidget);
    expect(find.byKey(const ValueKey('review-discard')), findsOneWidget);
    expectHandOnEveryClickable(tester);

    // O clique no meio (o título), com o mouse tremendo 3 px, reabre.
    final at = tester.getCenter(find.text('Prazo', findRichText: true).first);
    final mouse = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 30));
    await mouse.moveTo(at + const Offset(3, 1));
    await mouse.up();
    await tester.pump();
    await tester.pump();
    expect(box, findsOneWidget);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(of: box, matching: find.byType(EditableText)),
          )
          .controller
          .text,
      'três blocos',
    );
    await tap(tester, find.byKey(const ValueKey('comment-delete')));
    expect(review.state.pending, isEmpty, reason: 'a lixeira apaga');
    expect(find.byKey(const ValueKey('review-bar')), findsNothing);

    // De novo, e a barra envia ao agente.
    await dragFrom(
      start('O frete grátis vale acima de R\$ 299.'),
      end('O frete grátis vale acima de R\$ 299.'),
    );
    await comment('e no Sul?');
    await tap(tester, find.byKey(const ValueKey('review-send')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(repo.reviews, hasLength(1));
    expect(review.state.pending, isEmpty);
    await unmount(tester);
  });

  testWidgets('o markdown da janela segue a escrita do agente: o trecho novo '
      'chega com o destaque', (tester) async {
    final repo = await mount(tester);
    repo.pushFile(
      planoDoc('$planoText\n## Devolução\n\nSete dias para devolver.\n'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final glow = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find
                .ancestor(
                  of: find.text('Sete dias para devolver.', findRichText: true),
                  matching: find.byType(Opacity),
                )
                .first,
            matching: find.byKey(const ValueKey('preview-arrival')),
          )
          .first,
    );
    expect((glow.decoration as BoxDecoration).color!.a, greaterThan(0));
    await tester.pump(const Duration(seconds: 2));
    await unmount(tester);
  });

  testWidgets('a prévia é do agente: nada nela leva ao editor', (tester) async {
    await mount(tester);
    expect(find.byKey(const ValueKey('window-open-editor')), findsNothing);
    expect(find.byKey(const ValueKey('preview-source')), findsNothing);
    await unmount(tester);
  });

  testWidgets(
    '⌘⇧E abre e fecha o painel Arquivos sem tocar na prévia',
    (tester) async {
      await mount(tester);
      expect(find.text('plano.md aberto à direita'), findsOneWidget);
      expect(find.text('localhost:4173 aberto à direita'), findsOneWidget);
      final before = filesOf(tester).layout.side;

      await side(tester);
      expect(filesOf(tester).layout.side, !before);
      expect(filesOf(tester).layout.pane, SidePane.preview);
      expect(find.byType(PreviewWindow), findsOneWidget);
      await side(tester);
      expect(filesOf(tester).layout.side, before);
      expect(find.byType(PreviewWindow), findsOneWidget);

      await unmount(tester);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('fechar o painel Arquivos não fecha a prévia', (tester) async {
    final repo = await mount(tester);
    filesOf(tester).setSide(false);
    await tester.pump();
    expect(repo.layouts.last.side, isFalse);
    expect(repo.layouts.last.showsPreview, isTrue);
    expect(find.byType(PreviewWindow), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('com o editor à vista, o card de quem só abriu a prévia leva à '
      'aba dele na janela', (tester) async {
    final fixture = board();
    await mount(
      tester,
      from: fixture.withLayout(
        EditorLayout.fromMap({
          ...fixture.layout.toMap(),
          'pane': 'editor',
          'groups': [
            {
              'tabs': ['package.json'],
              'active': 'package.json',
            },
          ],
        }),
      ),
    );
    expect(find.byType(PreviewWindow), findsNothing);
    expect(find.text('plano.md aberto à direita'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('card-file-revisor')));
    final layout = filesOf(tester).layout;
    expect(layout.showsPreview, isTrue);
    expect(layout.preview.active, planoTab);
    expect(find.byType(PreviewWindow), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('fechar uma aba a tira da janela; a última fecha a janela', (
    tester,
  ) async {
    final repo = await mount(tester);
    Finder close(String tab) => find.descendant(
      of: find.byKey(ValueKey('window-tab-$tab')),
      matching: find.bySemanticsLabel('Fechar'),
    );
    await tap(tester, close(planoTab));
    var layout = filesOf(tester).layout;
    expect(layout.preview.tabs, [vite]);
    expect(layout.preview.active, vite);
    expect(layout.showsPreview, isTrue);

    final side = layout.side;
    await tap(tester, close(vite));
    layout = filesOf(tester).layout;
    expect(layout.side, side, reason: 'o painel Arquivos fica como estava');
    expect(layout.pane, SidePane.editor);
    expect(layout.preview.tabs, isEmpty);
    expect(find.byType(PreviewWindow), findsNothing);
    expect(find.byKey(const ValueKey('preview-divider')), findsNothing);
    expect(repo.layouts.last.showsPreview, isFalse);
    await unmount(tester);
  });

  testWidgets('a prévia aberta pela pessoa no editor continua aba do editor', (
    tester,
  ) async {
    final fixture = board();
    await mount(
      tester,
      from: fixture.withLayout(
        EditorLayout(side: true, sideWidth: fixture.layout.sideWidth),
      ),
    );
    filesOf(tester).openPreview(plano);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final layout = filesOf(tester).layout;
    expect(layout.activePath, planoTab);
    expect(layout.preview.tabs, isEmpty);
    expect(layout.pane, SidePane.editor);
    expect(find.byType(PreviewWindow), findsNothing);
    await unmount(tester);
  });
}
