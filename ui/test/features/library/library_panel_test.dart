import 'package:egeon_deck/commons/widgets/agent_portrait.dart';
import 'package:egeon_deck/commons/widgets/eg/button.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/component_drag.dart';
import 'package:egeon_client/features/canvas/domain/entities/template_drag.dart';
import 'package:egeon_client/features/library/domain/entities/library.dart';
import 'package:egeon_deck/features/library/presentation/cubit/library_panel_cubit.dart';
import 'package:egeon_deck/features/library/presentation/page/library_panel_page.dart';
import 'package:egeon_deck/features/library/presentation/widgets/library_panel.dart';
import 'package:egeon_deck/features/library/presentation/widgets/template_drag_preview.dart';
import 'package:egeon_deck/commons/widgets/bench_thumb.dart';
import 'package:egeon_deck/features/library/presentation/widgets/template_thumb.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_template.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_library_repository.dart';
import '../../support/fake_node_form_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/inject_fakes.dart';

const _revisor = ComponentInfo(
  name: 'Revisor',
  nodeId: 'revisor',
  kind: NodeKind.agent,
  subtitle: 'Claude Code',
  template: NodeTemplate(
    name: 'Revisor',
    kind: NodeKind.agent,
    agent: 'claude',
    description: 'Auditoria de PR',
    cwd: 'api',
    byAgent: {'claude': CliOverrides(model: 'opus')},
  ),
);

const _dev = ComponentInfo(
  name: 'dev',
  kind: NodeKind.shell,
  subtitle: 'Shell',
  template: NodeTemplate(name: 'dev', kind: NodeKind.shell, cmd: 'npm run dev'),
);

const _dupla = BenchTemplate(
  name: 'dupla',
  nodes: 2,
  agents: 1,
  shells: 1,
  cards: [
    TemplateCard(
      id: 'front',
      kind: NodeKind.agent,
      frame: Rect.fromLTWH(0, 0, 720, 460),
    ),
    TemplateCard(
      id: 'sh',
      kind: NodeKind.shell,
      frame: Rect.fromLTWH(780, 0, 720, 460),
    ),
  ],
);

const _library = Library(components: [_revisor, _dev], templates: [_dupla]);

