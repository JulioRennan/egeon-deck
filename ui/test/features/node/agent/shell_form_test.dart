import 'package:egeon_deck/commons/widgets/eg/button.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_template.dart';
import 'package:egeon_deck/features/node/agent/presentation/widgets/shell_form.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_node_form_repository.dart';
import '../../../support/fake_path_picker.dart';
import '../../../support/hand_cursor.dart';
import '../../../support/inject_fakes.dart';
import '../../../support/overlay_host.dart';

/// O formulário do terminal comum.
void main() {
  late FakeNodeFormRepository repository;
  late FakePathPicker picker;
  String? result;

  Finder key(String value) => find.byKey(ValueKey(value));
  Finder rich(String text) => find.textContaining(text, findRichText: true);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  Future<void> open(
    WidgetTester tester, {
    String? nodeId,
    NodeTemplate? node,
  }) async {
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    result = null;
    repository = FakeNodeFormRepository(nodeTemplate: node)..createdId = 'dev';
    picker = FakePathPicker();
    injectFakes(nodeForms: repository, paths: picker);
    late BuildContext context;
    await tester.pumpWidget(
      overlayHost(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
        size: const Size(1000, 1000),
      ),
    );
    showShellForm(
      context,
      workbenchId: 'b1',
      benchName: 'nexus',
      root: '~/deck',
      nodeId: nodeId,
      frame: const Rect.fromLTWH(1, 2, 600, 400),
    ).then((id) => result = id);
    await settle(tester);
  }

  testWidgets('vazio abre um zsh na raiz', (tester) async {
    await open(tester);
    expect(find.text('Novo terminal comum'), findsOneWidget);
    expect(rich('nexus/sh'), findsOneWidget);
    expect(rich('Abre em ~/deck'), findsOneWidget);
    expect(
      find.text('Sem comando, abre um zsh na raiz da bancada'),
      findsOneWidget,
    );
    expectHandOnEveryClickable(tester);
    await tester.tap(find.widgetWithText(Button, 'Criar terminal'));
    await settle(tester);
    final (:form, :frame, visible: _) = repository.created.single;
    expect(frame, const Rect.fromLTWH(1, 2, 600, 400));
    expect(form.fields.kind, NodeKind.shell);
    expect(form.fields.agent, isNull);
    expect(form.fields.maestro, isFalse);
    expect(form.fields.name, isEmpty);
    expect(form.shown, isNull);
    expect(result, 'dev');
  });

  testWidgets('o comando dá o nome, e a pasta diz onde roda', (tester) async {
    await open(tester);
    await tester.enterText(key('shell-command'), 'npm run dev');
    await settle(tester);
    expect(rich('nexus/dev'), findsOneWidget);
    expect(find.text('dev'), findsOneWidget, reason: 'a sugestão do campo');

    await tester.tap(key('folder-api'));
    await tester.pump();
    expect(rich('Abre em ~/deck/api'), findsOneWidget);
    expect(find.text('Roda npm run dev em api/'), findsOneWidget);

    await tester.enterText(key('shell-name'), 'front');
    await settle(tester);
    expect(rich('nexus/front'), findsOneWidget);
    await tester.tap(key('save-component'));
    await tester.pump();
    await tester.tap(find.widgetWithText(Button, 'Criar terminal'));
    await settle(tester);
    final form = repository.created.single.form;
    expect((form.fields.name, form.fields.cmd), ('front', 'npm run dev'));
    expect(form.fields.cwd, 'api');
    expect(form.saveComponent, isTrue);
  });

  testWidgets('"Outra pasta" abre na bancada e a escolhida fica marcada', (
    tester,
  ) async {
    await open(tester);
    picker.nextFolder = '~/deck/web';
    await tester.tap(key('folder-add'));
    await settle(tester);
    expect(picker.asked, ['pasta@~/deck']);
    expect(rich('Abre em ~/deck/web'), findsOneWidget);
  });

  testWidgets('editar abre com o que o nó tem e aplica', (tester) async {
    await open(
      tester,
      nodeId: 'api',
      node: const NodeTemplate(
        name: 'api',
        kind: NodeKind.shell,
        cmd: 'cargo run',
        cwd: 'api',
      ),
    );
    expect(find.text('Configurar api'), findsOneWidget);
    expect(find.text('cargo run'), findsOneWidget);
    expect(repository.namesAsked.last.nodeId, 'api');
    await tester.tap(find.widgetWithText(Button, 'Aplicar'));
    await settle(tester);
    final (:nodeId, :form) = repository.applied.single;
    expect(nodeId, 'api');
    expect((form.fields.cmd, form.fields.cwd), ('cargo run', 'api'));
  });

  testWidgets('a recusa do core aparece e o formulário fica', (tester) async {
    await open(tester);
    repository.refuse = 'nome em uso';
    await tester.tap(find.widgetWithText(Button, 'Criar terminal'));
    await settle(tester);
    expect(find.text('nome em uso'), findsOneWidget);
    expect(find.text('Novo terminal comum'), findsOneWidget);
  });
}
