import 'dart:async';

import 'package:egeon_deck/commons/widgets/eg/button.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/component_drag.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_deck/features/template/domain/entities/template_board.dart';
import 'package:egeon_deck/features/template/presentation/cubit/template_cubit.dart';
import 'package:egeon_deck/features/template/presentation/page/template_page.dart';
import 'package:egeon_deck/features/template/presentation/widgets/template_bar.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_template_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/in_memory_canvas_repository.dart';
import '../../support/inject_fakes.dart';

// Cabe inteiro na janela de teste, então abre a 100%.
const _back = TemplateNode(
  id: 'back',
  kind: NodeKind.agent,
  frame: Rect.fromLTWH(0, 0, 720, 460),
  description: 'API do nexus',
  role: 'Cuida da API.',
  cli: 'claude',
  model: 'opus',
  rules: 'uma\nduas',
  port: true,
  linkable: ['revisor', 'dev'],
);
const _revisor = TemplateNode(
  id: 'revisor',
  kind: NodeKind.agent,
  frame: Rect.fromLTWH(1080, 0, 720, 460),
  cliName: 'Codex',
  port: true,
  linkable: ['back', 'dev'],
);
const _dev = TemplateNode(
  id: 'dev',
  kind: NodeKind.shell,
  frame: Rect.fromLTWH(0, 720, 720, 460),
  command: 'npm run dev',
  port: true,
  linkable: ['back', 'revisor'],
);
const _board = TemplateBoard(
  name: 'nexus',
  origin: 'nexus',
  nodes: [_back, _revisor, _dev],
  links: [EdgeLink(a: 'back', b: 'dev', aToB: true, bToA: false)],
);

