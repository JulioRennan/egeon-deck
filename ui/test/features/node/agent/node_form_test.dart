import 'package:egeon_deck/commons/widgets/agent_avatar.dart';
import 'package:egeon_deck/commons/widgets/eg/button.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_template.dart';
import 'package:egeon_deck/features/node/agent/presentation/widgets/node_form.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_node_form_repository.dart';
import '../../../support/fake_path_picker.dart';
import '../../../support/hand_cursor.dart';
import '../../../support/inject_fakes.dart';
import '../../../support/overlay_host.dart';

/// O formulário do agente: o mesmo para criar e para editar.
void main() {
  late FakeNodeFormRepository repository;
  late FakePathPicker picker;
  late BuildContext context;

  Future<void> mount(
    WidgetTester tester, {
    List<ComponentInfo> saved = const [],
    NodeTemplate? node,
  }) async {
    tester.view.physicalSize = const Size(1100, 1700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repository = FakeNodeFormRepository(saved: saved, nodeTemplate: node);
    picker = FakePathPicker();
    injectFakes(nodeForms: repository, paths: picker);
    await tester.pumpWidget(
      overlayHost(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
        size: const Size(1100, 1700),
      ),
    );
  }

  String? Function() open(WidgetTester tester, {String? nodeId, Rect? frame}) {
    String? result;
    var done = false;
    showNodeForm(
      context,
      workbenchId: 'b1',
      benchName: 'nexus',
      nodeId: nodeId,
      frame: frame,
      root: '~/deck',
    ).then((id) {
      result = id;
      done = true;
    });
    return () {
      expect(done, isTrue, reason: 'o formulário fechou');
      return result;
    };
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder key(String value) => find.byKey(ValueKey(value));
  Finder field(String value) =>
      find.descendant(of: key(value), matching: find.byType(EditableText));
  Finder rich(String text) => find.textContaining(text, findRichText: true);
  Finder button(String label) => find.widgetWithText(Button, label);
  String text(WidgetTester tester, String value) =>
      tester.widget<EditableText>(field(value)).controller.text;

  /// O retrato grande do formulário.
  String portrait(WidgetTester tester) => tester
      .widget<AgentAvatar>(
        find.descendant(
          of: key('node-avatar'),
          matching: find.byType(AgentAvatar),
        ),
      )
      .sprite;

  const qa = ComponentInfo(
    name: 'qa',
    kind: NodeKind.agent,
    subtitle: 'Claude Code',
    prompt: 'testa tudo',
    template: NodeTemplate(
      name: 'qa',
      kind: NodeKind.agent,
      agent: 'claude',
      avatar: 'juiz',
      description: 'Testes ponta a ponta',
      prompt: 'testa tudo',
      rules: 'roda os testes\n\nnão dá push',
    ),
  );
  const docs = ComponentInfo(
    name: 'docs',
    kind: NodeKind.agent,
    subtitle: 'Codex',
    template: NodeTemplate(name: 'docs', kind: NodeKind.agent, agent: 'codex'),
  );
  const build = ComponentInfo(
    name: 'build',
    kind: NodeKind.shell,
    subtitle: 'Shell',
    template: NodeTemplate(name: 'build', kind: NodeKind.shell),
  );

  testWidgets('agente novo: criar leva tudo', (tester) async {
    await mount(tester);
    final result = open(tester, frame: const Rect.fromLTWH(1, 2, 600, 400));
    await settle(tester);

    expect(find.text('Novo agente'), findsOneWidget);
    expect(rich('Endereço nexus/claude'), findsOneWidget);
    expect(rich('Conta CLAUDE_CONFIG_DIR'), findsOneWidget);
    expect(rich('Abre em ~/deck'), findsOneWidget);
    expectHandOnEveryClickable(tester);

    await tester.enterText(field('node-name'), 'revisor');
    await tester.enterText(field('node-description'), 'Auditoria de PR');
    await tester.tap(key('folder-api'));
    await tester.tap(key('node-maestro'));
    await tester.tap(key('save-component'));
    await settle(tester);
    expect(rich('Endereço nexus/revisor'), findsOneWidget);
    expect(
      find.text('Cria nexus/revisor e salva como componente'),
      findsOneWidget,
    );
    await tester.tap(button('Criar e salvar'));
    await settle(tester);

    final created = repository.created.single;
    expect(created.frame, const Rect.fromLTWH(1, 2, 600, 400));
    final fields = created.form.fields;
    expect(fields.name, 'revisor');
    expect(fields.kind, NodeKind.agent);
    expect(fields.agent, 'claude');
    expect(fields.cwd, 'api');
    expect(fields.maestro, isTrue);
    expect(fields.description, 'Auditoria de PR');
    expect(fields.avatar, isNull, reason: 'sem escolha, sai do nome');
    expect(fields.color, isNull, reason: 'sem escolha, sai do nome');
    expect(created.form.saveComponent, isTrue);
    expect(created.form.shown?.cli, 'claude');
    expect(result(), 'revisor');
  });

  testWidgets('o avatar abre os 48 retratos e o escolhido vai junto', (
    tester,
  ) async {
    await mount(tester);
    open(tester);
    await settle(tester);
    final before = portrait(tester);
    await tester.tap(key('node-avatar'));
    await settle(tester);
    expect(rich('48 opções em 4 personas'), findsOneWidget);
    expectHandOnEveryClickable(tester);

    // Cancelar não troca.
    await tester.ensureVisible(key('avatar-juiz'));
    await tester.tap(key('avatar-juiz'));
    await tester.pump();
    await tester.tap(button('Cancelar').last);
    await settle(tester);
    expect(portrait(tester), before);

    await tester.tap(key('node-avatar'));
    await settle(tester);
    await tester.ensureVisible(key('avatar-juiz'));
    await tester.tap(key('avatar-juiz'));
    await tester.pump();
    expect(find.text('Cor do fundo'), findsOneWidget);
    await tester.tap(key('tint-moss'));
    await tester.pump();
    await tester.tap(button('Usar este avatar'));
    await settle(tester);
    expect(find.text('Escolher avatar'), findsNothing);
    expect(portrait(tester), 'juiz');
    await tester.tap(button('Criar'));
    await settle(tester);
    expect(repository.created.single.form.fields.avatar, 'juiz');
    expect(repository.created.single.form.fields.color, 'moss');
  });

  testWidgets('o select de esforço lista os níveis em português', (
    tester,
  ) async {
    await mount(tester);
    open(tester);
    await settle(tester);
    await tester.tap(key('node-effort'));
    await settle(tester);
    for (final name in ['baixo', 'médio', 'alto']) {
      expect(find.text(name), findsWidgets, reason: name);
    }
    expect(find.text('medium'), findsNothing);
  });

  testWidgets('trocar de CLI guarda a tela e apaga o que o CLI não tem', (
    tester,
  ) async {
    await mount(tester);
    open(tester);
    await settle(tester);
    await tester.enterText(field('node-prompt'), 'revisa o core');
    await tester.enterText(field('rule-new'), 'não dá push');
    await tester.tap(key('cli-opencode'));
    await settle(tester);

    final asked = repository.screens.single;
    expect(asked.cli, 'opencode');
    expect(asked.shown?.cli, 'claude');
    expect(asked.shown?.prompt, 'revisa o core');
    expect(asked.shown?.rules, 'não dá push');
    expect(find.text('este CLI não oferece'), findsOneWidget);
    expect(find.text('usa a do sistema'), findsOneWidget);
    expect(text(tester, 'node-prompt'), 'revisa o core');
  });

  testWidgets('a conta: as pastas achadas e escolher outra', (tester) async {
    await mount(tester);
    open(tester);
    await settle(tester);
    await tester.tap(key('node-config'));
    await settle(tester);
    expect(find.text('~/.claude-agro'), findsOneWidget);
    picker.nextFolder = '/h/.claude-x';
    await tester.tap(find.text('Escolher outra pasta…'));
    await settle(tester);
    expect(picker.asked, ['pasta@~']);
    expect(repository.screens.single.config, '/h/.claude-x');
  });

  testWidgets('a outra pasta abre na bancada e fica marcada', (tester) async {
    await mount(tester);
    open(tester);
    await settle(tester);
    picker.nextFolder = '~/deck/web';
    await tester.tap(key('folder-add'));
    await settle(tester);
    expect(picker.asked, ['pasta@~/deck']);
    expect(rich('Abre em ~/deck/web'), findsOneWidget);

    await tester.tap(button('Criar'));
    await settle(tester);
    expect(repository.created.single.form.fields.cwd, 'web');
  });

  group('regras', () {
    const node = NodeTemplate(
      name: 'claude',
      kind: NodeKind.agent,
      agent: 'claude',
    );

    Future<void> start(WidgetTester tester, String rules) async {
      await mount(tester, node: node);
      repository.nodeRules = rules;
      open(tester, nodeId: 'claude');
      await settle(tester);
    }

    Future<String?> saved(WidgetTester tester) async {
      await tester.tap(button('Salvar'));
      await settle(tester);
      return repository.applied.single.form.shown?.rules;
    }

    testWidgets('sem mexer, o texto volta igual', (tester) async {
      await start(tester, '# Git\n- uma\n\n  - duas\n');
      expect(find.text('uma'), findsOneWidget, reason: 'sem o traço');
      expect(await saved(tester), '# Git\n- uma\n\n  - duas\n');
    });

    testWidgets('Enter acrescenta, × tira', (tester) async {
      await start(tester, 'uma\nduas');
      await tester.enterText(field('rule-new'), 'três\nquatro');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(text(tester, 'rule-new'), isEmpty);
      expect(find.text('quatro'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: key('rule-0'),
          matching: find.bySemanticsLabel('Tirar regra'),
        ),
      );
      await settle(tester);
      expect(await saved(tester), 'duas\ntrês\nquatro');
    });

    testWidgets('clicar edita; a que ficou sem Enter não se perde', (
      tester,
    ) async {
      await start(tester, 'uma\nduas');
      await tester.tap(find.text('uma'));
      await settle(tester);
      await tester.enterText(field('rule-edit'), 'uma só');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(key('rule-edit'), findsNothing);
      expect(find.text('uma só'), findsOneWidget);
      await tester.enterText(field('rule-new'), 'pendente');
      await tester.pump();
      expect(await saved(tester), 'uma só\nduas\npendente');
    });

    // No desktop o apertar já tira o foco da regra em edição; o quadro entre
    // ele e o soltar é o que renumerava a lista.
    Future<void> click(WidgetTester tester, Finder target) async {
      final mouse = await tester.startGesture(
        tester.getCenter(target),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await mouse.up();
      await settle(tester);
    }

    Future<void> emptyFirst(WidgetTester tester) async {
      await start(tester, 'uma\nduas\ntrês\nquatro');
      await click(tester, find.text('uma'));
      await tester.enterText(field('rule-edit'), '');
      await tester.pump();
    }

    testWidgets(
      'esvaziar uma e clicar no × de outra tira a outra',
      (tester) async {
        await emptyFirst(tester);
        await click(
          tester,
          find.descendant(
            of: key('rule-2'),
            matching: find.bySemanticsLabel('Tirar regra'),
          ),
        );
        expect(await saved(tester), 'duas\nquatro');
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'esvaziar uma e clicar em outra edita a outra',
      (tester) async {
        await emptyFirst(tester);
        await click(tester, find.text('três'));
        expect(text(tester, 'rule-edit'), 'três');
        await tester.enterText(field('rule-edit'), 'três!');
        await tester.pump();
        expect(await saved(tester), 'duas\ntrês!\nquatro');
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets('Esc desfaz a regra em edição e o formulário fica', (
      tester,
    ) async {
      await start(tester, 'uma\nduas');
      await tester.tap(find.text('uma'));
      await settle(tester);
      await tester.enterText(field('rule-edit'), 'outra');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(key('rule-edit'), findsNothing);
      expect(await saved(tester), 'uma\nduas');
    });

    testWidgets('esvaziar uma regra a tira', (tester) async {
      await start(tester, 'uma\nduas');
      await tester.tap(find.text('uma'));
      await settle(tester);
      await tester.enterText(field('rule-edit'), '');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(await saved(tester), 'duas');
    });
  });

  testWidgets('de um componente: sem nenhum, o aviso de como salvar', (
    tester,
  ) async {
    // O terminal comum salvo não conta: ele está no menu de segurar o "+".
    await mount(tester, saved: const [build]);
    open(tester);
    await settle(tester);
    await tester.tap(find.text('De um componente'));
    await settle(tester);
    expect(find.text('Nenhum componente salvo ainda'), findsOneWidget);
    expect(button('Criar'), findsNothing);
    await tester.tap(button('Começar do zero'));
    await settle(tester);
    expect(button('Criar'), findsOneWidget);
  });

  testWidgets('de um componente: o cartão preenche, com o avatar dele', (
    tester,
  ) async {
    await mount(tester, saved: const [build, qa, docs]);
    open(tester);
    await settle(tester);
    await tester.tap(find.text('De um componente'));
    await settle(tester);
    expectHandOnEveryClickable(tester);
    expect(find.text('2 componentes salvos'), findsOneWidget);
    expect(find.text(' · 2 regras'), findsOneWidget);
    await tester.enterText(field('component-search'), 'PONTA');
    await tester.pump();
    expect(key('component-docs'), findsNothing);
    await tester.tap(key('component-qa'));
    await settle(tester);

    expect(rich('Começando de qa'), findsOneWidget);
    expect(text(tester, 'node-name'), 'qa');
    expect(text(tester, 'node-description'), 'Testes ponta a ponta');
    expect(text(tester, 'node-prompt'), 'testa tudo');
    expect(portrait(tester), 'juiz');
    expect(find.text('Salvar como componente novo'), findsOneWidget);
    expect(key('component-taken'), findsNothing);
    await tester.tap(key('save-component'));
    await settle(tester);
    expect(key('component-taken'), findsOneWidget);

    await tester.tap(button('Criar e salvar'));
    await settle(tester);
    expect(repository.created.single.form.fields.avatar, 'juiz');
  });

  testWidgets('trocar o componente volta à lista', (tester) async {
    await mount(tester, saved: const [qa, docs]);
    open(tester);
    await settle(tester);
    await tester.tap(find.text('De um componente'));
    await settle(tester);
    await tester.tap(key('component-qa'));
    await settle(tester);
    await tester.tap(button('Trocar'));
    await settle(tester);
    await tester.tap(key('component-docs'));
    await settle(tester);
    expect(text(tester, 'node-name'), 'docs');
    expect(text(tester, 'node-description'), isEmpty);
    expect(portrait(tester), isNot('juiz'));
  });

  testWidgets('editar: vem preenchido, sem as origens, e salvar aplica', (
    tester,
  ) async {
    await mount(
      tester,
      saved: const [qa],
      node: const NodeTemplate(
        name: 'qa',
        kind: NodeKind.agent,
        agent: 'claude',
        avatar: 'mago',
        prompt: 'revisa',
      ),
    );
    final result = open(tester, nodeId: 'qa');
    await settle(tester);
    expect(find.text('Editar agente'), findsOneWidget);
    expect(find.text('De um componente'), findsNothing);
    expect(find.text('Muda nexus/qa'), findsOneWidget);
    expect(find.text('Salvar como componente novo'), findsOneWidget);
    expect(portrait(tester), 'mago');
    expect(text(tester, 'node-prompt'), 'revisa');
    await tester.tap(button('Salvar'));
    await settle(tester);
    expect(repository.applied.single.nodeId, 'qa');
    expect(repository.applied.single.form.fields.avatar, 'mago');
    expect(repository.opened, ['qa']);
    expect(result(), 'qa');
  });

  testWidgets('a recusa do core aparece e o formulário fica', (tester) async {
    await mount(tester);
    open(tester);
    await settle(tester);
    repository.refuse = 'nome em uso';
    await tester.tap(button('Criar'));
    await settle(tester);
    expect(find.text('nome em uso'), findsOneWidget);
    expect(find.text('Novo agente'), findsOneWidget);
  });
}
