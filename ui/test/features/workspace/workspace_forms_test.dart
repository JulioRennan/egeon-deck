import 'package:egeon_deck/commons/widgets/eg/button.dart';
import 'package:egeon_deck/features/home/presentation/forms/app_forms.dart';
import 'package:egeon_deck/features/home/presentation/forms/form_request.dart';
import 'package:egeon_deck/features/workspace/domain/entities/workspace_draft.dart';
import 'package:egeon_deck/features/workspace/domain/entities/workspace_folder.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_path_picker.dart';
import '../../support/fake_workspace_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/inject_fakes.dart';
import '../../support/overlay_host.dart';

class Env {
  final workspace = FakeWorkspaceRepository();
  final picker = FakePathPicker();
  late BuildContext context;

  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    injectFakes(workspaces: workspace, paths: picker);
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
  }

  Future<void> ask(WidgetTester tester, FormRequest request) async {
    handleForm(context, request);
    await tester.pump();
    await tester.pump();
  }
}

Future<Env> mount(WidgetTester tester) async {
  final env = Env();
  await env.mount(tester);
  return env;
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

void main() {
  group('workspace', () {
    const egeon = '/Users/x/code/egeon';
    const nexus = '/Users/x/code/nexus';
    const pair = WorkspaceDraft(
      name: 'Duck',
      folders: [egeon, nexus],
      multis: [
        MultiDraft(id: 'm1', name: 'junto', folders: [egeon, nexus]),
      ],
    );
    final create = find.widgetWithText(Button, 'Criar workspace');
    final save = find.widgetWithText(Button, 'Salvar');
    bool enabled(WidgetTester tester, Finder button) =>
        tester.widget<Button>(button).onPressed != null;
    Finder key(String value) => find.byKey(ValueKey(value));

    testWidgets('criar: nome, pastas e multi-projeto vão juntos ao core', (
      tester,
    ) async {
      final env = await mount(tester);
      await env.ask(tester, const NewWorkspace());
      expect(find.text('Novo workspace'), findsOneWidget);
      expect(find.text('Novo multi-projeto'), findsNothing);

      tester.testTextInput.enterText('Duck');
      await tester.pump();
      expect(enabled(tester, create), isFalse, reason: 'falta a pasta');

      env.picker.nextFolders = ['$egeon/', nexus, egeon];
      await tester.tap(find.text('Adicionar pastas…'));
      await settle(tester);
      expect(find.text(egeon), findsOneWidget);
      expect(find.text('2 pastas'), findsOneWidget);

      await tester.tap(find.text('Novo multi-projeto'));
      await settle(tester);
      expect(find.text('Marque os projetos do multi-projeto.'), findsOneWidget);
      expect(enabled(tester, create), isFalse);
      // Marcados fora de ordem: vale a ordem das pastas.
      await tester.tap(key('multi-pick-$nexus'));
      await tester.pump();
      await tester.tap(key('multi-pick-$egeon'));
      await tester.pump();
      await tester.tap(key('multi-edit-0'));
      await settle(tester);
      expect(find.text('egeon + nexus'), findsOneWidget);
      expect(env.workspace.multiNames, ['null:$egeon,$nexus']);

      await tester.tap(create);
      await settle(tester);
      final (id, draft) = env.workspace.saved.single;
      expect(id, isNull);
      expect(draft.name, 'Duck');
      expect(draft.folders, [egeon, nexus]);
      expect(draft.multis.single.folders, [egeon, nexus]);
      expect(draft.multis.single.name, 'egeon + nexus');
    });

    testWidgets('sem nome o botão fica desligado', (tester) async {
      final env = await mount(tester);
      await env.ask(tester, const NewWorkspace());
      env.picker.nextFolders = [egeon];
      await tester.tap(find.text('Adicionar pastas…'));
      await settle(tester);
      expect(enabled(tester, create), isFalse);
      await tester.tap(create);
      await settle(tester);
      expect(env.workspace.saved, isEmpty);
      expect(find.text('Novo workspace'), findsOneWidget);
    });

    testWidgets('a linha da pasta diz a branch e as bancadas', (tester) async {
      final env = await mount(tester);
      env.workspace.existing = pair;
      env.workspace.knownFolders = const [
        WorkspaceFolder(
          folder: egeon,
          name: 'Meu Egeon',
          branch: 'main',
          benches: 1,
        ),
      ];
      await env.ask(tester, const EditWorkspace('w1', 'Duck'));
      await settle(tester);
      expect(find.text('Meu Egeon'), findsNWidgets(2), reason: 'linha e chip');
      expect(find.text('main'), findsOneWidget);
      expect(find.text('1 bancada'), findsOneWidget);
      // O core não disse nada da outra: a linha não inventa "sem git".
      expect(find.text('nexus'), findsNWidgets(2));
      expect(find.text('sem git'), findsNothing);

      env.workspace.knownFolders = const [
        WorkspaceFolder(folder: '/solta', name: 'solta'),
        WorkspaceFolder(folder: '/sumiu', name: 'sumiu', exists: false),
      ];
      env.picker.nextFolders = ['/solta', '/sumiu'];
      await tester.tap(find.text('Adicionar pastas…'));
      await settle(tester);
      expect(find.text('sem git'), findsOneWidget);
      expect(find.text('pasta ausente'), findsOneWidget);
      expect(find.text('0 bancadas'), findsNWidgets(2));
      expect(env.workspace.foldersAsked.last, 'w1:$nexus,/solta,/sumiu');
    });

    testWidgets('sem resposta do core sobre as pastas, dá para salvar', (
      tester,
    ) async {
      final env = await mount(tester);
      await env.ask(tester, const NewWorkspace());
      env.workspace.refuse = 'fora do ar';
      tester.testTextInput.enterText('Duck');
      env.picker.nextFolders = [egeon];
      await tester.tap(find.text('Adicionar pastas…'));
      await settle(tester);
      expect(find.text('egeon'), findsOneWidget);
      expect(enabled(tester, create), isTrue);
    });

    testWidgets('editar abre com o que o workspace já tem', (tester) async {
      final env = await mount(tester);
      env.workspace.existing = pair;
      await env.ask(tester, const EditWorkspace('w1', 'Duck'));
      expect(find.text('Editar workspace'), findsOneWidget);
      expect(find.text('Duck'), findsWidgets);
      expect(find.text(egeon), findsOneWidget);
      expect(find.text('junto'), findsOneWidget);
      expect(find.text('As bancadas abertas não mudam.'), findsOneWidget);

      await tester.tap(save);
      await settle(tester);
      expect(env.workspace.log, ['carregar:w1', 'salvar:w1']);
      expect(env.workspace.saved.single.$1, 'w1');
      expect(env.workspace.saved.single.$2.multis.single.id, 'm1');
    });

    testWidgets('o multi-projeto se edita e se tira na própria linha', (
      tester,
    ) async {
      final env = await mount(tester);
      env.workspace.existing = pair;
      await env.ask(tester, const EditWorkspace('w1', 'Duck'));
      await tester.tap(key('multi-edit-0'));
      await settle(tester);
      expect(
        find.textContaining('projects/m1/', findRichText: true),
        findsOneWidget,
      );
      await tester.enterText(key('multi-name'), 'par');
      await tester.pump();
      await tester.tap(key('multi-pick-$nexus'));
      await tester.pump();
      await tester.tap(save);
      await settle(tester);
      final multi = env.workspace.saved.single.$2.multis.single;
      expect((multi.id, multi.name), ('m1', 'par'));
      expect(multi.folders, [egeon]);

      await env.ask(tester, const EditWorkspace('w1', 'Duck'));
      await tester.tap(key('multi-remove-0'));
      await tester.pump();
      await tester.tap(save);
      await settle(tester);
      expect(env.workspace.saved.last.$2.multis, isEmpty);
    });

    testWidgets('tirar uma pasta tira também dos multi-projetos', (
      tester,
    ) async {
      final env = await mount(tester);
      env.workspace.existing = pair;
      await env.ask(tester, const EditWorkspace('w1', 'Duck'));
      await tester.tap(key('remove-$egeon'));
      await tester.pump();
      expect(find.text(egeon), findsNothing);
      expect(find.text('1 pasta'), findsOneWidget);

      await tester.tap(save);
      await settle(tester);
      final draft = env.workspace.saved.single.$2;
      expect(draft.folders, [nexus]);
      expect(draft.multis.single.folders, [nexus]);
    });

    testWidgets('workspace que já estava sem pasta troca de nome', (
      tester,
    ) async {
      final env = await mount(tester);
      await env.ask(tester, const EditWorkspace('w1', 'Duck'));
      await tester.enterText(key('workspace-name'), 'Pato');
      await tester.pump();
      await tester.tap(save);
      await settle(tester);
      expect(env.workspace.saved.single.$2.name, 'Pato');
    });

    testWidgets('tirar a última pasta ao editar diz por que não salva', (
      tester,
    ) async {
      final env = await mount(tester);
      env.workspace.existing = const WorkspaceDraft(
        name: 'Duck',
        folders: [egeon],
      );
      await env.ask(tester, const EditWorkspace('w1', 'Duck'));
      expect(enabled(tester, save), isTrue);
      await tester.tap(key('remove-$egeon'));
      await tester.pump();
      expect(enabled(tester, save), isFalse);
      expect(
        find.text('Adicione ao menos uma pasta para salvar.'),
        findsOneWidget,
      );
    });

    testWidgets('a imagem se troca e se tira pelo ícone', (tester) async {
      final env = await mount(tester);
      env.workspace.existing = const WorkspaceDraft(
        name: 'Duck',
        icon: '/i.png',
        folders: [egeon],
      );
      await env.ask(tester, const EditWorkspace('w1', 'Duck'));
      await tester.tap(key('workspace-icon'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tirar imagem'));
      await tester.pumpAndSettle();
      await tester.tap(save);
      await settle(tester);
      var draft = env.workspace.saved.last.$2;
      expect(draft.clearIcon, isTrue);
      expect(draft.iconSource, isNull);

      await env.ask(tester, const EditWorkspace('w1', 'Duck'));
      env.picker.nextImage = '/nova.png';
      await tester.tap(key('workspace-icon'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trocar imagem…'));
      await tester.pumpAndSettle();
      await tester.tap(save);
      await settle(tester);
      draft = env.workspace.saved.last.$2;
      expect(draft.iconSource, '/nova.png');
      expect(draft.clearIcon, isFalse);
    });

    testWidgets('sem imagem, o ícone abre direto o seletor', (tester) async {
      final env = await mount(tester);
      await env.ask(tester, const NewWorkspace());
      await tester.tap(key('workspace-icon'));
      await settle(tester);
      expect(env.picker.asked, ['imagem']);
    });

    testWidgets('onde se clica, o ponteiro diz', (tester) async {
      final env = await mount(tester);
      await env.ask(tester, const NewWorkspace());
      expectHandOnEveryClickable(tester);
      await tester.tap(find.text('Cancelar'));
      await settle(tester);

      env.workspace.existing = pair;
      await env.ask(tester, const EditWorkspace('w1', 'Duck'));
      await tester.tap(key('multi-edit-0'));
      await settle(tester);
      expectHandOnEveryClickable(tester);
    });
  });

  group('projeto novo', () {
    testWidgets('nome, destino sugerido e git vão ao core', (tester) async {
      final env = await mount(tester);
      env.workspace.parent = '~/code';
      await env.ask(tester, const NewProject('w1', 'Duck'));
      expect(find.text('Novo projeto em "Duck"'), findsOneWidget);
      expect(find.text('~/code'), findsOneWidget);

      tester.testTextInput.enterText('meu-app');
      await tester.pump();
      await tester.tap(find.text('Criar'));
      await settle(tester);
      expect(env.workspace.created, ['meu-app@~/code/true']);
    });

    testWidgets('Escolher… troca o destino e git desmarca', (tester) async {
      final env = await mount(tester);
      await env.ask(tester, const NewProject('w1', 'Duck'));
      env.picker.nextFolder = '/Users/x/projetos';
      await tester.tap(find.text('Escolher…'));
      await settle(tester);
      expect(find.text('/Users/x/projetos'), findsOneWidget);
      expect(env.picker.asked.single, 'pasta@~/code');

      await tester.tap(find.byKey(const ValueKey('git-box')));
      await tester.pump();
      // O checkbox do DS leva o foco ao ser clicado; o nome volta ao campo.
      await tester.tap(find.byType(EditableText).first);
      await tester.pump();
      tester.testTextInput.enterText('app');
      await tester.pump();
      await tester.tap(find.text('Criar'));
      await settle(tester);
      expect(env.workspace.created, ['app@/Users/x/projetos/false']);
    });

    testWidgets(
      'a recusa do core volta ao formulário, com o que foi digitado',
      (tester) async {
        final env = await mount(tester);
        await env.ask(tester, const NewProject('w1', 'Duck'));
        tester.testTextInput.enterText('app/../x');
        await tester.pump();

        env.workspace.refuse = 'O nome não pode ter barra.';
        await tester.tap(find.text('Criar'));
        await settle(tester);
        await tester.pump();
        expect(find.text('O nome não pode ter barra.'), findsOneWidget);
        expect(find.text('app/../x'), findsOneWidget);

        env.workspace.refuse = null;
        tester.testTextInput.enterText('app');
        await tester.pump();
        await tester.tap(find.text('Criar'));
        await settle(tester);
        expect(env.workspace.created, ['app@~/code/true']);
      },
    );

    testWidgets('cancelar não cria nada', (tester) async {
      final env = await mount(tester);
      await env.ask(tester, const NewProject('w1', 'Duck'));
      await tester.tap(find.text('Cancelar'));
      await settle(tester);
      expect(env.workspace.created, isEmpty);
    });
  });
}