void main() {
  late FakeLibraryRepository repo;
  late FakeNodeFormRepository forms;
  late LibraryPanelCubit panel;
  final dropped = <ComponentDrag>[];
  final droppedTemplates = <TemplateDrag>[];
  final opened = <String?>[];

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> mount(
    WidgetTester tester,
    LibrarySection section, {
    Library? library = _library,
    String? project,
  }) async {
    dropped.clear();
    droppedTemplates.clear();
    opened.clear();
    repo = FakeLibraryRepository(library: library);
    forms = FakeNodeFormRepository(saved: library?.components ?? const []);
    injectFakes(library: repo, nodeForms: forms);
    panel = LibraryPanelCubit()..toggle(section);
    addTearDown(panel.close);
    await tester.pumpWidget(
      egHost(
        fill: true,
        BlocProvider.value(
          value: panel,
          child: Row(
            children: [
              LibraryPanelPage(onTemplate: opened.add, project: project),
              Expanded(
                child: DragTarget<ComponentDrag>(
                  onAcceptWithDetails: (d) => dropped.add(d.data),
                  builder: (_, _, _) => DragTarget<TemplateDrag>(
                    onAcceptWithDetails: (d) => droppedTemplates.add(d.data),
                    builder: (_, _, _) => const SizedBox.expand(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> rightClick(WidgetTester tester, Finder at) async {
    await tester.tap(at, buttons: kSecondaryButton);
    await settle(tester);
  }

  testEg('diz em que projetos cada um está, o aberto primeiro', (tester) async {
    const usado = ComponentInfo(
      name: 'front',
      kind: NodeKind.agent,
      subtitle: 'Claude Code',
      projects: ['loja', 'nexus', 'site'],
      template: NodeTemplate(name: 'front', kind: NodeKind.agent),
    );
    await mount(
      tester,
      LibrarySection.components,
      library: const Library(components: [usado, _dev], templates: []),
      project: 'site',
    );
    final tags = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('used-in-front')),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .toList();
    expect(tags, ['site', 'loja', '+1']);
    expect(
      find.byKey(const ValueKey('used-in-dev')),
      findsNothing,
      reason: 'o terminal comum sem uso não leva etiqueta',
    );
  });

  testEg('lista o retrato, o CLI, o modelo e o que cada um faz', (
    tester,
  ) async {
    await mount(tester, LibrarySection.components);
    expect(find.text('Revisor'), findsOneWidget);
    expect(find.text('Claude Code'), findsOneWidget);
    expect(find.text('opus'), findsOneWidget);
    expect(find.text('Auditoria de PR'), findsOneWidget);
    expect(find.byType(AgentPortrait), findsOneWidget);
    expect(find.text('Terminal comum'), findsOneWidget);
    expect(find.text('npm run dev'), findsOneWidget);
    expect(find.text('2'), findsOneWidget, reason: 'a contagem');
    expect(tester.getSize(find.byType(LibraryPanel)).width, 320);
    expectHandOnEveryClickable(tester);
  });

  testEg('a busca acha pelo que ele faz, e fechar volta a lista', (
    tester,
  ) async {
    await mount(tester, LibrarySection.components);
    await tester.tap(key('library-search-toggle'));
    await settle(tester);
    await tester.enterText(key('library-search'), 'auditoria');
    await settle(tester);
    expect(find.text('Revisor'), findsOneWidget);
    expect(find.text('dev'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('dev'), findsOneWidget);
    expect(panel.state, isA<LibraryPanelOpen>(), reason: 'fechou só a busca');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
  });

  testEg('Esc fecha o painel', (tester) async {
    await mount(tester, LibrarySection.components);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(panel.state, isA<LibraryPanelClosed>());
  });

  testEg('botão direito: duplicar destaca a cópia', (tester) async {
    await mount(tester, LibrarySection.components);
    await rightClick(tester, find.text('Revisor'));
    await tester.tap(find.text('Duplicar'));
    await settle(tester);
    expect(repo.calls, ['duplicate components Revisor']);
    repo.push(
      const Library(
        components: [
          _revisor,
          ComponentInfo(
            name: 'Revisor-2',
            kind: NodeKind.agent,
            subtitle: 'Claude Code',
            template: NodeTemplate(name: 'Revisor-2', kind: NodeKind.agent),
          ),
        ],
      ),
    );
    await settle(tester);
    expect(
      find.descendant(
        of: key('component-Revisor-2'),
        matching: find.text('acabou de salvar'),
      ),
      findsOneWidget,
    );
  });

  testEg('excluir pergunta antes, e a recusa do core aparece', (tester) async {
    await mount(tester, LibrarySection.components);
    await rightClick(tester, find.text('dev'));
    await tester.tap(find.text('Excluir'));
    await settle(tester);
    expect(find.text('Excluir o componente "dev"?'), findsOneWidget);
    await tester.tap(find.widgetWithText(Button, 'Cancelar'));
    await settle(tester);
    expect(repo.calls, isEmpty);

    repo.refuse = 'não gravou';
    await rightClick(tester, find.text('dev'));
    await tester.tap(find.text('Excluir'));
    await settle(tester);
    await tester.tap(find.widgetWithText(Button, 'Excluir'));
    await settle(tester);
    expect(repo.calls, ['remove components dev']);
    expect(find.text('não gravou'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
  });

  testEg('o + cria o componente sem bancada', (tester) async {
    await mount(tester, LibrarySection.components);
    await tester.tap(key('library-new'));
    await settle(tester);
    expect(forms.openedComponents, [null]);
    expect(find.text('Novo componente'), findsOneWidget);
    expect(find.text('Onde trabalha'), findsNothing);
    expect(key('save-component'), findsNothing);
    expect(find.text('De um componente'), findsNothing);
    expect(
      find.textContaining('<bancada>/', findRichText: true),
      findsOneWidget,
    );
    await tester.enterText(key('node-name'), 'qa');
    await settle(tester);
    expectHandOnEveryClickable(tester);
    await tester.tap(find.widgetWithText(Button, 'Criar componente'));
    await settle(tester);
    final (:name, :form) = forms.savedComponents.single;
    expect((name, form.fields.name), (null, 'qa'));
    expect(forms.created, isEmpty);
  });

  testEg('editar abre o do agente com o que ele tem, e guarda a pasta', (
    tester,
  ) async {
    await mount(tester, LibrarySection.components);
    await rightClick(tester, find.text('Revisor'));
    await tester.tap(find.text('Editar componente…'));
    await settle(tester);
    expect(forms.openedComponents, ['Revisor']);
    expect(find.text('Editar componente'), findsOneWidget);
    expect(
      find.textContaining('ele abre em api', findRichText: true),
      findsOneWidget,
    );
    expect(
      key('component-taken'),
      findsNothing,
      reason: 'o próprio nome é dele',
    );
    await tester.tap(find.widgetWithText(Button, 'Salvar alterações'));
    await settle(tester);
    final (:name, :form) = forms.savedComponents.single;
    expect(name, 'Revisor');
    expect(form.fields.cwd, 'api');
    expect(find.text('acabou de salvar'), findsOneWidget);
  });

  testEg('editar um terminal comum abre o formulário dele', (tester) async {
    await mount(tester, LibrarySection.components);
    await rightClick(tester, find.text('dev'));
    await tester.tap(find.text('Editar componente…'));
    await settle(tester);
    expect(find.text('Onde roda'), findsNothing);
    expect(key('component-taken'), findsNothing);
    await tester.enterText(key('shell-name'), 'Revisor');
    await settle(tester);
    expect(find.textContaining('este sai como Revisor-2'), findsOneWidget);
    expect(
      find.textContaining('<bancada>/revisor-2', findRichText: true),
      findsOneWidget,
    );
    await tester.enterText(key('shell-name'), 'dev');
    await settle(tester);
    expect(key('component-taken'), findsNothing);
    await tester.enterText(key('shell-command'), 'npm test');
    await tester.tap(find.widgetWithText(Button, 'Salvar alterações'));
    await settle(tester);
    final (:name, :form) = forms.savedComponents.single;
    expect(name, 'dev');
    expect((form.fields.kind, form.fields.cmd), (NodeKind.shell, 'npm test'));
  });

  testEg('arrastar leva o componente, com o lugar dele marcado', (
    tester,
  ) async {
    await mount(tester, LibrarySection.components);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Revisor')),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(40, 0));
    await gesture.moveTo(const Offset(700, 400));
    await tester.pump();
    expect(key('component-drag-slot-Revisor'), findsOneWidget);
    expect(
      find.text('Claude Code · Auditoria de PR'),
      findsOneWidget,
      reason: 'a etiqueta',
    );
    await gesture.up();
    await settle(tester);
    final drag = dropped.single;
    expect(
      (drag.name, drag.nodeId, drag.folder),
      ('Revisor', 'revisor', 'api'),
    );
  });

  testEg('arrastar um template leva os nós, com a prévia do conjunto', (
    tester,
  ) async {
    await mount(tester, LibrarySection.templates);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('dupla')),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(40, 0));
    await gesture.moveTo(const Offset(700, 400));
    await tester.pump();
    expect(key('template-drag-slot-dupla'), findsOneWidget);
    final preview = find.byType(TemplateDragPreview);
    Finder inside(String text) =>
        find.descendant(of: preview, matching: find.text(text));
    expect(inside(' · +2'), findsOneWidget);
    final (front, sh) = (inside('front'), inside('sh'));
    expect(
      tester.getCenter(front).dx,
      lessThan(tester.getCenter(sh).dx),
      reason: 'lado a lado, como no template',
    );
    await gesture.up();
    await settle(tester);
    final drag = droppedTemplates.single;
    expect((drag.name, drag.linked), ('dupla', false));
    expect(drag.nodes, ['front', 'sh']);
  });

  testEg('sem componente nenhum, diz como criar', (tester) async {
    await mount(tester, LibrarySection.components, library: const Library());
    expect(find.text('Nenhum componente salvo ainda'), findsOneWidget);
    expect(find.widgetWithText(Button, 'Novo componente'), findsOneWidget);
  });

  testEg('templates: miniatura, agentes, contagem e o menu', (tester) async {
    await mount(tester, LibrarySection.templates);
    expect(find.byType(TemplateThumb), findsOneWidget);
    expect(find.text('front'), findsOneWidget);
    expect(find.text('1 agente · 1 terminal'), findsOneWidget);
    await tester.tap(key('library-new'));
    await rightClick(tester, find.text('dupla'));
    await tester.tap(find.text('Editar template…'));
    await settle(tester);
    expect(opened, [null, 'dupla']);
    await rightClick(tester, find.text('dupla'));
    await tester.tap(find.text('Duplicar'));
    await settle(tester);
    await rightClick(tester, find.text('dupla'));
    await tester.tap(find.text('Excluir'));
    await settle(tester);
    await tester.tap(find.widgetWithText(Button, 'Excluir'));
    await settle(tester);
    expect(repo.calls, ['duplicate templates dupla', 'remove templates dupla']);
  });

  test('a miniatura guarda o arranjo e cabe na caixa', () {
    const box = Size(80, 60);
    const a = Rect.fromLTWH(0, 0, 720, 460);
    final row = thumbSpots([a, a.translate(780, 0)], box, 17);
    expect(row[0].dy, 30);
    expect(row[1].dy, 30);
    expect(row[0].dx, lessThan(row[1].dx));
    final grid = thumbSpots(
      [
        for (var i = 0; i < 9; i++)
          a.translate(780.0 * (i % 3), 520.0 * (i ~/ 3)),
      ],
      box,
      17,
    );
    for (final at in grid) {
      expect(at.dx, inInclusiveRange(8.5, 71.5));
      expect(at.dy, inInclusiveRange(8.5, 51.5));
    }
    expect(thumbSpots([a], box, 17).single, const Offset(40, 30));
    // Um pouco fora do alinhamento não vira uma linha embaixo da outra.
    final near = thumbSpots([a, a.translate(780, 12)], box, 17);
    expect((near[1].dy - near[0].dy).abs(), lessThan(2));
  });
}
