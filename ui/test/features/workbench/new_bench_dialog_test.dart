import 'dart:async';

import 'package:egeon_deck/commons/widgets/eg/button.dart';
import 'package:egeon_deck/commons/widgets/eg/select.dart';
import 'package:egeon_deck/commons/widgets/eg/step_dialog.dart';
import 'package:egeon_deck/commons/widgets/eg/toggle.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:egeon_client/features/workbench/domain/entities/new_bench.dart';
import 'package:egeon_client/features/workbench/domain/entities/project_choice.dart';
import 'package:egeon_deck/features/workbench/presentation/widgets/new_bench_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_workbench_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/inject_fakes.dart';
import '../../support/overlay_host.dart';

const _groups = [
  ProjectGroup(
    workspaceId: 'w1',
    workspaceName: 'Duck',
    projects: [
      ProjectChoice(id: 'p1', name: 'egeon', path: '~/code/egeon'),
      ProjectChoice(id: 'm1', name: 'Nexus', path: '/links', isMulti: true),
    ],
  ),
];

const _simple = NewBenchInfo(
  suggestedBranch: 'nova-bancada-21dez',
  folder: '~/code/egeon',
  bases: ['main', 'develop'],
  base: 'main',
  repos: [NewBenchRepo(name: 'egeon', branch: 'main')],
);

const _multi = NewBenchInfo(
  suggestedBranch: 'nova-bancada-21dez',
  folder: '~/agro',
  bases: ['main'],
  base: 'main',
  repos: [
    NewBenchRepo(name: 'web', branch: 'main'),
    NewBenchRepo(name: 'api', branch: 'main', modified: 2),
  ],
);

final _branchField = find.byKey(const ValueKey('new-bench-branch'));
final _nameField = find.byKey(const ValueKey('new-bench-name'));
final _toggle = find.byKey(const ValueKey('new-bench-worktree'));
final _failure = find.byKey(const ValueKey('new-bench-failure'));

