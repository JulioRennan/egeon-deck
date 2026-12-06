import 'package:egeon_deck/commons/widgets/workspace_mark.dart';
import 'package:egeon_deck/features/workbench/domain/entities/project_choice.dart';
import 'package:egeon_deck/features/workbench/presentation/widgets/project_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/hand_cursor.dart';
import '../../support/overlay_host.dart';

const _groups = [
  ProjectGroup(
    workspaceId: 'w1',
    workspaceName: 'Duck',
    projects: [
      ProjectChoice(id: 'p1', name: 'egeon', path: '~/code/egeon'),
      ProjectChoice(id: 'p2', name: 'site', path: '~/code/site'),
      ProjectChoice(
        id: 'p3',
        name: 'antigo',
        path: '~/code/antigo',
        stored: true,
      ),
    ],
  ),
  ProjectGroup(
    workspaceId: 'w2',
    workspaceName: 'Agro',
    projects: [
      ProjectChoice(id: 'p4', name: 'nexus-api', path: '~/agro/api'),
      ProjectChoice(
        id: 'p5',
        name: 'sumido',
        path: '~/agro/sumido',
        exists: false,
      ),
    ],
  ),
  ProjectGroup(workspaceId: 'w3', workspaceName: 'Vazio', projects: []),
];

/// A janela aberta e o que ela devolveu.
class _Picker {
  ProjectPick? picked;
  var closed = false;

  String? get id => switch (picked) {
    PickedProject(:final project) => project.id,
    _ => null,
  };
}

Future<_Picker> _open(
  WidgetTester tester, {
  List<ProjectGroup> groups = _groups,
}) async {
  final picker = _Picker();
  late BuildContext context;
  await tester.pumpWidget(
    overlayHost(
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
    ),
  );
  showProjectPicker(context, groups: groups).then((pick) {
    picker
      ..picked = pick
      ..closed = true;
  });
  await tester.pumpAndSettle();
  return picker;
}

Future<void> _type(WidgetTester tester, String text) async {
  tester.testTextInput.enterText(text);
  await tester.pump();
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

Finder _project(String id) => find.byKey(ValueKey('project-$id'));
Finder _workspace(String id) => find.byKey(ValueKey('workspace-$id'));

bool _highlighted(WidgetTester tester, String id) => tester
    .widgetList<Semantics>(
      find.ancestor(of: _project(id), matching: find.byType(Semantics)),
    )
    .followedBy(
      tester.widgetList<Semantics>(
        find.descendant(of: _project(id), matching: find.byType(Semantics)),
      ),
    )
    .any((s) => s.properties.selected == true);

void main() {
  testEg('lista os projetos sob o cabeçalho do workspace deles', (
    tester,
  ) async {
    await _open(tester);

    expect(_workspace('w1'), findsOneWidget);
    expect(_workspace('w2'), findsOneWidget);
    expect(_workspace('w3'), findsNothing, reason: 'sem projeto não há grupo');
    expect(
      find.descendant(
        of: _workspace('w1'),
        matching: find.byType(WorkspaceMark),
      ),
      findsOneWidget,
    );
    double top(Finder f) => tester.getTopLeft(f).dy;
    expect(top(_workspace('w1')), lessThan(top(_project('p1'))));
    expect(top(_project('p2')), lessThan(top(_workspace('w2'))));
    expect(top(_workspace('w2')), lessThan(top(_project('p4'))));
    expect(
      tester.getTopLeft(_project('p1')).dx,
      greaterThan(tester.getTopLeft(_workspace('w1')).dx),
      reason: 'o projeto fica recuado sob o workspace',
    );
    expect(_project('p3'), findsNothing, reason: 'guardado só pela busca');
    expect(find.text('pasta ausente'), findsOneWidget);
    expectHandOnEveryClickable(tester);
  });

  testEg('a busca filtra pelo projeto ou pelo workspace', (tester) async {
    await _open(tester);

    await _type(tester, 'NEX');
    expect(_project('p4'), findsOneWidget);
    expect(_project('p1'), findsNothing);
    expect(_workspace('w1'), findsNothing);

    await _type(tester, 'duck');
    expect(_project('p1'), findsOneWidget);
    expect(_project('p3'), findsOneWidget, reason: 'a busca alcança a gaveta');
    expect(find.text('na gaveta'), findsOneWidget);
    expect(_workspace('w2'), findsNothing);

    await _type(tester, 'zzz');
    expect(find.text('Nenhum projeto com "zzz".'), findsOneWidget);
  });

  testEg('o clique escolhe o projeto', (tester) async {
    final picker = await _open(tester);
    await tester.tap(_project('p4'));
    await tester.pumpAndSettle();
    expect(picker.id, 'p4');
    expect(find.text('Nova bancada'), findsNothing);
  });

  testEg('as setas andam entre os grupos, dão a volta e o Enter escolhe', (
    tester,
  ) async {
    final picker = await _open(tester);
    expect(_highlighted(tester, 'p1'), isTrue);

    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_highlighted(tester, 'p4'), isTrue);
    expect(_highlighted(tester, 'p1'), isFalse);

    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_highlighted(tester, 'p4'), isTrue, reason: 'do topo vai ao fim');

    await _press(tester, LogicalKeyboardKey.enter);
    expect(picker.id, 'p4');
  });

  testEg('o projeto de pasta ausente aparece, mas não se escolhe', (
    tester,
  ) async {
    final picker = await _open(tester);
    await tester.tap(_project('p5'));
    await tester.pumpAndSettle();
    expect(picker.closed, isFalse);

    await _type(tester, 'sumido');
    expect(_project('p5'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(picker.closed, isFalse);
    expect(_highlighted(tester, 'p5'), isFalse);
  });

  testEg('buscar volta a marca ao primeiro que sobrou', (tester) async {
    final picker = await _open(tester);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _type(tester, 'agro');
    await _press(tester, LogicalKeyboardKey.numpadEnter);
    expect(picker.id, 'p4');
  });

  testEg('Enter sem resultado não escolhe; Esc cancela', (tester) async {
    final picker = await _open(tester);
    await _type(tester, 'zzz');
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(picker.closed, isFalse);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(picker.closed, isTrue);
    expect(picker.picked, isNull);
  });

  testEg('a lista comprida rola atrás da marca', (tester) async {
    final picker = await _open(
      tester,
      groups: [
        ProjectGroup(
          workspaceId: 'w1',
          workspaceName: 'Muitos',
          projects: [
            for (var i = 0; i < 30; i++)
              ProjectChoice(id: 'n$i', name: 'projeto $i', path: '~/p/$i'),
          ],
        ),
      ],
    );
    final list = find.ancestor(
      of: _project('n0'),
      matching: find.byType(SingleChildScrollView),
    );
    bool visible(String id) {
      final box = tester.getRect(list.first);
      final row = tester.getRect(_project(id));
      return row.top >= box.top - 0.5 && row.bottom <= box.bottom + 0.5;
    }

    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(visible('n29'), isTrue);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(visible('n0'), isTrue);
    for (var i = 0; i < 15; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(visible('n15'), isTrue);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(picker.id, 'n15');
  });

  testEg('sem projeto nenhum, avisa e ainda oferece outra pasta', (
    tester,
  ) async {
    final picker = await _open(tester, groups: const []);
    expect(find.text('Nenhum projeto cadastrado.'), findsOneWidget);
    await tester.tap(find.text('Outra pasta…'));
    await tester.pumpAndSettle();
    expect(picker.picked, isA<PickedFolder>());
  });
}
