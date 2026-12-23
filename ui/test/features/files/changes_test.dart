import 'package:egeon_deck/commons/widgets/eg/diff_view.dart';
import 'package:egeon_deck/features/files/domain/entities/change_set.dart';
import 'package:egeon_deck/features/files/domain/entities/file_queries.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/domain/errors/files_error.dart';
import 'package:egeon_deck/features/files/presentation/page/files_scope.dart';
import 'package:egeon_deck/features/files/presentation/widgets/change_rows.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_actions.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_workbench.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_files_repository.dart';
import '../../support/files_fixtures.dart';
import '../../support/inject_fakes.dart';
import '../../support/protocol_fixtures.dart';

final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

Map<String, Object?> reply(String name) => loadProtocolFixture('replies')[name]!
  ..remove('re')
  ..remove('ok');

ChangedPath long(String path, {int lines = 60}) => ChangedPath(
  path: path,
  mark: GitMark.added,
  added: lines,
  hunks: [
    DiffHunk(
      old: 0,
      now: 1,
      lines: [for (var i = 1; i <= lines; i++) '+$path linha $i'],
    ),
  ],
);

FakeFilesRepository repository() {
  final board = FilesBoard.fromMap(contractFilesEvent()..remove('topic'));
  return FakeFilesRepository(
      board: FilesBoard.fromMap({
        ...board.toMap(),
        'status': {'.omc/': 'A', 'README.md': 'M', 'velho.ts': 'D'},
      }),
      dirs: {
        '': const [FileEntry(name: '.omc', dir: true)],
        '.omc': const [
          FileEntry(name: 'estado.json', dir: false),
          FileEntry(name: 'logs', dir: true),
        ],
        '.omc/logs': const [FileEntry(name: 'a.log', dir: false)],
      },
    )
    ..commitLog = CommitLog.fromMap(reply('files_commits'))
    ..turnLog = TurnLog.fromMap(reply('files_turns'))
    ..changed = [
      for (final f in reply('files_changes')['files']! as List<Object?>)
        ChangedPath.fromMap(f! as Map<String, Object?>),
    ];
}