void main() {
  late FakeTemplateRepository repo;
  late TemplateCubit cubit;

  Finder key(String value) => find.byKey(ValueKey(value));
  Finder card(String id) => key('template-card-$id');

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> mount(
    WidgetTester tester,
    TemplateBoard board, {
    InMemoryCanvasRepository? canvas,
  }) async {
    repo = FakeTemplateRepository(board: board);
    injectFakes(templates: repo, canvas: canvas);
    cubit = inject<TemplateCubit>();
    // Sem esperar: o cancelamento só anda com o relógio falso do teste.
    addTearDown(() => unawaited(cubit.close()));
    await tester.pumpWidget(
      egHost(
        fill: true,
        BlocProvider.value(
          value: cubit,
          child: BlocBuilder<TemplateCubit, TemplateState>(
            buildWhen: (a, b) => a.runtimeType != b.runtimeType,
            builder: (context, state) => switch (state) {
              TemplateOnScreen(:final draft) => TemplatePage(draft: draft),
              TemplateClosed() || TemplateOpening() => const Text('fora'),
            },
          ),
        ),
      ),
    );
    await cubit.open(const BlankTemplate());
    await settle(tester);
    repo.calls.clear();
  }

  testEg('os nós são cards compactos, sem processo', (tester) async {
    await mount(tester, _board);
    expect(find.text('nexus'), findsOneWidget);
    expect(find.text('MODO TEMPLATE'), findsOneWidget);
    expect(find.text('3 nós · 1 ligação'), findsOneWidget);
    expect(find.text('API do nexus'), findsOneWidget);
    expect(find.text('Cuida da API.'), findsOneWidget);
    expect(find.text(' · 2 regras'), findsOneWidget);
    expect(find.text('Sem papel escrito.'), findsOneWidget);
    expect(find.text('npm run dev'), findsOneWidget);
    expect(find.text('Salvar template'), findsOneWidget);
    expectHandOnEveryClickable(tester);
  });

  testEg('o vazio diz por onde começar e não deixa salvar', (tester) async {
    await mount(tester, const TemplateBoard());
    expect(find.text('Template vazio'), findsOneWidget);
    expect(find.text('Template sem nome'), findsOneWidget);
    final create = tester.widget<Button>(
      find.widgetWithText(Button, 'Criar template'),
    );
    expect(create.onPressed, isNull);
  });

  testEg('arrastar o card muda o lugar dele na bancada', (tester) async {
    await mount(tester, _board);
    final from = tester.getCenter(find.text('revisor'));
    final hand = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await hand.moveBy(const Offset(14, 0));
    await hand.moveBy(const Offset(14, 0));
    await hand.up();
    await settle(tester);
    expect(repo.calls, ['place revisor 1152,0 720x460']);
  });

  testEg('puxar da bolinha até outro card liga os dois', (tester) async {
    await mount(tester, _board);
    final hand = await tester.startGesture(
      tester.getCenter(key('template-port-back-right')),
      kind: PointerDeviceKind.mouse,
    );
    await hand.moveTo(tester.getCenter(card('revisor')));
    await tester.pump();
    expect(find.text('Soltar liga back ↔ revisor'), findsOneWidget);
    await hand.up();
    await settle(tester);
    expect(repo.calls, ['link back revisor']);
    expect(find.text('3 nós · 2 ligações'), findsOneWidget);
  });

  testEg('a bolinha pega pela metade de fora do card', (tester) async {
    await mount(tester, _board);
    final port = tester.getCenter(key('template-port-back-right'));
    final hand = await tester.startGesture(
      port + const Offset(8, 0),
      kind: PointerDeviceKind.mouse,
    );
    await hand.moveTo(tester.getCenter(card('dev')));
    await hand.up();
    await settle(tester);
    expect(repo.calls, ['link back dev']);
  });

  testEg('o X do card tira o nó', (tester) async {
    await mount(tester, _board);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(card('dev')));
    addTearDown(mouse.removePointer);
    await tester.pump();
    await tester.tap(key('template-remove-dev'));
    await settle(tester);
    expect(repo.calls, ['remove dev']);
    expect(card('dev'), findsNothing);
  });

  testEg('"Terminal" cria e já pede o comando', (tester) async {
    await mount(tester, _board);
    await tester.tap(key('template-add-shell'));
    await settle(tester);
    expect(repo.calls.single, startsWith('add - '));
    expect(repo.calls.single, endsWith('720x460'));
    await tester.enterText(key('template-shell-command'), 'npm test');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(repo.calls.last, 'shell sh [] [npm test] []');
    expect(key('template-shell-command'), findsNothing);
  });

  testEg('clicar no terminal abre os campos; sem mudar, nada vai', (
    tester,
  ) async {
    await mount(tester, _board);
    await tester.tap(find.text('npm run dev'));
    await settle(tester);
    expect(key('template-shell-name'), findsOneWidget);
    await tester.tapAt(const Offset(980, 700));
    await settle(tester);
    expect(key('template-shell-name'), findsNothing);
    expect(repo.calls, isEmpty);
  });

  testEg('soltar um componente põe o nó onde ele caiu', (tester) async {
    await mount(tester, _board);
    final page = tester.element(find.byType(TemplatePage));
    final overlay = Overlay.of(page);
    final entry = OverlayEntry(
      builder: (_) => const Positioned(
        left: 900,
        top: 700,
        child: Draggable<ComponentDrag>(
          data: ComponentDrag(name: 'qa', nodeId: 'qa', kind: NodeKind.agent),
          feedback: SizedBox.shrink(),
          child: SizedBox(
            width: 40,
            height: 40,
            child: ColoredBox(color: Color(0xFF000000)),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    await tester.pump();
    final hand = await tester.startGesture(const Offset(920, 720));
    await hand.moveTo(const Offset(600, 500));
    await hand.moveTo(const Offset(560, 480));
    await tester.pump();
    expect(
      find.text('Soltar adiciona qa ao template', findRichText: true),
      findsOneWidget,
    );
    await hand.up();
    entry.remove();
    await settle(tester);
    expect(repo.calls.single, startsWith('add qa '));
  });

  testEg('sem nome, salvar pede um; salvo, fica só para ler', (tester) async {
    await mount(tester, const TemplateBoard(nodes: [_dev], dirty: true));
    await tester.tap(find.text('Criar template'));
    await settle(tester);
    expect(find.text('Nome do template'), findsOneWidget);
    tester.testTextInput.enterText('meu');
    await tester.pump();
    await tester.tap(find.text('Usar nome'));
    await settle(tester);
    expect(repo.calls, ['rename meu', 'save']);
    expect(find.text('Template salvo'), findsOneWidget);
    expect(key('template-add-shell'), findsNothing);
    await tester.tap(find.text('npm run dev'));
    await settle(tester);
    expect(key('template-shell-name'), findsNothing);
    await tester.tap(find.text('Editar template'));
    await settle(tester);
    expect(key('template-add-shell'), findsOneWidget);
  });

  testEg('o nome de outro template pergunta antes de substituir', (
    tester,
  ) async {
    await mount(tester, const TemplateBoard(name: 'dupla', nodes: [_dev]));
    repo.taken.add('dupla');
    await tester.tap(find.text('Criar template'));
    await settle(tester);
    expect(find.text('Já existe um template "dupla"'), findsOneWidget);
    await tester.tap(find.text('Substituir'));
    await settle(tester);
    expect(repo.calls, ['save', 'save replace']);
  });

  testEg('cancelar com mudança pergunta; sem mudança, sai', (tester) async {
    await mount(
      tester,
      const TemplateBoard(name: 'x', nodes: [_dev], dirty: true),
    );
    await tester.tap(find.text('Cancelar'));
    await settle(tester);
    expect(find.text('Sair sem salvar o template?'), findsOneWidget);
    await tester.tap(find.text('Cancelar').last);
    await settle(tester);
    expect(find.byType(TemplateBar), findsOneWidget);
    repo.push(const TemplateBoard(name: 'x', nodes: [_dev]));
    await settle(tester);
    await tester.tap(find.text('Cancelar'));
    await settle(tester);
    expect(find.text('fora'), findsOneWidget);
  });

  testEg('excluído com ele à vista, deixa de dizer que está salvo', (
    tester,
  ) async {
    await mount(tester, const TemplateBoard(name: 'x', nodes: [_dev]));
    await tester.tap(find.text('Criar template'));
    await settle(tester);
    expect(find.text('Template salvo'), findsOneWidget);
    repo.push(const TemplateBoard(name: 'x', nodes: [_dev], dirty: true));
    await settle(tester);
    expect(find.text('Template salvo'), findsNothing);
    await tester.tap(find.text('Editar template'));
    await settle(tester);
    expect(find.text('Criar template'), findsOneWidget);
  });

  // Senão o core dá por visto o aviso de um terminal que não está na tela.
  testEg('abrir tira o foco do terminal de trás, e o app segue avisando', (
    tester,
  ) async {
    void app(AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);
    app(AppLifecycleState.resumed);
    addTearDown(() => app(AppLifecycleState.resumed));
    final canvas = InMemoryCanvasRepository(cards: const [], links: const []);
    await mount(tester, _board, canvas: canvas);
    const front = (
      appActive: true,
      workbenchId: null,
      nodeId: null,
      window: null,
    );
    const behind = (
      appActive: false,
      workbenchId: null,
      nodeId: null,
      window: null,
    );
    expect(canvas.focuses, [front]);
    app(AppLifecycleState.inactive);
    await settle(tester);
    app(AppLifecycleState.resumed);
    await settle(tester);
    expect(canvas.focuses, [front, behind, front]);
  });
}
