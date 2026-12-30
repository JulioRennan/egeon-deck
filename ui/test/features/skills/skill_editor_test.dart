import 'package:egeon_deck/commons/utils/skill_items.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_document.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skill_drag_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skills_panel_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/page/skills_panel_page.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/skill_markdown_editor.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_skills_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/inject_fakes.dart';
import '../../support/skills_fixtures.dart';

void main() {
  late FakeSkillsRepository repo;

  Future<void> mount(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repo = FakeSkillsRepository(
      board: sampleBoard(),
      documents: {
        'revisao-de-pr': const SkillDocument(
          name: 'revisao-de-pr',
          description: 'Revisa diffs',
          files: [
            SkillFile('checklist.md', '- riscos'),
            SkillFile('SKILL.md', '# Revisão'),
          ],
        ),
        'escrever-testes': const SkillDocument(
          name: 'escrever-testes',
          description: 'Testes primeiro',
          global: true,
          editable: false,
          files: [SkillFile('SKILL.md', '# Testes')],
        ),
      },
    );
    injectFakes(skills: repo);
    final panel = SkillsPanelCubit()..showLibrary();
    final drag = SkillDragCubit();
    addTearDown(panel.close);
    await tester.pumpWidget(
      egHost(
        fill: true,
        size: const Size(1400, 900),
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: panel),
            BlocProvider(create: (_) => drag),
          ],
          child: const Align(
            alignment: Alignment.topRight,
            child: SizedBox(
              height: 840,
              child: SkillsPanelPage(workbenchId: 'b1', benchName: 'deck'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder field(String key) => find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(EditableText),
  );

  testWidgets('nova skill: nome, quando usar, global e o SKILL.md', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('skills-new')));
    await settle(tester);
    await tester.enterText(field('skill-name'), 'migracoes-supabase');
    await tester.pump();
    expect(find.textContaining('/migracoes-supabase'), findsOneWidget);
    await tester.enterText(field('skill-description'), 'Ao criar tabelas');
    await tester.tap(find.byKey(const ValueKey('skill-scope-global')));
    await tester.enterText(field('skill-editor-body'), '# Migrações');
    await tester.pump();
    expectHandOnEveryClickable(tester);
    await tester.tap(find.byKey(const ValueKey('skill-save')));
    await settle(tester);
    final saved = repo.saved.single;
    expect(saved.skill.name, 'migracoes-supabase');
    expect(saved.skill.description, 'Ao criar tabelas');
    expect(saved.skill.global, isTrue);
    expect(saved.skill.files.single.text, '# Migrações');
    expect(skillItems, contains(saved.skill.look?.item), reason: 'já com item');
    expect(saved.previous, isNull);
    expect(find.byKey(const ValueKey('skill-save')), findsNothing);
  });

  testWidgets('editar: SKILL.md primeiro, arquivo novo e renomear', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('skill-revisao-de-pr')));
    await settle(tester);
    expect(find.text('Editar skill'), findsOneWidget);
    expect(find.text('# Revisão'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('skill-add-file')));
    await settle(tester);
    await tester.enterText(find.byType(EditableText).last, 'rls');
    await tester.tap(find.text('Adicionar'));
    await settle(tester);
    expect(find.byKey(const ValueKey('skill-file-rls.md')), findsOneWidget);
    await tester.enterText(field('skill-name'), 'revisar-pr');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('skill-save')));
    await settle(tester);
    final saved = repo.saved.single;
    expect(saved.previous, 'revisao-de-pr');
    expect(saved.skill.files.map((f) => f.path), [
      'SKILL.md',
      'checklist.md',
      'rls.md',
    ]);
  });

  testWidgets('a recusa do core aparece no diálogo, que fica aberto', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('skills-new')));
    await settle(tester);
    await tester.enterText(field('skill-name'), 'revisao-de-pr');
    repo.refuse = "já existe uma skill 'revisao-de-pr'";
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('skill-save')));
    await settle(tester);
    expect(find.text("já existe uma skill 'revisao-de-pr'"), findsOneWidget);
    expect(find.byKey(const ValueKey('skill-save')), findsOneWidget);
  });

  testWidgets('excluir pergunta antes', (tester) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('skill-revisao-de-pr')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('skill-delete')));
    await settle(tester);
    expect(repo.calls, isEmpty);
    await tester.tap(find.text('Excluir').last);
    await settle(tester);
    expect(repo.calls, ['delete revisao-de-pr']);
  });

  testWidgets('importada e do repositório: nome, descrição e origem, sem '
      'skill_read', (tester) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('skill-escrever-testes')));
    await settle(tester);
    expect(find.text('escrever-testes'), findsWidgets);
    expect(find.textContaining('Testes primeiro'), findsWidgets);
    expect(
      find.textContaining('Instalada no Claude, em ~/.claude'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('skill-save')), findsNothing);
    await tester.tap(find.text('OK'));
    await settle(tester);
    tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .jumpTo(400);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('skill-rust-ffi')));
    await settle(tester);
    expect(find.textContaining('Do projeto (.claude/skills)'), findsOneWidget);
    expect(repo.reads, isEmpty);
  });

  testWidgets('editar sem renomear manda previous igual ao nome', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('skill-revisao-de-pr')));
    await settle(tester);
    await tester.enterText(field('skill-description'), 'Revisa diffs e PRs');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('skill-save')));
    await settle(tester);
    final saved = repo.saved.single;
    expect(saved.skill.name, 'revisao-de-pr');
    expect(saved.previous, 'revisao-de-pr');
    expect(saved.skill.description, 'Revisa diffs e PRs');
    expect(saved.skill.look, isNull, reason: 'o item não foi trocado');
  });

  testWidgets('trocar o item no editor vai junto ao salvar', (tester) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('skill-revisao-de-pr')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('skill-item')));
    await settle(tester);
    await tester.enterText(field('item-search'), 'lupa');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('item-lupa')));
    await tester.tap(find.byKey(const ValueKey('tint-sand')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('item-use')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('skill-save')));
    await settle(tester);
    expect(repo.saved.single.skill.look?.toMap(), {
      'item': 'lupa',
      'color': 'sand',
    });
  });

  testWidgets('skill que o core não acha: o motivo, e só OK', (tester) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('skill-release-macos')));
    await settle(tester);
    expect(find.text('Não deu para abrir a skill'), findsOneWidget);
    expect(find.text("skill desconhecida 'release-macos'"), findsOneWidget);
  });

  testWidgets('o editor pinta o cabeçalho, o título e o código', (
    tester,
  ) async {
    final controller = SkillMarkdownController(
      text: '---\nname: x\n---\n# Título\nrode `cargo test` antes',
    );
    addTearDown(controller.dispose);
    late TextSpan span;
    late EgeonColors c;
    await tester.pumpWidget(
      egHost(
        Builder(
          builder: (context) {
            c = context.eg;
            span = controller.buildTextSpan(
              context: context,
              withComposing: false,
            );
            return const SizedBox();
          },
        ),
      ),
    );
    Color? colorOf(String text) => span.children!
        .whereType<TextSpan>()
        .firstWhere((s) => s.text == text)
        .style
        ?.color;
    expect(span.toPlainText(), controller.text);
    expect(colorOf('---'), c.textMuted);
    expect(colorOf('name:'), c.accent);
    expect(colorOf('`cargo test`'), c.idJade);
    final title = span.children!.whereType<TextSpan>().firstWhere(
      (s) => s.text == '# Título',
    );
    expect(title.style?.fontWeight, isNull, reason: 'o título não engrossa');
  });
}