Future<FakeWorkbenchRepository> _open(
  WidgetTester tester, {
  String? projectId = 'p1',
  NewBenchInfo info = _simple,
}) async {
  tester.view.physicalSize = const Size(1000, 900);
  final bench = FakeWorkbenchRepository()
    ..groups = _groups
    ..newBench = info
    ..templateList = const [
      BenchTemplate(name: 'dupla', nodes: 5, agents: 3, shells: 2),
      BenchTemplate(name: 'misto', nodes: 2, agents: 1),
    ];
  injectFakes(workbenches: bench);
  late BuildContext context;
  await tester.pumpWidget(
    overlayHost(
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
      size: const Size(1000, 900),
    ),
  );
  unawaited(showNewBenchDialog(context, projectId: projectId));
  await tester.pumpAndSettle();
  bench.log.clear();
  return bench;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<Button>(find.widgetWithText(Button, label)).onPressed != null;

void main() {
  testEg('clicar no projeto avança, na mesma altura; Trocar volta marcado', (
    tester,
  ) async {
    await _open(tester, projectId: null);
    final first = tester.getSize(find.byType(StepDialog));
    expect(find.text('Continuar'), findsNothing);
    expect(find.textContaining('Outra pasta'), findsNothing);
    expect(find.text('Criar bancada'), findsNothing);

    await _tap(tester, find.text('egeon'));
    expect(tester.getSize(find.byType(StepDialog)), first);
    expect(find.text('~/code/egeon'), findsOneWidget);
    expect(find.text('Numa worktree nova'), findsOneWidget);
    expectHandOnEveryClickable(tester);

    await _type(tester, _nameField, 'Login');
    await _tap(tester, find.text('Trocar'));
    expect(find.text('Clique num projeto para seguir'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Trocar'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget, reason: 'o nome fica');
  });

  testEg('cria na worktree sugerida, a partir da branch base', (tester) async {
    final bench = await _open(tester);
    expect(
      find.text('Deixe em branco e a IA nomeia pelo primeiro prompt'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Criar bancada'));
    expect(bench.log, [
      'nova:{project: p1, branch: nova-bancada-21dez, base: main}',
    ]);
    expect(find.byType(StepDialog), findsNothing);
  });

  testEg('leva o nome, a base e o template escolhidos', (tester) async {
    final bench = await _open(tester);
    await _type(tester, _nameField, ' Login ');
    await _tap(tester, find.byKey(const ValueKey('new-bench-base')));
    await _tap(tester, find.text('develop'));
    expect(find.text('3 agentes · 2 terminais'), findsOneWidget);
    expect(find.text('1 agente · 1 outro'), findsOneWidget);
    await _tap(tester, find.text('dupla'));
    expect(find.text('Numa worktree nova, com dupla'), findsOneWidget);
    await _tap(tester, find.text('Criar bancada'));
    expect(bench.log, [
      'nova:{project: p1, branch: nova-bancada-21dez, base: develop, '
          'name: Login, template: dupla}',
    ]);
  });

  testEg('desligado, abre na pasta do projeto e avisa de quem já está nela', (
    tester,
  ) async {
    final bench = await _open(
      tester,
      info: const NewBenchInfo(
        suggestedBranch: 'x',
        folder: '~/code/egeon',
        here: 3,
        base: 'main',
        bases: ['main'],
        repos: [NewBenchRepo(name: 'egeon', branch: 'main', modified: 1)],
      ),
    );
    final shared = find.byKey(const ValueKey('new-bench-shared'));
    expect(shared, findsNothing);
    await _tap(tester, _toggle);
    expect(shared, findsOneWidget);
    expect(find.byKey(const ValueKey('new-bench-dirty')), findsNothing);
    expect(_branchField, findsNothing);
    expect(find.text('Em ~/code/egeon'), findsOneWidget);
    await _tap(tester, find.text('Criar bancada'));
    expect(bench.log, ['criar:~/code/egeon:p1::']);
  });

  testEg('branch que já existe só avisa: a worktree abre nela', (tester) async {
    final bench = await _open(tester);
    bench.newBranches['feat/x'] = const NewBenchBranch(
      exists: ['egeon'],
      available: 'feat/x-2',
    );
    await tester.enterText(_branchField, 'feat/x');
    await tester.pump();
    expect(
      _enabled(tester, 'Criar bancada'),
      isFalse,
      reason: 'antes da resposta o aviso ainda não apareceu',
    );
    await _type(tester, _branchField, 'feat/x');
    expect(
      find.text('A branch feat/x já existe: a worktree abre nela.'),
      findsOneWidget,
    );
    expect(find.text('Usar feat/x-2'), findsOneWidget);
    expect(
      tester
          .widget<Select<String?>>(find.byKey(const ValueKey('new-bench-base')))
          .onChanged,
      isNull,
      reason: 'ela não nasce de lugar nenhum',
    );
    await _tap(tester, find.text('Criar bancada'));
    expect(bench.log.last, contains('branch: feat/x,'));
  });

  testEg('multi-projeto diz em qual repositório a branch já existe', (
    tester,
  ) async {
    final bench = await _open(tester, projectId: 'm1', info: _multi);
    bench.newBranches['feat/x'] = const NewBenchBranch(
      exists: ['web'],
      available: 'feat/x-2',
    );
    await _type(tester, _branchField, 'feat/x');
    expect(
      find.text('A branch feat/x já existe em web: lá a worktree abre nela.'),
      findsOneWidget,
    );
    expect(find.textContaining('As alterações não vão'), findsOneWidget);
    expect(_enabled(tester, 'Criar bancada'), isTrue);
  });

  testEg('worktree que ficou no disco é reaberta, com aviso', (tester) async {
    final bench = await _open(tester);
    bench.newBranches['feat/x'] = const NewBenchBranch(
      reopens: [NewBenchReopen(repo: 'egeon', path: '~/wt/feat-x')],
      available: 'feat/x-2',
    );
    await _type(tester, _branchField, 'feat/x');
    expect(
      find.text(
        'Já existe uma worktree desta branch em ~/wt/feat-x: a bancada abre '
        'nela.',
      ),
      findsOneWidget,
    );
    expect(find.text('Usar feat/x-2'), findsOneWidget);
    expect(find.text('Na worktree que já existe'), findsOneWidget);
    await _tap(tester, find.text('Criar bancada'));
    expect(bench.log.last, contains('branch: feat/x,'));
  });

  testEg('multi-projeto junta a reaberta e a branch que já existe', (
    tester,
  ) async {
    final bench = await _open(tester, projectId: 'm1', info: _multi);
    bench.newBranches['feat/x'] = const NewBenchBranch(
      exists: ['api'],
      reopens: [NewBenchReopen(repo: 'web', path: '~/wt/web')],
      available: 'feat/x-2',
    );
    await _type(tester, _branchField, 'feat/x');
    expect(
      find.text(
        'Já existe worktree desta branch para web (~/wt/web): a bancada abre '
        'nela. A branch feat/x já existe em api: lá a worktree abre nela.',
      ),
      findsOneWidget,
    );
    expect(find.text('Em 2 worktrees, 1 já no disco'), findsOneWidget);
    expect(_enabled(tester, 'Criar bancada'), isTrue);
  });

  testEg('branch em uso em outra worktree trava até usar a livre', (
    tester,
  ) async {
    final bench = await _open(tester);
    bench.newBranches['feat/x'] = const NewBenchBranch(
      inUse: ['egeon'],
      available: 'feat/x-2',
    );
    bench.newBranches['Main'] = const NewBenchBranch(
      clash: 'main',
      available: 'Main-2',
    );
    await _type(tester, _branchField, 'Main');
    expect(find.textContaining('só difere em maiúsculas'), findsOneWidget);
    expect(_enabled(tester, 'Criar bancada'), isFalse);
    await _type(tester, _branchField, 'feat/x');
    expect(
      find.text('A branch feat/x já está em uso em egeon.'),
      findsOneWidget,
    );
    expect(_enabled(tester, 'Criar bancada'), isFalse);

    await _tap(tester, find.text('Usar feat/x-2'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.textContaining('em uso'), findsNothing);
    await _tap(tester, find.text('Criar bancada'));
    expect(bench.log.last, contains('branch: feat/x-2'));
  });

  testEg('branch vazia ou que o git não aceita não cria', (tester) async {
    final bench = await _open(tester);
    await _type(tester, _branchField, '');
    expect(_enabled(tester, 'Criar bancada'), isFalse);
    bench.newBranches['a b'] = const NewBenchBranch(invalid: true);
    await _type(tester, _branchField, 'a b');
    expect(find.textContaining('O git não aceita "a b"'), findsOneWidget);
    expect(_enabled(tester, 'Criar bancada'), isFalse);
  });

  testEg('multi-projeto: sempre em worktree, e o alterado só avisa', (
    tester,
  ) async {
    final bench = await _open(tester, projectId: 'm1', info: _multi);
    expect(find.text('~/agro · web + api'), findsOneWidget);
    expect(find.textContaining('(web e api)'), findsOneWidget);
    expect(find.text('Em 2 worktrees novas'), findsOneWidget);
    expect(_toggle, findsNothing);
    expect(find.text('Sempre ligada'), findsOneWidget);
    expect(
      find.textContaining('api tem 2 arquivos alterados em main.'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Criar bancada'));
    expect(bench.log, hasLength(1));
  });

  testEg('a falha mostra o git e o que foi desfeito, e dá para repetir', (
    tester,
  ) async {
    final bench = await _open(tester, projectId: 'm1', info: _multi);
    bench
      ..newBenchFailure = const NewBenchFailure(
        repo: 'api',
        output: 'fatal: cannot lock ref',
        undone: ['web'],
      )
      ..creating = Completer();
    await _type(tester, _nameField, 'Login');
    await _tap(tester, find.text('Criar bancada'));
    expect(_enabled(tester, 'Criando…'), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(
      find.byType(StepDialog),
      findsOneWidget,
      reason: 'fechar agora esconderia a recusa',
    );
    bench.creating!.complete();
    await tester.pumpAndSettle();

    expect(_failure, findsOneWidget);
    expect(find.text('Não deu para criar a worktree em api'), findsOneWidget);
    expect(find.text('fatal: cannot lock ref'), findsOneWidget);
    expect(
      find.text('A de web foi desfeita: nada novo ficou no disco.'),
      findsOneWidget,
    );
    expect(find.text('Login'), findsOneWidget, reason: 'nada se perde');

    bench.newBenchFailure = null;
    await _tap(tester, find.text('Tentar de novo'));
    expect(bench.log.single, contains('name: Login'));
    expect(find.byType(StepDialog), findsNothing);
  });

  testEg('depois da falha, Esc volta a fechar', (tester) async {
    final bench = await _open(tester);
    bench.newBenchFailure = const NewBenchFailure(repo: 'egeon', output: 'x');
    await _tap(tester, find.text('Criar bancada'));
    expect(_failure, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(StepDialog), findsNothing);
  });

  testEg('projeto fora do git abre na pasta, com o interruptor travado', (
    tester,
  ) async {
    final bench = await _open(
      tester,
      info: const NewBenchInfo(suggestedBranch: 'x', folder: '~/code/egeon'),
    );
    final toggle = tester.widget<Toggle>(_toggle);
    expect((toggle.on, toggle.onChanged), (false, null));
    expect(
      find.text('Só dá para criar worktree num repositório git.'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Criar bancada'));
    expect(bench.log, ['criar:~/code/egeon:p1::']);
  });

  testEg('o projeto que o core não leu mostra o motivo e deixa trocar', (
    tester,
  ) async {
    final bench = await _open(tester, projectId: null);
    bench.refuse = '"egeon" não junta pasta nenhuma';
    await _tap(tester, find.text('egeon'));
    expect(_failure, findsOneWidget);
    expect(find.text('"egeon" não junta pasta nenhuma'), findsOneWidget);
    expect(_enabled(tester, 'Criar bancada'), isFalse);
    await _tap(tester, find.text('Trocar'));
    expect(find.text('Clique num projeto para seguir'), findsOneWidget);
  });
}