Future<void> mount(
  WidgetTester tester,
  FakeFilesRepository repo, {
  bool full = true,
  ValueChanged<String>? onTalkTo,
}) async {
  tester.view.physicalSize = const Size(1400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  injectFakes(files: repo);
  await tester.pumpWidget(
    egHost(
      size: const Size(1400, 800),
      FilesScope(
        workbenchId: '7f3c2a',
        full: full,
        child: Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: full ? 1400 : 560,
            child: FilesActions(
              onTalkTo: onTalkTo,
              child: FilesWorkbench(full: full),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 4));
}

void main() {
  test('o contrato do core vai e volta igual', () {
    expect(
      CommitLog.fromMap(reply('files_commits')).toMap(),
      reply('files_commits'),
    );
    expect(TurnLog.fromMap(reply('files_turns')).toMap(), reply('files_turns'));
    expect([
      for (final f in reply('files_changes')['files']! as List<Object?>)
        ChangedPath.fromMap(f! as Map<String, Object?>).toMap(),
    ], reply('files_changes')['files']);
    final commands = loadProtocolFixture('commands');
    expect(
      const TurnsRange('1798000000000-claude', '1798000600000-codex').toMap(),
      commands['files_changes']!['range'],
    );
    expect(
      const CommitRange('4bc93e9e').toMap(),
      commands['files_changes_commit']!['range'],
    );
  });

  test('a remoção fica ao lado da adição, com a numeração de cada lado', () {
    final rows = changeRows(const [
      DiffHunk(
        old: 10,
        now: 12,
        about: 'fn main()',
        lines: [' a', '-b', '-c', '+[+d]', ' e', '+f', '-g'],
      ),
    ]);
    expect(rows.first.fold, '… fn main()');
    String side(DiffCell? c) => c == null ? '·' : '${c.n}${c.text}';
    expect(
      [for (final r in rows.skip(1)) '${side(r.left)}|${side(r.right)}'],
      ['10a|12a', '11b|13[+d]', '12c|·', '13e|14e', '·|15f', '14g|·'],
    );
  });

  test(
    'no unificado as remoções do bloco vêm antes, e o texto volta igual',
    () {
      const lines = [' a', '-b', '-c', '+d', '+e', ' f'];
      const hunks = [DiffHunk(old: 1, now: 1, lines: lines)];
      for (final mode in DiffMode.values) {
        final (:text, :from, :to) = diffText(changeRows(hunks, mode: mode));
        expect(text.split('\n'), lines, reason: '$mode');
        expect((from, to), (1, 4));
      }
      final gone = diffText(
        changeRows(hunks, mode: DiffMode.unified).sublist(1, 3),
      );
      expect(gone, (text: '-b\n-c', from: 2, to: 3), reason: 'as de antes');
    },
  );

  test('o pedido se acha de novo num diff que andou', () {
    List<DiffRow> rows(int at) => changeRows([
      DiffHunk(old: at, now: at, lines: const [' const a = 1;', '-b', '+d']),
    ], mode: DiffMode.unified);
    final before = rows(1);
    final span = spanOf('a.ts', before);
    expect(rowsOf(before, span), (first: 0, last: 2));
    // Dez linhas entraram antes: a dobra vem primeiro, e a marca vai junto.
    expect(rowsOf(rows(11), span), (first: 1, last: 3));
    expect(rowsOf(const [], span), isNull);
  });

  testWidgets('soltar a seleção no diff abre a caixa; o pedido fica marcado '
      'até o agente terminar', (tester) async {
    final repo = repository();
    final talked = <String>[];
    await mount(tester, repo, onTalkTo: talked.add);
    await tap(tester, 'files-rail-turns');
    await tap(tester, 'turn-1798000000000-claude');
    final field = find.byKey(const ValueKey('comment-field'));
    Offset at(String text) =>
        tester.getCenter(find.text(text, findRichText: true));

    final mouse = await tester.startGesture(
      at('return a;'),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveTo(at('const b = 2;'));
    await tester.pump();
    expect(field, findsNothing, reason: 'só depois de soltar');
    await mouse.up();
    await tester.pump();
    expect(find.text('para claude', findRichText: true), findsOneWidget);
    await tester.enterText(find.byType(EditableText).last, 'usa o frete');

    // Shift-clique estende, sem perder o que se escreveu.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tapAt(at('const a = 1;'), kind: PointerDeviceKind.mouse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(find.text('usa o frete'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('comment-send-now')));
    await tester.pump();
    await tester.pump();
    expect(field, findsNothing);
    final sent = repo.reviews.single;
    expect((sent.to, repo.privateReviews), ('claude', 1));
    final quote = sent.quotes.single;
    expect(quote.comment, 'usa o frete');
    expect(
      quote.snippet,
      '# src/checkout/cart.ts (linha 12), turno de claude\n'
      ' const a = 1;\n-return a;',
    );

    Finder note(String name) => find.byKey(ValueKey('note-$name'));
    expect(note('sent'), findsOneWidget);
    repo.agentStates.add(('claude', 'working'));
    await tester.pump();
    expect(find.text('claude resolvendo…', findRichText: true), findsOneWidget);
    await tester.tap(note('working'));
    expect(talked, ['claude']);
    repo.agentStates.add(('claude', 'asking'));
    await tester.pump();
    expect(note('needsYou'), findsOneWidget);
    // Para e volta: era outra coisa na fila dele.
    repo.agentStates
      ..add(('claude', 'waiting'))
      ..add(('claude', 'working'));
    await tester.pump(const Duration(seconds: 5));
    expect(note('working'), findsOneWidget);
    repo.agentStates.add(('claude', 'waiting'));
    await tester.pump(const Duration(seconds: 5));
    expect(note('done'), findsOneWidget);
    expect(repo.agentStates.hasListener, isFalse, reason: 'solta o agente');
    await tester.tap(find.byKey(const ValueKey('note-dismiss')));
    await tester.pump();
    expect(note('done'), findsNothing);
    await unmount(tester);
  }, variant: macOS);

  testWidgets('dois comentários no diff saem numa revisão só; Esc fecha a '
      'caixa antes do diff', (tester) async {
    final repo = repository();
    await mount(tester, repo);
    await tap(tester, 'files-rail-turns');
    await tap(tester, 'turn-1798000000000-claude');
    Future<void> comment(String line, String text) async {
      final mouse = await tester.startGesture(
        tester.getCenter(find.text(line, findRichText: true)),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(const Offset(60, 0));
      await mouse.up();
      await tester.pump();
      if (text.isEmpty) return;
      await tester.enterText(find.byType(EditableText).last, text);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('comment-add')));
      await tester.pump();
    }

    await comment('return a;', 'por que saiu?');
    await comment('return a + b;', 'e o frete?');
    expect(find.byKey(const ValueKey('note-pending-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('note-pending-2')), findsOneWidget);
    await comment('const b = 2;', '');
    expect(find.byKey(const ValueKey('comment-field')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('comment-field')), findsNothing);
    expect(find.byKey(const ValueKey('changes-view')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('review-send')));
    await tester.pump();
    await tester.pump();
    expect(
      [for (final q in repo.reviews.single.quotes) q.comment],
      ['por que saiu?', 'e o frete?'],
    );
    expect(find.byKey(const ValueKey('note-sent')), findsNWidgets(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const ValueKey('changes-view')), findsNothing);
    await unmount(tester);
  }, variant: macOS);

  testWidgets('a pasta nova abre no lugar e o arquivo dela mostra o diff', (
    tester,
  ) async {
    final repo = repository();
    await mount(tester, repo);
    await tap(tester, 'files-rail-changes');
    expect(
      find.byKey(const ValueKey('pending-.omc/estado.json')),
      findsNothing,
    );
    await tap(tester, 'pending-.omc/');
    await tap(tester, 'pending-.omc/logs/');
    expect(
      find.byKey(const ValueKey('pending-.omc/logs/a.log')),
      findsOneWidget,
    );
    repo.changed = [
      long('.omc/estado.json'),
      long('.omc/logs/a.log'),
      long('z.txt'),
    ];
    await tap(tester, 'pending-.omc/logs/a.log');
    expect(repo.ranges.last, {'kind': 'pending'});
    expect(
      find.text('.omc/logs/a.log linha 1', findRichText: true),
      findsOneWidget,
      reason: 'a lista começa no arquivo pedido',
    );
    expect(
      find.text('.omc/estado.json linha 1', findRichText: true),
      findsNothing,
    );
    await tap(tester, 'changed-.omc/estado.json');
    expect(
      find.text('.omc/estado.json linha 1', findRichText: true),
      findsOneWidget,
    );
    await unmount(tester);
  }, variant: macOS);

  testWidgets('commits e branch abrem o diff; Esc e abrir arquivo voltam', (
    tester,
  ) async {
    final repo = repository();
    await mount(tester, repo);
    await tap(tester, 'files-rail-changes');
    await tap(tester, 'commit-4bc93e9e');
    expect(repo.ranges.last, {'kind': 'commit', 'sha': '4bc93e9e'});
    expect(find.text('return a;', findRichText: true), findsOneWidget);
    expect(find.text('Arquivo binário.'), findsOneWidget);
    await tester.tap(find.text('Lado a lado'));
    await tester.pump();
    expect(find.text('const a = 1;', findRichText: true), findsNWidgets(2));
    await tap(tester, 'change-seen-src/checkout/cart.ts');
    expect(find.text('return a;', findRichText: true), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const ValueKey('changes-view')), findsNothing);

    await tap(tester, 'changes-branch');
    expect(repo.ranges.last, {'kind': 'branch'});
    await tap(tester, 'change-open-src/checkout/cart.ts');
    expect(find.byKey(const ValueKey('changes-view')), findsNothing);
    expect(
      find.byKey(const ValueKey('tab-0-src/checkout/cart.ts')),
      findsOneWidget,
    );
    await unmount(tester);
  }, variant: macOS);

  testWidgets('os turnos: só este, até aqui, e o vizinho', (tester) async {
    final repo = repository();
    await mount(tester, repo);
    await tap(tester, 'files-rail-turns');
    expect(find.text('põe o frete no carrinho'), findsOneWidget);
    expect(find.text('trabalhando…'), findsOneWidget);
    await tap(tester, 'turn-1798000600000-codex');
    expect(repo.ranges.last, {
      'kind': 'turns',
      'from': '1798000600000-codex',
      'to': '1798000600000-codex',
    });
    expect(find.byKey(const ValueKey('changes-together')), findsOneWidget);
    final asked = repo.ranges.length;
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(repo.ranges.length, asked + 1, reason: 'em curso, relê');
    await tester.tap(find.text('Até aqui'));
    await tester.pump();
    expect(repo.ranges.last['from'], '1798000000000-claude');
    await tap(tester, 'changes-older');
    expect(repo.ranges.last['to'], '1798000000000-claude');
    await unmount(tester);
  }, variant: macOS);

  testWidgets('vazio, fora do git e recusa dizem o porquê', (tester) async {
    final repo = repository()
      ..commitLog = const CommitLog(repo: false)
      ..turnLog = const TurnLog();
    await mount(tester, repo);
    await tap(tester, 'files-rail-changes');
    expect(find.textContaining('não está num repositório git'), findsOneWidget);
    await tap(tester, 'files-rail-turns');
    expect(find.textContaining('a partir do próximo prompt'), findsOneWidget);
    repo
      ..commitLog = const CommitLog()
      ..refuseChanges = const FilesRefused('esse commit não existe mais');
    await tap(tester, 'files-rail-changes');
    await tap(tester, 'changes-pending');
    expect(find.text('esse commit não existe mais'), findsOneWidget);
    await unmount(tester);
  }, variant: macOS);

  testWidgets('cabe no painel estreito ao lado do canvas', (tester) async {
    final repo = repository();
    await mount(tester, repo, full: false);
    await tap(tester, 'files-rail-turns');
    await tap(tester, 'turn-1798000000000-claude');
    expect(find.byKey(const ValueKey('changes-view')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  }, variant: macOS);
}
