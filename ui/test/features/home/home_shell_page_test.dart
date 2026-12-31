import 'package:egeon_deck/features/home/presentation/widgets/terminal_dock.dart';
import 'package:egeon_deck/theme/egeon_tokens.dart';
import 'package:egeon_deck/commons/widgets/eg/glass_surface.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:egeon_deck/commons/utils/app_shortcut.dart';
import 'package:egeon_deck/core/adapters/app_windows.dart';
import 'package:egeon_deck/commons/widgets/form_kit.dart';

import 'package:egeon_deck/commons/utils/bench_identity.dart';
import 'package:egeon_deck/commons/widgets/eg/menu.dart';
import 'package:egeon_deck/commons/widgets/eg/toast.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/adapters/window_frame.dart';
import 'package:egeon_deck/core/domain/entities/view_mode.dart';
import 'package:egeon_deck/core/domain/entities/workbench.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/core/domain/entities/activity_summary.dart';
import 'package:egeon_deck/features/chat/domain/entities/dictation.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/voice/domain/entities/voice_conversation.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/presentation/page/duo_page.dart';
import 'package:egeon_deck/features/duo/presentation/widgets/duo_bench_face.dart';
import 'package:egeon_deck/features/sidebar/domain/entities/sidebar_tree.dart';
import 'package:egeon_deck/features/template/domain/entities/template_board.dart';
import 'package:egeon_deck/features/template/presentation/page/template_page.dart';
import 'package:egeon_deck/features/library/presentation/widgets/library_panel.dart';
import 'package:egeon_deck/features/skills/presentation/page/skills_panel_page.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_probe.dart'
    hide WindowFrame;
import 'package:egeon_client/features/canvas/domain/entities/canvas_probe.dart'
    as canvas
    show WindowFrame;
import 'package:egeon_deck/features/chat/presentation/page/chat_page.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_composer.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_tool.dart';
import 'package:egeon_deck/features/canvas/presentation/widgets/canvas_bench_actions.dart';
import 'package:egeon_deck/features/canvas/presentation/widgets/canvas_toolbar.dart';
import 'package:egeon_deck/features/usage/presentation/widgets/rolling_text.dart';
import 'package:egeon_client/features/usage/domain/usecase/watch_usage.dart';
import 'package:egeon_deck/features/usage/presentation/cubit/usage_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:egeon_deck/features/goto/presentation/widgets/goto_palette.dart';
import 'package:egeon_deck/features/home/domain/entities/shell_snapshot.dart';
import 'package:egeon_deck/features/home/domain/entities/ui_request.dart';
import 'package:egeon_deck/features/home/presentation/forms/form_request.dart';
import 'package:egeon_deck/features/home/presentation/page/home_shell_page.dart';
import 'package:egeon_deck/features/home/presentation/widgets/panel_toggles.dart';
import 'package:egeon_deck/features/home/presentation/widgets/bench_division.dart';
import 'package:egeon_deck/features/sidebar/presentation/widgets/bench_card.dart';
import 'package:egeon_deck/features/home/presentation/widgets/bench_rail.dart';
import 'package:egeon_deck/features/home/presentation/widgets/root_layout.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:egeon_deck/features/home/presentation/widgets/top_bar.dart';
import 'package:egeon_deck/commons/widgets/shell_layers.dart';
import 'package:egeon_deck/commons/widgets/eg/talk_button.dart';
import 'package:egeon_deck/core/domain/entities/workbench_clock.dart';
import 'package:egeon_client/features/usage/domain/entities/usage_view.dart';
import 'package:egeon_deck/features/usage/presentation/widgets/usage_chip.dart';
import 'package:egeon_deck/features/update/domain/entities/app_snapshot.dart';
import 'package:egeon_deck/features/sidebar/presentation/widgets/sidebar_panel.dart';
import 'package:egeon_deck/features/sidebar/domain/entities/sidebar_tab.dart';
import 'package:egeon_deck/features/tabs/domain/entities/workbench_tab.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:egeon_deck/features/home/presentation/cubit/terminal_dock_cubit.dart';
import 'package:egeon_deck/core/domain/entities/bench_panels.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/preview/presentation/widgets/preview_window.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fake_agent_repository.dart';
import '../../support/fake_dictation_repository.dart';
import '../../support/fake_duo_repository.dart';
import '../../support/fake_voice_repository.dart';
import '../../support/fake_files_repository.dart';
import '../../support/files_fixtures.dart';

import '../../support/fake_chat_repository.dart';
import '../../support/fake_terminal_repository.dart';
import '../../support/fake_shell_repository.dart';
import '../../support/fake_sidebar_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/inject_fakes.dart';
import '../../support/fake_app_repository.dart';
import '../../support/fake_menu.dart';
import '../../support/fake_processes_repository.dart';
import '../../support/fake_usage_repository.dart';
import '../../support/fake_tabs_repository.dart';
import '../../support/fake_template_repository.dart';
import '../../support/fake_ui_request_repository.dart';
import '../../support/duo_fixtures.dart';
import '../../support/eg_host.dart';
import '../../support/sidebar_fixtures.dart';
import '../../support/sidebar_fixtures.dart' as sidebar show bench;

import 'package:egeon_deck/features/chat/domain/entities/chat_room.dart';

const bench = Workbench(
  id: 'b1',
  name: 'deck',
  path: '~/code/deck',
  color: 'blue',
);

class _FixedWindow implements WindowFrameSource {
  const _FixedWindow();

  @override
  Future<WindowFrame> read() async => const WindowFrame(
    x: 10,
    y: 20,
    width: 1000,
    height: 800,
    screenHeight: 1000,
  );
}

class _FakeActivator implements WindowActivator {
  var calls = 0;

  @override
  Future<void> activate() async => calls++;
}

class Shell {
  Shell({
    this.content,
    this.chat,
    this.files,
    FakeFilesRepository? filesRepo,
    FakeDuoRepository? duo,
  }) : filesRepo = filesRepo ?? FakeFilesRepository(),
       duo = duo ?? FakeDuoRepository() {
    injectFakes(
      duo: this.duo,
      voice: voice,
      dictation: dictation,
      files: this.filesRepo,
      shell: shell,
      sidebar: sidebar,
      tabs: tabs,
      uiRequests: requests,
      app: app,
      usage: usage,
      processes: FakeProcessesRepository(const []),
      menu: menu,
      clipboard: clipboard,
      windows: windows,
      chat: chatRepository,
      terminals: FakeTerminalRepository(),
      agent: (_) => FakeAgentRepository(),
      templates: templates,
    );
  }

  final voice = FakeVoiceRepository();
  final dictation = FakeDictationRepository();
  final templates = FakeTemplateRepository();
  final chatRepository = FakeChatRepository();

  final menu = FakeMenuRepository('deck/claude\ndeck/sh');
  final clipboard = FakeClipboard();
  final windows = FakeAppWindows();

  /// O que ocupa o lugar do canvas; sem isso, um texto.
  final Widget? content;

  /// O modo Arquivos (a tela inteira); sem isso, a casca não o oferece.
  final Widget Function()? files;
  final FakeFilesRepository filesRepo;
  final FakeDuoRepository duo;

  /// O que ocupa o lugar do chat, com a coluna das bancadas que a casca
  /// entrega; sem isso, a coluna e um texto.
  final Widget Function()? chat;

  final shell = FakeShellRepository();
  final sidebar = FakeSidebarRepository();
  final tabs = FakeTabsRepository();
  final requests = FakeUiRequestRepository();
  final app = FakeAppRepository();
  final activator = _FakeActivator();
  final usage = FakeUsageRepository();
  final menus = <String>[];
  final pngs = <String, Uint8List>{};
  final forms = <FormRequest>[];

  Widget build({Size size = const Size(1000, 800)}) => egHost(
    size: size,
    fill: true,
    HomeShellPage(
      canvas: (_, _) =>
          content ??
          const Focus(
            autofocus: true,
            child: Text('CANVAS', key: ValueKey('canvas')),
          ),
      chat: (_, _) => chat?.call() ?? const Text('CHAT', key: ValueKey('chat')),
      files: (_, _) =>
          files?.call() ?? const Text('ARQUIVOS', key: ValueKey('files-full')),
      onForm: (_, request) => forms.add(request),
      window: const _FixedWindow(),
      activator: activator,
      writePng: (path, png) async => pngs[path] = png,
    ),
  );

  Future<void> show(WidgetTester tester, ShellSnapshot state) async {
    shell.push(state);
    sidebar.push(sampleTree());
    await tester.pump();
    await tester.pump();
  }
}

/// Deixa a gaveta terminar de abrir ou fechar: a animação de 200 ms só começa
/// no primeiro quadro, e a troca do AnimatedSwitcher acaba num quadro a mais.
Future<void> settleDrawer(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}

/// Abre a gaveta de bancadas pelo botão do trilho e espera os 200 ms.
Future<void> openDrawer(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Abrir o menu'));
  await settleDrawer(tester);
}

/// Monta a casca. Com [drawer] (o padrão) a gaveta já está aberta, que é onde
/// a barra lateral mora; sem ele, só o trilho. No chat não há gaveta: a barra
/// mora na coluna do chat.
Future<Shell> mount(
  WidgetTester tester, [
  ShellSnapshot? state,
  bool drawer = true,
]) async {
  tester.view.physicalSize = const Size(1000, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Há teste que monta a casca mais de uma vez: cada uma com o seu registro.
  await Injector.reset();
  final s = Shell();
  await tester.pumpWidget(s.build());
  await s.show(tester, state ?? const ShellSnapshot(bench: bench));
  if (drawer && state?.bench?.view != ViewMode.chat) await openDrawer(tester);
  return s;
}

Workbench _bench(String id) => Workbench(id: id, name: id, path: '~');

/// A casca com três abas, a do meio na frente.
Future<Shell> withTabs(WidgetTester tester, {bool drawer = true}) async {
  final s = await mount(tester, null, drawer);
  s.tabs.push([
    const WorkbenchTab(id: 'a', name: 'a'),
    const WorkbenchTab(id: 'b', name: 'b', isActive: true),
    const WorkbenchTab(id: 'c', name: 'c'),
  ]);
  await tester.pump();
  await tester.pump();
  return s;
}

/// O que a casca mandou ao AppKit pelo canal de menu, uma entrada por envio.
final menuCalls = <String>[];

/// O último menu mandado, como o AppKit o recebe.
Object? menuSent;

/// O item de menu com [label], em qualquer nível.
Map<Object?, Object?>? menuItem(Object? node, String label) {
  if (node is Map) {
    if (node['label'] == label) return node;
    for (final value in node.values) {
      final found = menuItem(value, label);
      if (found != null) return found;
    }
  } else if (node is List) {
    for (final value in node) {
      final found = menuItem(value, label);
      if (found != null) return found;
    }
  }
  return null;
}

/// O AppKit avisando que o item foi escolhido — pelo clique ou pelo key
/// equivalent, sem passar pelo foco da Flutter.
Future<void> chooseMenu(WidgetTester tester, String label) async {
  final id = menuItem(menuSent, label)!['id'];
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.menu.name,
    SystemChannels.menu.codec.encodeMethodCall(
      MethodCall('Menu.selectedCallback', id),
    ),
    (_) {},
  );
  await tester.pump();
  await tester.pump();
}

/// Os painéis abertos que a UI mandou, em ordem.
List<List<PanelKind>> opened(Shell s) => [
  for (final p in s.shell.panels) p.$2.open,
];

void main() {
  // O privado está guardado na tela (decisão 68); os testes dele seguem.
  setUp(() => privateRooms = true);
  tearDown(() => privateRooms = false);
  setUp(() {
    menuCalls.clear();
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.menu, (call) async {
          if (call.method == 'Menu.setMenus') {
            menuCalls.add('${call.arguments}');
            menuSent = call.arguments;
          }
          return null;
        });
  });
  tearDown(
    () => TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.menu, null),
  );

  // Porte de WorkbenchShellLayoutTests.swift: a barra de cima é a faixa da
  // titlebar, corre de borda a borda em todo modo; só o conteúdo cede.
  testWidgets('a barra corre de borda a borda em todo modo', (tester) async {
    for (final mode in ViewMode.values) {
      final s = await mount(
        tester,
        ShellSnapshot(
          bench: Workbench(id: 'b1', name: 'deck', path: '~', view: mode),
        ),
      );
      expect(
        tester.getRect(find.byType(TopBar)),
        const Rect.fromLTWH(0, 0, 1000, TopBar.height),
        reason: 'modo ${mode.wire}',
      );
      expect(s.shell.watchers, 2);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('o conteúdo começa depois da barra lateral, aberta ou não', (
    tester,
  ) async {
    await mount(
      tester,
      const ShellSnapshot(
        bench: Workbench(
          id: 'b',
          name: 'd',
          path: '~',
          panels: BenchPanels(open: [PanelKind.chat]),
        ),
      ),
    );
    // Aberta, a coluna fixa empurra as bancadas.
    final chat = tester.getRect(find.byKey(const ValueKey('shell-content')));
    expect(
      chat,
      const Rect.fromLTRB(RootLayout.sidebarColumn, TopBar.height, 1000, 800),
    );
    expect(find.byType(BenchRail), findsNothing, reason: 'no lugar dele');
    expect(find.byKey(const ValueKey('canvas')), findsNothing);

    // Recolhida, só o trilho.
    await tester.pumpWidget(const SizedBox());
    await mount(tester, null, false);
    final canvas = tester.getRect(find.byKey(const ValueKey('shell-content')));
    expect(canvas.left, RootLayout.railColumn);
    expect(find.byType(BenchRail), findsOneWidget);
    expect(canvas.top, TopBar.height, reason: 'encosta na faixa de cima');
    expect(find.byKey(const ValueKey('canvas')), findsOneWidget);
  });

  testWidgets('o ícone do Chat abre o painel e a trilha diz a bancada', (
    tester,
  ) async {
    final s = await mount(tester);
    expect(
      find.descendant(of: find.byType(TopBar), matching: find.text('deck')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('panel-toggle-chat')));
    await tester.pump();
    expect(opened(s).single, [
      PanelKind.chat,
    ], reason: 'o clique troca; pôr ao lado é pelo arrasto');
  });

  testWidgets(
    'o painel do terminal: faixa e ⌃` com o chat aberto, não só no canvas',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await Injector.reset();
      final s = Shell(
        chat: () => const Focus(
          autofocus: true,
          child: TerminalDock(child: SizedBox.expand()),
        ),
      );
      await tester.pumpWidget(s.build());
      await s.show(tester, const ShellSnapshot(bench: bench));
      const button = ValueKey('terminal-dock-button');
      expect(find.byKey(button), findsNothing);
      Future<void> ctrlBackquote() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.backquote);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
      }

      await ctrlBackquote();
      const chat = Workbench(
        id: 'b1',
        name: 'deck',
        path: '~',
        panels: BenchPanels(open: [PanelKind.chat]),
      );
      await s.show(tester, const ShellSnapshot(bench: chat));
      expect(find.byKey(button), findsOneWidget);
      final dock = BlocProvider.of<TerminalDockCubit>(
        tester.element(find.byKey(button)),
        listen: false,
      );
      expect(
        dock.state,
        isA<TerminalDockClosed>(),
        reason: 'o ⌃` no canvas não abriu o painel',
      );

      await ctrlBackquote();
      expect(dock.state, isNot(isA<TerminalDockClosed>()));
      await tester.tap(find.byKey(button));
      await tester.pump();
      expect(dock.state, isA<TerminalDockClosed>());

      // De volta ao canvas, a faixa sai do rodapé.
      await s.show(tester, const ShellSnapshot(bench: bench));
      expect(find.byKey(button), findsNothing);
    },
  );

  testWidgets('a trilha mostra projeto / bancada, e a bancada na cor dela', (
    tester,
  ) async {
    await mount(tester, const ShellSnapshot(bench: bench, projectName: 'loja'));
    expect(find.text('loja'), findsWidgets);
    final name = tester.widget<Text>(
      find.descendant(of: find.byType(TopBar), matching: find.text('deck')),
    );
    expect(name.style!.fontWeight, FontWeight.w600);
    expect(name.style!.color, BenchIdentity.of('blue').color(EgeonColors.dark));
  });

  group('a gaveta de bancadas', () {
    testWidgets('começa fechada: só o trilho de bancadas', (tester) async {
      await mount(tester, null, false);
      expect(find.byType(SidebarPanel), findsNothing);
      expect(find.byType(BenchRail), findsOneWidget);
      final frame = tester.getRect(find.byKey(const ValueKey('shell-content')));
      expect(frame.left, RootLayout.railColumn);
      final keys = tester.getRect(find.bySemanticsLabel('Abrir o menu'));
      expect(
        keys.left,
        greaterThanOrEqualTo(RootLayout.canvasInset),
        reason: 'o trilho flutua dentro do canvas',
      );
    });

    testWidgets('o botão do trilho abre a coluna, que empurra as bancadas', (
      tester,
    ) async {
      await mount(tester, null, false);
      await openDrawer(tester);
      expect(find.byType(SidebarPanel), findsOneWidget);
      expect(find.byType(BenchRail), findsNothing, reason: 'no lugar dele');
      final column = tester.getRect(
        find.byKey(const ValueKey('sidebar-column')),
      );
      expect(column.left, 0);
      expect(column.width, RootLayout.sidebarColumn);
      final content = tester.getRect(
        find.byKey(const ValueKey('shell-content')),
      );
      expect(content.left, RootLayout.sidebarColumn, reason: 'empurra');
      expect(find.byType(BenchCard), findsWidgets, reason: 'tipo chat');
    });

    testWidgets('as skills ficam à esquerda: o botão do trilho abre a coluna '
        'delas, que empurra as bancadas', (tester) async {
      await mount(tester, null, false);
      expect(find.byKey(const ValueKey('side-column')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('menu-skills')));
      await tester.pump();
      await tester.pump();
      final column = tester.getRect(find.byKey(const ValueKey('side-column')));
      expect(column.left, RootLayout.railColumn);
      final content = tester.getRect(
        find.byKey(const ValueKey('shell-content')),
      );
      expect(
        content.left,
        greaterThanOrEqualTo(column.right),
        reason: 'empurra',
      );
      await tester.tap(find.byKey(const ValueKey('menu-skills')));
      await tester.pump();
      expect(find.byKey(const ValueKey('side-column')), findsNothing);
    });

    testWidgets('ao lado do trilho, um painel por vez: skills e barra lateral '
        'se fecham uma à outra', (tester) async {
      await mount(tester, null, false);
      await tester.tap(find.byKey(const ValueKey('menu-skills')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('side-column')), findsOneWidget);
      await openDrawer(tester);
      expect(find.byType(SidebarPanel), findsOneWidget);
      expect(find.byKey(const ValueKey('side-column')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('menu-skills')));
      await settleDrawer(tester);
      expect(find.byKey(const ValueKey('side-column')), findsOneWidget);
      expect(find.byType(SidebarPanel), findsNothing);
    });

    testWidgets('componentes e templates abrem pelo trilho, um painel por vez, '
        'e empurram as bancadas', (tester) async {
      await mount(tester, null, false);
      Finder rail(String key) => find.byKey(ValueKey('menu-$key'));
      await tester.tap(rail('components'));
      await settleDrawer(tester);
      expect(find.text('Componentes'), findsOneWidget);
      final column = tester.getRect(find.byKey(const ValueKey('side-column')));
      final content = tester.getRect(
        find.byKey(const ValueKey('shell-content')),
      );
      expect(content.left, greaterThanOrEqualTo(column.right));

      await tester.tap(rail('templates'));
      await settleDrawer(tester);
      expect(find.text('Templates'), findsOneWidget);
      expect(find.text('Componentes'), findsNothing);

      await tester.tap(rail('skills'));
      await settleDrawer(tester);
      expect(find.byType(LibraryPanel), findsNothing);
      expect(find.byType(SkillsPanelPage), findsOneWidget);

      await tester.tap(rail('components'));
      await settleDrawer(tester);
      expect(find.byType(SkillsPanelPage), findsNothing);
      expect(find.byType(LibraryPanel), findsOneWidget);

      await openDrawer(tester);
      expect(find.byType(SidebarPanel), findsOneWidget);
      expect(find.byType(LibraryPanel), findsNothing);

      await tester.tap(rail('components'));
      await settleDrawer(tester);
      expect(find.byType(SidebarPanel), findsNothing);
      await tester.tap(rail('components'));
      await settleDrawer(tester);
      expect(find.byKey(const ValueKey('side-column')), findsNothing);
    });

    group('com um template na tela', () {
      const other = Workbench(id: 'b2', name: 'outra', path: '~');
      Finder rail(String key) => find.byKey(ValueKey('menu-$key'));

      Future<void> settle(WidgetTester tester) async {
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
      }

      Future<Shell> open(WidgetTester tester, {bool dirty = false}) async {
        final s = await withTabs(tester, drawer: false);
        s.templates.board = TemplateBoard(
          name: 'dupla',
          dirty: dirty,
          nodes: const [
            TemplateNode(
              id: 'dev',
              kind: NodeKind.shell,
              frame: Rect.fromLTWH(0, 0, 720, 460),
            ),
          ],
        );
        await tester.tap(rail('templates'));
        await settleDrawer(tester);
        await tester.tap(find.byKey(const ValueKey('library-new')));
        await settle(tester);
        return s;
      }

      testWidgets('ele toma o lugar da bancada, com os componentes ao lado', (
        tester,
      ) async {
        final s = await open(tester);
        expect(find.byType(TemplatePage), findsOneWidget);
        expect(find.byKey(const ValueKey('canvas')), findsNothing);
        expect(find.byType(PanelToggles), findsNothing);
        expect(rail('skills'), findsNothing);
        expect(find.text('Componentes'), findsOneWidget);

        await tester.tap(find.text('Criar template'));
        await settle(tester);
        expect(find.text('Templates'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Fechar o template'));
        await settle(tester);
        expect(find.byType(TemplatePage), findsNothing);
        expect(find.byKey(const ValueKey('canvas')), findsOneWidget);
        expect(s.templates.calls, ['open', 'save', 'close draft-1']);
      });

      testWidgets('⌘W sai dele e não fecha a bancada de trás', (tester) async {
        final s = await open(tester);
        await chooseMenu(tester, 'Fechar a aba');
        await settle(tester);
        expect(find.byType(TemplatePage), findsNothing);
        expect(s.tabs.closed, isEmpty);
      });

      testWidgets('ir para uma bancada pergunta pelo que não foi salvo', (
        tester,
      ) async {
        final s = await open(tester, dirty: true);
        await chooseMenu(tester, 'Aba à direita');
        await settle(tester);
        expect(find.text('Sair sem salvar o template?'), findsOneWidget);
        await tester.tap(find.text('Cancelar').last);
        await settle(tester);
        expect(s.tabs.picked, isEmpty);
        expect(find.byType(TemplatePage), findsOneWidget);

        await chooseMenu(tester, 'Aba à direita');
        await settle(tester);
        await tester.tap(find.text('Descartar'));
        await settle(tester);
        expect(s.tabs.picked, ['c']);
        expect(find.byType(TemplatePage), findsNothing);
      });

      testWidgets('a notificação do Duo pergunta pelo que não foi salvo', (
        tester,
      ) async {
        final s = await open(tester, dirty: true);
        s.duo.push([duoWith()]);
        await settle(tester);
        s.requests.openDuo('egeon');
        await settle(tester);
        expect(find.text('Sair sem salvar o template?'), findsOneWidget);
        await tester.tap(find.text('Cancelar').last);
        await settle(tester);
        expect(find.byType(DuoPage), findsNothing);
        expect(find.byType(TemplatePage), findsOneWidget);

        s.requests.openDuo('egeon');
        await settle(tester);
        await tester.tap(find.text('Descartar'));
        await settle(tester);
        expect(find.byType(TemplatePage), findsNothing);
        expect(find.byType(DuoPage), findsOneWidget);
      });

      testWidgets('clicar na bancada que já estava atrás volta para ela', (
        tester,
      ) async {
        final s = await open(tester);
        await openDrawer(tester);
        await tester.tap(find.text('deck').last);
        await settle(tester);
        expect(s.sidebar.selected, isNotEmpty);
        expect(find.byType(TemplatePage), findsNothing);
      });

      testWidgets('uma bancada que o core põe à frente também sai dele', (
        tester,
      ) async {
        final s = await open(tester);
        await s.show(tester, const ShellSnapshot(bench: other));
        await settle(tester);
        expect(find.byType(TemplatePage), findsNothing);
      });
    });

    testWidgets('escolher outra bancada deixa a gaveta aberta', (tester) async {
      final s = await mount(tester);
      await s.show(
        tester,
        const ShellSnapshot(
          bench: Workbench(id: 'b2', name: 'outra', path: '~'),
        ),
      );
      await settleDrawer(tester);
      expect(find.byType(SidebarPanel), findsOneWidget);
    });

    testWidgets('o último botão da linha do topo recolhe a gaveta', (
      tester,
    ) async {
      await mount(tester);
      await tester.tap(find.bySemanticsLabel('Recolher o menu'));
      await settleDrawer(tester);
      expect(find.byType(SidebarPanel), findsNothing);
    });

    testWidgets('o ⌘/ fecha a gaveta, e ela reabre', (tester) async {
      await mount(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await settleDrawer(tester);
      expect(find.byType(SidebarPanel), findsNothing);
      await tester.tap(find.bySemanticsLabel('Abrir o menu'));
      await settleDrawer(tester);
      expect(find.byType(SidebarPanel), findsOneWidget);
    });

    testWidgets('no macOS não há ☰: o menu é a barra do sistema', (
      tester,
    ) async {
      await mount(tester);
      expect(find.bySemanticsLabel('Menu do app'), findsNothing);
    });

    testWidgets('fora do macOS o ☰ do cabeçalho abre o menu do app', (
      tester,
    ) async {
      debugUsesCommandKey = false;
      addTearDown(() => debugUsesCommandKey = true);
      await mount(tester);
      await tester.tap(find.bySemanticsLabel('Menu do app'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Processos…'), findsOneWidget);
      expect(find.text('Ctrl+Shift+P'), findsOneWidget);
      expect(find.text('Limpar órfãos automaticamente'), findsOneWidget);
      expect(find.text('Fechar a aba'), findsOneWidget);
      expect(find.text('Ctrl+Shift+W'), findsOneWidget);
      expect(find.text('Ver como chat'), findsOneWidget);
      expect(find.text('Ver os arquivos'), findsOneWidget);
      expect(find.text('Aproximar'), findsOneWidget);
      expect(find.text('Ctrl+Tab'), findsOneWidget);
      expect(find.text('Ctrl+Shift+Tab'), findsOneWidget);
      expect(
        find.text('Ctrl+Shift+='),
        findsNothing,
        reason: 'sem atalho de zoom fora do macOS',
      );
    });
  });

  group('o Ir para… na casca', () {
    Future<void> press(
      WidgetTester tester,
      LogicalKeyboardKey modifier,
      LogicalKeyboardKey key,
    ) async {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(modifier);
      await settleDrawer(tester);
    }

    for (final mode in ViewMode.values) {
      testWidgets('⌘K abre no ${mode.wire}, e o ⌘K de novo fecha', (
        tester,
      ) async {
        await mount(
          tester,
          ShellSnapshot(
            bench: Workbench(id: 'b', name: 'd', path: '~', view: mode),
          ),
          false,
        );
        await press(
          tester,
          LogicalKeyboardKey.metaLeft,
          LogicalKeyboardKey.keyK,
        );
        expect(find.byType(GotoPalette), findsOneWidget);
        expect(
          find.byType(SidebarPanel),
          findsNothing,
          reason: 'não abre a gaveta',
        );
        await press(
          tester,
          LogicalKeyboardKey.metaLeft,
          LogicalKeyboardKey.keyK,
        );
        expect(find.byType(GotoPalette), findsNothing);
      });
    }

    testWidgets('Esc devolve o teclado a quem o tinha', (tester) async {
      await mount(tester, null, false);
      final before = FocusManager.instance.primaryFocus;
      await press(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.keyK);
      expect(FocusManager.instance.primaryFocus, isNot(before));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settleDrawer(tester);
      expect(find.byType(GotoPalette), findsNothing);
      expect(FocusManager.instance.primaryFocus, before);
    });

    testWidgets('a trilha e o item do menu abrem uma só', (tester) async {
      await mount(tester, null, false);
      await chooseMenu(tester, 'Ir para…');
      await chooseMenu(tester, 'Ir para…');
      expect(find.byType(GotoPalette), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settleDrawer(tester);
      await tester.tap(find.byType(Breadcrumb));
      await settleDrawer(tester);
      expect(find.byType(GotoPalette), findsOneWidget);
      expect(find.byType(SidebarPanel), findsNothing, reason: 'sem gaveta');
    });

    testWidgets('fora do macOS é o Ctrl+K', (tester) async {
      debugUsesCommandKey = false;
      addTearDown(() => debugUsesCommandKey = true);
      await mount(tester, null, false);
      await press(
        tester,
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.keyK,
      );
      expect(find.byType(GotoPalette), findsOneWidget);
    });
  });

  group('o trilho de bancadas na casca', () {
    testWidgets('mostra as abas abertas e troca de bancada pelo clique', (
      tester,
    ) async {
      final s = await withTabs(tester, drawer: false);
      final rail = find.byType(BenchRail);
      expect(
        find.descendant(of: rail, matching: find.text('A')),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(of: rail, matching: find.text('C')).first,
      );
      expect(s.tabs.picked, ['c']);
    });

    testWidgets('com o menu aberto, o + de Suas bancadas pede o formulário', (
      tester,
    ) async {
      final s = await mount(tester);
      await tester.tap(find.bySemanticsLabel('Nova bancada'));
      expect(s.forms.single, isA<NewBench>());
    });
  });

  group('os Duos na casca', () {
    Finder key(String key) => find.byKey(ValueKey(key));

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    /// Três abas, a do meio na frente; a `c` é da tarefa do Duo.
    Future<Shell> open(
      WidgetTester tester, {
      DuoJobState state = DuoJobState.working,
      List<Duo>? duos,
      String front = 'b',
      ActivitySummary mine = ActivitySummary.none,
    }) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await Injector.reset();
      final s = Shell(
        duo: FakeDuoRepository(
          duos:
              duos ??
              [
                duoWith(
                  jobs: [
                    jobWith(
                      'chat',
                      title: 'Chat rápido',
                      state: state,
                      workbench: 'c',
                    ),
                  ],
                ),
              ],
          organization: duoOrganization([duoBench('c', 'cedro')]),
        ),
      );
      await tester.pumpWidget(s.build(size: const Size(1400, 900)));
      await s.show(tester, ShellSnapshot(bench: _bench(front)));
      s.tabs.push([
        WorkbenchTab(id: 'a', name: 'alfa', summary: mine),
        WorkbenchTab(id: 'b', name: 'beta', isActive: front == 'b'),
        WorkbenchTab(id: 'c', name: 'cedro', isActive: front == 'c'),
      ]);
      await settle(tester);
      return s;
    }

    testWidgets('ele toma o lugar da bancada, e escolher uma volta a ela', (
      tester,
    ) async {
      final s = await open(tester);
      await tester.tap(key('rail-duo-egeon'));
      await settle(tester);
      expect(find.byType(DuoPage), findsOneWidget);
      expect(find.byKey(const ValueKey('canvas')), findsNothing);
      expect(find.byType(PanelToggles), findsNothing);
      expect(key('menu-skills'), findsNothing, reason: 'são as da bancada');

      await tester.tap(
        find.descendant(of: find.byType(BenchRail), matching: find.text('Al')),
      );
      await settle(tester);
      expect(s.tabs.picked, ['a']);
      expect(find.byType(DuoPage), findsNothing);
      expect(find.byKey(const ValueKey('canvas')), findsOneWidget);
    });

    group('a voz', () {
      const partner = VoiceWithDuo(id: 'egeon', name: 'Egeon');
      VoiceConversation talk({
        VoiceWith partner = partner,
        VoicePhase phase = VoicePhase.listening,
      }) => VoiceConversation(
        partner: partner,
        phase: phase,
        voice: 'female',
        options: const [
          VoiceOption(value: 'female', label: 'Feminina'),
          VoiceOption(value: 'male', label: 'Masculina'),
        ],
      );

      Future<Shell> talkable(WidgetTester tester) async {
        final s = await open(tester);
        await tester.tap(key('rail-duo-egeon'));
        await settle(tester);
        expect(key('duo-talk'), findsNothing, reason: 'sem a voz instalada');
        expect(key('composer-dictate'), findsNothing);
        s.dictation.push(null);
        await settle(tester);
        return s;
      }

      String typed(WidgetTester tester) => tester
          .widget<EditableText>(
            find.descendant(
              of: key('duo-composer'),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text;

      testWidgets('conversa com ele pelas mesmas peças do chat', (
        tester,
      ) async {
        final s = await talkable(tester);
        // O mesmo botão do chat, e um só.
        expect(find.byType(TalkButton), findsOneWidget);
        await tester.tap(key('duo-talk'));
        s.voice.push(talk());
        await settle(tester);
        expect(key('voice-stage'), findsOneWidget);
        expect(key('voice-float'), findsNothing, reason: 'já está à vista');
        expect(key('duo-talk'), findsNothing);
        expect(key('composer-dictate'), findsNothing);

        await tester.tap(key('voice-mute'));
        await tester.tap(key('duo-voice-menu'));
        await settle(tester);
        await tester.tap(find.text('Voz masculina'));
        await settle(tester);
        s.voice.push(talk(phase: VoicePhase.speaking));
        await settle(tester);
        await tester.tap(key('voice-interrupt'));
        await tester.tap(key('voice-close'));
        s.voice.push(null);
        await settle(tester);
        expect(s.voice.sent, [
          'start duo egeon',
          'mute true',
          'voice male',
          'interrupt',
          'stop',
        ]);
        expect(key('duo-talk'), findsOneWidget);
      });

      testWidgets('fora da tela dele a esfera segue à vista', (tester) async {
        final s = await talkable(tester);
        s.voice.push(talk());
        await settle(tester);
        await tester.tap(
          find.descendant(
            of: find.byType(BenchRail),
            matching: find.text('Al'),
          ),
        );
        await settle(tester);
        await settle(tester);
        expect(key('voice-float'), findsOneWidget);
        await tester.tap(key('rail-duo-egeon'));
        await settle(tester);
        await settle(tester);
        expect(key('voice-float'), findsNothing);
        expect(key('voice-stage'), findsOneWidget);
      });

      testWidgets('conversando com um agente, a dele fica fechada', (
        tester,
      ) async {
        final s = await talkable(tester);
        s.voice.push(
          talk(
            partner: const VoiceWithAgent(
              workbenchId: 'b',
              nodeId: 'claude',
              bench: 'beta',
            ),
          ),
        );
        await settle(tester);
        expect(key('voice-float'), findsOneWidget);
        await tester.enterText(key('duo-composer'), 'e');
        await tester.enterText(key('duo-composer'), '');
        await settle(tester);
        expect(key('duo-talk'), findsOneWidget, reason: 'para passar a ele');
      });

      testWidgets('dita no campo, e Enter manda quando a fala acaba', (
        tester,
      ) async {
        final s = await talkable(tester);
        await tester.enterText(key('duo-composer'), 'Olha isto:');
        await tester.tap(key('composer-dictate'));
        s.dictation.push(DictationPhase.recording, text: 'o chat');
        await tester.pump();
        expect(typed(tester), 'Olha isto: o chat');
        expect(find.textContaining('Ditando'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(s.duo.calls, isEmpty, reason: 'o fim da fala ainda vem');
        s.dictation.push(DictationPhase.done, text: 'o chat demora');
        await settle(tester);
        expect(s.dictation.sent, ['start', 'finish']);
        expect(
          s.duo.calls.single,
          startsWith('say egeon: Olha isto: o chat demora'),
        );
        expect(typed(tester), '');
      });
    });

    testWidgets('o clique na notificação dele abre a conversa', (tester) async {
      final s = await open(tester);
      s.requests.openDuo('sumiu');
      await settle(tester);
      expect(find.byType(DuoPage), findsNothing, reason: 'já foi dispensado');

      s.requests.openDuo('egeon');
      await settle(tester);
      expect(find.byType(DuoPage), findsOneWidget);
      expect(s.duo.seen, ['egeon']);
    });

    testWidgets('a bancada em que ele trabalha fica com ele no trilho', (
      tester,
    ) async {
      final s = await open(tester);
      expect(
        find.descendant(of: find.byType(BenchRail), matching: find.text('Ce')),
        findsOneWidget,
        reason: 'uma vez só: na pastilha dele',
      );
      expect(key('rail-duo-bench-c'), findsOneWidget);
      await tester.tap(key('rail-duo-egeon'));
      await settle(tester);
      await tester.tap(key('rail-duo-bench-c'));
      await settle(tester);
      expect(s.sidebar.selected, ['c']);
      expect(find.byType(DuoPage), findsNothing);
    });

    testWidgets('⌘→ e ⌘n contam só as suas', (tester) async {
      final s = await open(tester);
      await chooseMenu(tester, 'Aba à direita');
      await chooseMenu(tester, 'Aba 3');
      await settle(tester);
      expect(s.tabs.picked, ['a'], reason: 'da última volta à primeira');
    });

    testWidgets('na bancada dele, a faixa leva à tarefa', (tester) async {
      final s = await open(tester, front: 'c');
      expect(key('duo-strip-take'), findsOneWidget);
      await tester.tap(key('duo-strip-job'));
      await settle(tester);
      expect(find.byType(DuoPage), findsOneWidget);
      expect(key('duo-job-chat-true'), findsOneWidget);

      // O core põe outra bancada na frente: a tela dele sai.
      s.shell.push(ShellSnapshot(bench: _bench('a')));
      await settle(tester);
      expect(find.byType(DuoPage), findsNothing);
      expect(key('duo-strip-take'), findsNothing, reason: 'esta é sua');
    });

    testWidgets('⌘W volta à bancada sem fechar a aba', (tester) async {
      final s = await open(tester);
      await tester.tap(key('rail-duo-egeon'));
      await settle(tester);
      await chooseMenu(tester, 'Fechar a aba');
      await settle(tester);
      expect(find.byType(DuoPage), findsNothing);
      expect(s.tabs.closed, isEmpty);
    });

    testWidgets('⌘J passa pelas suas e, sem nenhuma, vai ao Duo que espera', (
      tester,
    ) async {
      Future<void> next() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
        await settle(tester);
      }

      final s = await open(
        tester,
        state: DuoJobState.asking,
        mine: const ActivitySummary(attention: 1),
      );
      await next();
      expect(s.sidebar.selected, ['a']);
      expect(find.byType(DuoPage), findsNothing);

      s.tabs.push(const [
        WorkbenchTab(id: 'b', name: 'beta', isActive: true),
        WorkbenchTab(
          id: 'c',
          name: 'cedro',
          summary: ActivitySummary(attention: 1),
        ),
      ]);
      await settle(tester);
      await next();
      expect(s.sidebar.selected, ['a'], reason: 'na dele, quem chama é ele');
      expect(find.byType(DuoPage), findsOneWidget);
    });

    testWidgets('apagado, a tela dele não fica vazia', (tester) async {
      final s = await open(tester);
      await tester.tap(key('rail-duo-egeon'));
      await settle(tester);
      s.duo.push(const []);
      await settle(tester);
      expect(find.byType(DuoPage), findsNothing);
      expect(key('rail-duo-create'), findsOneWidget);
    });

    testWidgets('o ovo cria, e a tela dele abre quando ele nasce', (
      tester,
    ) async {
      final s = await open(tester, duos: const []);
      await tester.tap(key('rail-duo-create'));
      await settle(tester);
      await tester.enterText(key('duo-form-name'), 'Aurora');
      await tester.pump();
      await tester.tap(key('duo-form-next'));
      await settle(tester);
      await tester.tap(key('duo-scope-p1'));
      await tester.pump();
      await tester.tap(key('duo-form-next'));
      await settle(tester);
      await tester.tap(key('duo-form-next'));
      await settle(tester);
      expect(s.duo.calls, ['create Aurora']);
      expect(find.byType(DuoPage), findsNothing);
      s.duo.push([duoWith(id: 'aurora', name: 'Aurora')]);
      await settle(tester);
      expect(find.byType(DuoPage), findsOneWidget);
      expect(find.text('Aurora'), findsWidgets);
    });

    testWidgets('o que o core recusa vira aviso', (tester) async {
      final s = await open(tester, front: 'c');
      s.duo.refuse = 'a revisora está conferindo';
      await tester.tap(key('duo-strip-take'));
      await settle(tester);
      expect(find.text('a revisora está conferindo'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
    });

    testWidgets('no menu aberto, as dele saem de Suas bancadas', (
      tester,
    ) async {
      final s = await open(tester);
      await openDrawer(tester);
      final tree = sampleTree();
      s.sidebar.push(
        SidebarTree(
          workspaces: [
            SidebarWorkspace(
              id: 'w1',
              name: 'Duck',
              projects: [
                SidebarProject(
                  id: 'p1',
                  name: 'egeon',
                  path: '~',
                  benches: [sidebar.bench('c', name: 'cedro')],
                ),
              ],
            ),
          ],
          recent: [
            ...tree.recent,
            sidebar.bench('c', name: 'cedro'),
          ],
        ),
      );
      await settle(tester);
      expect(key('menu-duo-job-chat'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BenchCard),
          matching: find.text('cedro'),
        ),
        findsNothing,
      );
      // Na árvore do projeto ela continua, com o rosto dele na frente.
      expect(find.byType(DuoBenchFace), findsOneWidget);
    });
  });

  testWidgets('H6b: os flutuantes da E1 abrem dentro da casca, sob o tema', (
    tester,
  ) async {
    await mount(tester);
    final context = tester.element(find.byType(TopBar));
    showMenu(
      context,
      anchor: tester.getRect(find.byType(TopBar)),
      items: [MenuItem('Trocar bancada', onSelected: () {})],
    );
    await tester.pumpAndSettle();
    expect(find.text('Trocar bancada'), findsOneWidget);
    showToast(context, title: 'Pronto', tone: ToastTone.success);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pronto'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a casca não mostra mais a faixa de abas', (tester) async {
    final s = await mount(tester);
    s.tabs.push([
      const WorkbenchTab(id: 'a', name: 'a', isActive: true),
      const WorkbenchTab(id: 'b', name: 'b'),
    ]);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('tab-a')), findsNothing);
  });

  testWidgets('as cortinas cobrem o conteúdo, não a barra de cima', (
    tester,
  ) async {
    final s = await mount(
      tester,
      const ShellSnapshot(
        bench: bench,
        busy: 'Criando a worktree…',
        lock: AccessLock(text: 'Negado.'),
      ),
    );
    expect(find.text('Criando a worktree…'), findsOneWidget);
    expect(find.text('Sem acesso à pasta'), findsOneWidget);
    expect(find.text('Negado.'), findsOneWidget);

    await tester.tap(find.text('Abrir Ajustes'));
    await tester.tap(find.text('Pedir de novo'));
    await tester.pump();
    expect(s.shell.settingsOpened, 1);
    expect(s.shell.askedAgain, 1);

    // A barra de cima segue clicável por baixo das cortinas.
    await tester.tap(find.byKey(const ValueKey('panel-toggle-chat')));
    expect(opened(s).single, contains(PanelKind.chat));
  });

  testWidgets('a faixa do core aparece sobre o conteúdo sem travá-lo', (
    tester,
  ) async {
    await mount(
      tester,
      const ShellSnapshot(
        bench: bench,
        banner: 'Copiando o que o git não versiona em repo (.env, node_modules, build…)',
      ),
    );
    expect(find.byKey(const ValueKey('shell-banner')), findsOneWidget);
    expect(
      find.textContaining('Copiando o que o git não versiona'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('canvas')), findsOneWidget);
    // No canvas, abaixo das barras de ação e informativa: não tapa o
    // cronômetro (`topInset + 110` no Swift).
    final content = tester.getTopLeft(
      find.byKey(const ValueKey('shell-content')),
    );
    final banner = tester.getTopLeft(
      find.byKey(const ValueKey('shell-banner')),
    );
    expect(banner.dy - content.dy, 110);
  });

  testWidgets('o macOS perguntando: o aviso é dele e "pedir de novo" some', (
    tester,
  ) async {
    final s = await mount(
      tester,
      const ShellSnapshot(
        bench: bench,
        lock: AccessLock(text: 'x', asking: true),
      ),
    );
    expect(find.textContaining('responda o aviso dele'), findsOneWidget);
    await tester.tap(find.text('Pedir de novo'));
    expect(
      s.shell.askedAgain,
      0,
      reason: 'desligado enquanto o macOS pergunta',
    );
  });

  testWidgets('os menus da barra lateral chegam como pedidos de formulário', (
    tester,
  ) async {
    final s = await mount(tester);
    await tester.tap(find.bySemanticsLabel('Novo workspace'));
    await tester.pump();
    expect(s.forms.single, isA<NewWorkspace>());
  });

  testWidgets('onde se clica, o ponteiro diz: mão em tudo da casca', (
    tester,
  ) async {
    final s = await mount(
      tester,
      const ShellSnapshot(
        bench: bench,
        busy: 'x',
        lock: AccessLock(text: 'y'),
      ),
    );
    s.tabs.push([
      const WorkbenchTab(id: 'a', name: 'a', isActive: true),
      const WorkbenchTab(id: 'b', name: 'b'),
    ]);
    await tester.pump();
    await tester.pump();
    expectHandOnEveryClickable(tester);
  });

  group('atalhos', () {
    Future<void> keys(
      WidgetTester tester,
      LogicalKeyboardKey key, {
      bool alt = false,
    }) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(key);
      if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
    }

    testWidgets('⌘→ vai à aba da direita; da última volta à primeira', (
      tester,
    ) async {
      final s = await withTabs(tester);
      await keys(tester, LogicalKeyboardKey.arrowRight);
      expect(s.tabs.picked, ['c']);
    });

    testWidgets('segurar ⌘→ repete a troca de aba', (tester) async {
      final s = await withTabs(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(s.tabs.picked.length, 3);
    });

    testWidgets('⌘← vai à da esquerda', (tester) async {
      final s = await withTabs(tester);
      await keys(tester, LogicalKeyboardKey.arrowLeft);
      expect(s.tabs.picked, ['a']);
    });

    testWidgets('⌘[ e ⌘] voltam e avançam entre as bancadas visitadas', (
      tester,
    ) async {
      final s = await withTabs(tester);
      ShellSnapshot on(String id) =>
          ShellSnapshot(bench: _bench(id), openBenchIds: const {'a', 'b', 'c'});
      // Sem visita anterior, nada.
      await keys(tester, LogicalKeyboardKey.bracketLeft);
      await keys(tester, LogicalKeyboardKey.bracketRight);
      expect(s.shell.activated, isEmpty);

      await s.show(tester, on('b'));
      await s.show(tester, on('c'));
      await keys(tester, LogicalKeyboardKey.bracketLeft);
      expect(s.shell.activated, ['b'], reason: 'voltou à bancada de antes');
      await s.show(tester, on('b'));
      await keys(tester, LogicalKeyboardKey.bracketRight);
      expect(s.shell.activated, ['b', 'c']);
    });

    testWidgets('⌘1…⌘9 vão à aba pelo número; número sem aba não faz nada', (
      tester,
    ) async {
      final s = await withTabs(tester);
      await keys(tester, LogicalKeyboardKey.digit3);
      await keys(tester, LogicalKeyboardKey.digit1);
      await keys(tester, LogicalKeyboardKey.digit9);
      expect(s.tabs.picked, ['c', 'a']);
    });

    testWidgets('⇧⌘T copia os alvos de dispatch que o core diz', (
      tester,
    ) async {
      final s = await mount(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      await tester.pump();
      expect(s.clipboard.written, ['deck/claude\ndeck/sh']);
    });

    testWidgets('⌥⌘P abre Processos com o nome do app', (tester) async {
      final s = await mount(tester);
      await keys(tester, LogicalKeyboardKey.keyP, alt: true);
      await tester.pump();
      expect(s.windows.opened.single.title, 'Processos do Egeon Deck');
    });

    testWidgets('⌘W fecha a aba da frente, não a janela', (tester) async {
      final s = await withTabs(tester);
      await keys(tester, LogicalKeyboardKey.keyW);
      expect(s.tabs.closed, ['b']);
    });

    testWidgets('⌘/ abre e fecha a gaveta, ⌥⌘2 mostra o chat', (tester) async {
      final s = await mount(tester);
      expect(find.byType(SidebarPanel), findsOneWidget);
      await keys(tester, LogicalKeyboardKey.slash);
      await settleDrawer(tester);
      expect(find.byType(SidebarPanel), findsNothing);
      await keys(tester, LogicalKeyboardKey.slash);
      await settleDrawer(tester);
      expect(find.byType(SidebarPanel), findsOneWidget);
      await keys(tester, LogicalKeyboardKey.digit2, alt: true);
      await keys(tester, LogicalKeyboardKey.digit1, alt: true);
      // O falso não devolve o estado: o ⌥⌘1 tiraria o único painel aberto.
      expect(opened(s), [
        [PanelKind.chat],
      ]);
      expect(s.tabs.picked, isEmpty, reason: '⌥⌘n não é o ⌘n das abas');
    });

    testWidgets(
      'com o foco num campo de texto, ⌘←/→ são início e fim da linha',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        final controller = TextEditingController(text: 'olá mundo');
        addTearDown(controller.dispose);
        try {
          tester.view.physicalSize = const Size(1000, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final s = Shell(
            content: FormTextField(
              controller: controller,
              autofocus: true,
              maxLines: 1,
            ),
          );
          await tester.pumpWidget(s.build());
          s.tabs.push([
            const WorkbenchTab(id: 'a', name: 'a'),
            const WorkbenchTab(id: 'b', name: 'b', isActive: true),
            const WorkbenchTab(id: 'c', name: 'c'),
          ]);
          await s.show(tester, const ShellSnapshot(bench: bench));
          await tester.pump();
          await tester.pump();
          await tester.tap(find.byType(EditableText));
          controller.selection = const TextSelection.collapsed(offset: 5);
          await tester.pump();

          await keys(tester, LogicalKeyboardKey.arrowLeft);
          await keys(tester, LogicalKeyboardKey.arrowRight);
          expect(s.tabs.picked, isEmpty, reason: 'o texto fica com as setas');

          // ⌘[ e ⌘] seguem valendo no campo: sem histórico, não fazem nada.
          await keys(tester, LogicalKeyboardKey.bracketRight);
          expect(s.tabs.picked, isEmpty);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets('com uma aba só não há para onde ir', (tester) async {
      final s = await mount(tester);
      s.tabs.push([const WorkbenchTab(id: 'a', name: 'a', isActive: true)]);
      await tester.pump();
      await tester.pump();
      await keys(tester, LogicalKeyboardKey.arrowRight);
      expect(s.tabs.picked, isEmpty);
    });
  });

  testWidgets('o cubit da casca assina ao nascer e cancela ao sair', (
    tester,
  ) async {
    final s = await mount(tester);
    expect(s.shell.watchers, 2);
    await tester.pumpWidget(const SizedBox());
    expect(s.shell.watchers, 0);
  });

  testWidgets('a casca é dona das assinaturas: sair da tela cancela todas', (
    tester,
  ) async {
    final s = await mount(tester);
    expect(s.sidebar.watchers, 1);
    expect(s.shell.watchers, 2);
    await tester.pumpWidget(const SizedBox());
    expect(s.sidebar.watchers, 0);
    expect(s.shell.watchers, 0);
    expect(s.requests.hasListener, isFalse);
  });

  group('uso e processos', () {
    testWidgets('o chip de consumo da bancada fica no cabeçalho', (
      tester,
    ) async {
      final s = Shell();
      s.usage.push(UsageView.fromMap(sampleUsage()));
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(s.build());
      await s.show(
        tester,
        const ShellSnapshot(
          bench: bench,
          clock: WorkbenchClock(running: 75, waiting: 5),
        ),
      );

      expect(
        s.usage.watched,
        contains('b1'),
        reason: 'o canto assina a da tela; a barra lateral, a de cada linha',
      );
      final chip = find.byType(UsageChip);
      expect(chip, findsOneWidget);
      expect(
        find.descendant(
          of: chip,
          matching: find.byWidgetPredicate(
            (w) => w is RollingText && w.text == 'US\$ 12,34',
          ),
        ),
        findsOneWidget,
      );
      // No cabeçalho, à direita (decisão 102).
      expect(
        find.descendant(
          of: find.byType(TopBar),
          matching: find.byType(UsageChip),
        ),
        findsOneWidget,
      );
    });

    testWidgets('sem bancada não há chip', (tester) async {
      await mount(tester, const ShellSnapshot());
      expect(find.byType(UsageChip), findsNothing);
    });

    testWidgets('o menu oferece Processos…', (tester) async {
      final s = await mount(tester);
      s.app.push(const AppSnapshot());
      await tester.pump();
      expect(menuCalls.last, contains('Processos…'));
    });
  });

  group('o menu do app', () {
    testWidgets(
      'os atalhos moram nos itens, como os key equivalents do Swift',
      (tester) async {
        final s = await mount(tester);
        s.app.push(const AppSnapshot());
        await tester.pump();
        const meta = 1, shift = 2, alt = 4;
        for (final (label, key, modifiers) in [
          ('Aba à direita', LogicalKeyboardKey.arrowRight, meta),
          ('Aba à esquerda', LogicalKeyboardKey.arrowLeft, meta),
          ('Avançar', LogicalKeyboardKey.bracketRight, meta),
          ('Voltar', LogicalKeyboardKey.bracketLeft, meta),
          ('Fechar a aba', LogicalKeyboardKey.keyW, meta),
          ('Aba 1', LogicalKeyboardKey.digit1, meta),
          ('Aba 9', LogicalKeyboardKey.digit9, meta),
          ('Copiar alvos de dispatch', LogicalKeyboardKey.keyT, meta | shift),
          ('Processos…', LogicalKeyboardKey.keyP, meta | alt),
          ('Ver no canvas', LogicalKeyboardKey.digit1, meta | alt),
          ('Ver como chat', LogicalKeyboardKey.digit2, meta | alt),
          (
            'Abrir ou fechar a gaveta de bancadas',
            LogicalKeyboardKey.slash,
            meta,
          ),
          ('Ir para…', LogicalKeyboardKey.keyK, meta),
          ('Aproximar', LogicalKeyboardKey.equal, meta),
          ('Afastar', LogicalKeyboardKey.minus, meta),
          ('Zoom 100%', LogicalKeyboardKey.digit0, meta),
        ]) {
          final item = menuItem(menuSent, label);
          expect(item, isNotNull, reason: label);
          expect(item!['shortcutTrigger'], key.keyId, reason: label);
          expect(item['shortcutModifiers'], modifiers, reason: label);
        }
      },
    );

    testWidgets('sem foco na casca (o nó web), o menu atende o atalho', (
      tester,
    ) async {
      final s = await withTabs(tester);
      s.app.push(const AppSnapshot());
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await chooseMenu(tester, 'Aba 3');
      await chooseMenu(tester, 'Fechar a aba');
      expect(s.tabs.picked, ['c']);
      expect(s.tabs.closed, isNotEmpty);
      await chooseMenu(tester, 'Copiar alvos de dispatch');
      expect(s.clipboard.written, ['deck/claude\ndeck/sh']);
      await chooseMenu(tester, 'Processos…');
      expect(s.windows.opened.single.kind, WindowKind.processes);
      expect(s.windows.opened.single.title, 'Processos do Egeon Deck');
    });

    testWidgets('tem Editar com os atalhos do macOS e o menu Canvas completo', (
      tester,
    ) async {
      final s = await mount(tester);
      s.app.push(const AppSnapshot());
      await tester.pump();
      final menu = menuCalls.last;
      for (final label in [
        'Editar',
        'Desfazer',
        'Refazer',
        'Recortar',
        'Copiar',
        'Colar',
        'Selecionar tudo',
        'Novo agente',
        'Novo terminal comum',
        'Novo web',
        'Aproximar',
        'Afastar',
        'Zoom 100%',
        'Enquadrar tudo',
      ]) {
        expect(menu, contains(label), reason: label);
      }
    });

    testWidgets('o item de atualização leva o título e o estado do core', (
      tester,
    ) async {
      final s = await mount(tester);
      s.app.push(
        const AppSnapshot(
          update: UpdateView(
            menu: 'Reiniciar para atualizar',
            menuEnabled: false,
            auto: true,
          ),
          reaperEnabled: false,
        ),
      );
      await tester.pump();
      await tester.pump();
      final last = menuCalls.last;
      expect(last, contains('Reiniciar para atualizar'));
      expect(last, contains('✓ Atualizar automaticamente'));
      expect(last, contains('Limpar órfãos automaticamente'));
      expect(last, isNot(contains('✓ Limpar órfãos')));
      expect(last, contains('Ver como chat'));
    });

    testWidgets(
      'o menu só vai de novo ao AppKit quando muda: reenviar fecha o aberto',
      (tester) async {
        final s = await mount(tester);
        // O `PlatformMenuBar` não guarda os itens no initState: a primeira
        // remontagem sempre reenvia uma vez. O que conta é daí em diante.
        s.app.push(const AppSnapshot());
        await tester.pump();
        await tester.pump();
        menuCalls.clear();
        await s.show(
          tester,
          const ShellSnapshot(
            bench: Workbench(id: 'b2', name: 'outra', path: '~'),
          ),
        );
        s.tabs.push([const WorkbenchTab(id: 'b2', name: 'outra')]);
        s.app.push(const AppSnapshot());
        await tester.pump();
        await tester.pump();
        expect(menuCalls, isEmpty);

        await s.show(
          tester,
          const ShellSnapshot(
            bench: Workbench(
              id: 'b2',
              name: 'outra',
              path: '~',
              view: ViewMode.chat,
            ),
          ),
        );
        expect(menuCalls, hasLength(1));
      },
    );
  });

  group('pedidos do core à tela (decisão 35)', () {
    Future<UiReply> ask(
      WidgetTester tester,
      Shell s,
      String route, [
      Map<String, String> params = const {},
    ]) async {
      final before = s.requests.replies.length;
      s.requests.ask(route, params);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(s.requests.replies.length, before + 1);
      return s.requests.replies.last.$2;
    }

    testWidgets('o core pedir a janela para a frente aciona o runner', (
      tester,
    ) async {
      final s = await mount(tester);
      s.requests.activate();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(s.activator.calls, 1);
    });

    testWidgets('layout deixa só aquele painel na bancada ativa', (
      tester,
    ) async {
      final s = await mount(tester);
      final reply = await ask(tester, s, 'layout', {'mode': 'chat'});
      expect(opened(s), [
        [PanelKind.chat],
      ]);
      expect(reply.value, 'chat');
    });

    testWidgets('layout inválido ou sem bancada é 404 e não manda nada', (
      tester,
    ) async {
      final s = await mount(tester);
      var reply = await ask(tester, s, 'layout', {'mode': 'xyz'});
      expect(reply.value, isNull);
      await s.show(tester, const ShellSnapshot());
      reply = await ask(tester, s, 'layout', {'mode': 'chat'});
      expect(reply.value, isNull);
      expect(s.shell.panels, isEmpty);
    });

    testWidgets('sidebar recolhe, abre e alterna', (tester) async {
      final s = await mount(tester);
      bool collapsed() =>
          tester.widget<RootLayout>(find.byType(RootLayout)).collapsed;
      expect(collapsed(), isFalse);

      var reply = await ask(tester, s, 'sidebar', {'collapsed': '1'});
      expect(collapsed(), isTrue);
      expect(reply.value, true);

      reply = await ask(tester, s, 'sidebar', {'collapsed': 'toggle'});
      expect(collapsed(), isFalse);
      expect(reply.value, false);

      await ask(tester, s, 'sidebar', {'collapsed': '1'});
      await ask(tester, s, 'sidebar', {'collapsed': '0'});
      expect(collapsed(), isFalse);
    });

    testWidgets('sidebar troca a aba; aba inválida é 404', (tester) async {
      final s = await mount(tester);
      var reply = await ask(tester, s, 'sidebar', {'tab': 'active'});
      expect(reply.value, 'active');
      expect(
        tester.widget<SidebarPanel>(find.byType(SidebarPanel)).tab,
        SidebarTab.active,
      );
      reply = await ask(tester, s, 'sidebar', {'tab': 'nada'});
      expect(reply.value, isNull);
    });

    testWidgets('shot de window e sidebar grava um PNG de verdade', (
      tester,
    ) async {
      final s = await mount(tester);
      for (final target in ['window', 'sidebar']) {
        final file = '/tmp/shots/$target.png';
        s.requests.ask('shot', {'target': target, 'file': file});
        // A captura usa o motor de verdade: roda fora do relógio do teste.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        // A região pode esperar o quadro seguinte: o teste o dá e espera de novo.
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pump();
        final reply = s.requests.replies.last.$2;
        expect(reply.value, file);
        expect(s.pngs[file]!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      }
    });

    testWidgets('shot de nó que não existe responde erro, sem gravar', (
      tester,
    ) async {
      final s = await mount(tester);
      final reply = await ask(tester, s, 'shot', {
        'target': 'deck/nada',
        'file': '/tmp/shots/x.png',
      });
      expect(reply.value as String, startsWith('erro:'));
      expect(s.pngs, isEmpty);
    });

    testWidgets('geometry e shot de card vão ao canvas ao vivo', (
      tester,
    ) async {
      final probe = _FakeProbe();
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final s = Shell(
        content: Builder(
          builder: (context) {
            inject<CanvasProbeRegistry>().register(probe);
            return const Text('CANVAS');
          },
        ),
      );
      await tester.pumpWidget(s.build());
      await s.show(tester, const ShellSnapshot(bench: bench));

      var reply = await ask(tester, s, 'geometry');
      expect(probe.windows.single.x, 10);
      expect(probe.windows.single.y, 20);
      expect(probe.windows.single.screenHeight, 1000);
      final body = reply.value! as Map<String, Object?>;
      expect(body['workbench'], 'deck', reason: 'o nome, como o Swift');
      expect(body['nodes'], isNotEmpty);

      reply = await ask(tester, s, 'shot', {
        'target': 'deck/claude',
        'file': '/tmp/shots/deck_claude.png',
      });
      expect(probe.shots, [('claude', '/tmp/shots/deck_claude.png')]);
      expect(reply.value, '/tmp/shots/deck_claude.png');

      reply = await ask(tester, s, 'shot', {
        'target': 'outra/claude',
        'file': '/tmp/shots/o.png',
      });
      expect(reply.value as String, startsWith('erro:'));
      expect(
        probe.shots,
        hasLength(1),
        reason: 'outra bancada não é desenhada',
      );
    });

    testWidgets('em chat a geometria só diz o modo', (tester) async {
      final s = await mount(
        tester,
        ShellSnapshot(
          bench: Workbench(
            id: 'b1',
            name: 'deck',
            path: '~',
            view: ViewMode.chat,
          ),
        ),
      );
      final reply = await ask(tester, s, 'geometry');
      final body = reply.value! as Map<String, Object?>;
      expect(body['mode'], 'chat');
      expect(body['nodes'], isEmpty);
    });
  });

  test('aberto, o menu é a coluna no lugar do trilho; recolhido, só '
      'o trilho', () {
    expect(RootLayout.leftColumn(collapsed: false), RootLayout.sidebarColumn);
    expect(RootLayout.leftColumn(collapsed: true), RootLayout.railColumn);
  });

  group('janela no tamanho mínimo', () {
    testWidgets('chat sozinho: nada estoura e a conversa tem largura', (
      tester,
    ) async {
      tester.view.physicalSize = RootLayout.minWindow;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await Injector.reset();
      final s = Shell(chat: () => ChatPage(workbenchId: 'b1'));
      await tester.pumpWidget(s.build());
      await s.show(
        tester,
        const ShellSnapshot(
          bench: Workbench(
            id: 'b1',
            name: 'deck',
            path: '~',
            panels: BenchPanels(open: [PanelKind.chat]),
          ),
        ),
      );
      s.chatRepository.reset(
        1,
        conversation(4),
        participants: const [frontInfo, backInfo],
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(ChatComposer)).width, greaterThan(260));
      final chip = tester.getRect(find.byType(UsageChip));
      // O consumo mora na faixa de cima, fora da conversa.
      expect(
        find.descendant(
          of: find.byType(TopBar),
          matching: find.byType(UsageChip),
        ),
        findsOneWidget,
      );
      // Na faixa ele vai sem o vidro, encostado à direita: só os valores e
      // as divisórias.
      expect(
        find.ancestor(
          of: find.byType(UsageChip),
          matching: find.byType(GlassSurface),
        ),
        findsNothing,
      );
      expect(
        tester.getRect(find.byType(TopBar)).right - chip.right,
        EgeonSpace.s4,
      );
    });

    Widget topStack(Widget bar, Widget? corner) => egHost(
      fill: true,
      Stack(
        children: [
          Positioned(
            top: 16,
            left: 0,
            right: 0,
            child: ToolbarSlot(child: bar),
          ),
          Positioned.fill(child: ShellLayers(corner: corner)),
        ],
      ),
    );

    testWidgets(
      'a barra do canvas não passa por baixo do canto, na largura natural',
      (tester) async {
        addTearDown(tester.view.reset);
        for (final corner in [null, 120.0, 220.0]) {
          for (final width in [892.0, 1000.0, 1400.0]) {
            tester.view.physicalSize = Size(width, 300);
            tester.view.devicePixelRatio = 1;
            await tester.pumpWidget(
              topStack(
                SizedBox(
                  key: const ValueKey('bar'),
                  width: 515,
                  height: CanvasToolbar.height,
                ),
                corner == null
                    ? null
                    : SizedBox(
                        key: const ValueKey('corner'),
                        width: corner,
                        height: 46,
                      ),
              ),
            );
            await tester.pump();
            await tester.pump();
            final bar = tester.getRect(find.byKey(const ValueKey('bar')));
            // O que o host dá de largura (ele limita a viewport).
            final room = tester.getSize(find.byType(ToolbarSlot)).width;
            reason(String what) =>
                '$what (canto $corner, largura $width, sala $room, barra $bar)';
            expect(bar.width, 515, reason: reason('sem encolher'));
            expect(bar.left, greaterThanOrEqualTo(16));
            if (corner == null) {
              expect(
                bar.center.dx,
                closeTo(room / 2, 0.5),
                reason: reason('sem peça no canto, no centro'),
              );
            } else {
              final box = tester.getRect(find.byKey(const ValueKey('corner')));
              expect(bar.overlaps(box), isFalse, reason: reason('sobrepôs'));
              if (room - 515 >= 2 * 220 + 64) {
                expect(
                  bar.center.dx,
                  closeTo(room / 2, 0.5),
                  reason: reason('cabendo, no centro'),
                );
              }
            }
          }
        }
      },
    );

    testWidgets(
      'a barra real e o chip real na janela mínima: sem encolher e sem sobrepor',
      (tester) async {
        // A moldura do canvas no tamanho mínimo, sem a gaveta empurrando: a
        // janela menos o trilho (84) e a margem da direita (24).
        final frame = RootLayout.minWindow.width - 84 - 24;
        tester.view.physicalSize = Size(frame, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          topStack(
            CanvasToolbar(
              tool: CanvasTool.cursor,
              zoom: 1,
              onSelect: (_) {},
              onZoom: (_) {},
              onResetZoom: () {},
              onFitAll: () {},
              onPickColor: (_) {},
              benchName: 'deck',
              benchActions: CanvasBenchActions(
                onSaveTemplate: () {},
                onNewWorktree: () {},
                onUpdateTemplate: () {},
              ),
            ),
            BlocProvider(
              create: (_) => UsageCubit(
                workbenchId: 'b1',
                watch: WatchUsage(FakeUsageRepository()),
              ),
              child: const UsageChip(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        final bar = tester.getRect(find.byType(CanvasToolbar));
        final chip = tester.getRect(find.byType(UsageChip));
        expect(bar.overlaps(chip), isFalse);
        expect(
          tester.takeException(),
          isNull,
          reason: 'a barra cabe sem estourar',
        );
        expect(bar.left, greaterThanOrEqualTo(16));
      },
    );
  });

  group('painéis lado a lado (decisão 102)', () {
    Future<Shell> mountPanels(
      WidgetTester tester,
      BenchPanels panels, {
      Size size = const Size(1600, 800),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await Injector.reset();
      final s = Shell(
        content: const Text('CANVAS'),
        chat: () => const Text('CHAT'),
        files: () => const Text('ARQUIVOS'),
      );
      await tester.pumpWidget(s.build(size: size));
      await s.show(
        tester,
        ShellSnapshot(
          bench: Workbench(id: 'b1', name: 'deck', path: '~', panels: panels),
        ),
      );
      return s;
    }

    testWidgets('a prévia do agente fica à direita, fora dos painéis: '
        'trocar para o chat não a fecha', (tester) async {
      tester.view.physicalSize = const Size(1600, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await Injector.reset();
      final s = Shell(
        content: const Text('CANVAS'),
        chat: () => const Text('CHAT'),
        files: () => const Text('ARQUIVOS'),
        filesRepo: FakeFilesRepository(
          board: FilesBoard.fromMap(contractFilesEvent()..remove('topic')),
        ),
      );
      await tester.pumpWidget(s.build(size: const Size(1600, 800)));
      Future<void> panels(BenchPanels panels) => s.show(
        tester,
        ShellSnapshot(
          bench: Workbench(id: 'b1', name: 'deck', path: '~', panels: panels),
        ),
      );
      await panels(
        const BenchPanels(open: [PanelKind.canvas, PanelKind.files]),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(PreviewWindow), findsOneWidget);
      expect(find.text('ARQUIVOS'), findsOneWidget);

      await panels(const BenchPanels(open: [PanelKind.chat]));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('CHAT'), findsOneWidget);
      expect(find.text('ARQUIVOS'), findsNothing);
      expect(
        find.byType(PreviewWindow),
        findsOneWidget,
        reason: 'a prévia não é do painel Arquivos',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('cada painel aberto aparece na ordem da bancada', (
      tester,
    ) async {
      await mountPanels(
        tester,
        const BenchPanels(
          order: [PanelKind.files, PanelKind.canvas, PanelKind.chat],
          open: [PanelKind.canvas, PanelKind.chat, PanelKind.files],
        ),
      );
      final files = tester.getCenter(find.text('ARQUIVOS')).dx;
      final canvas = tester.getCenter(find.text('CANVAS')).dx;
      final chat = tester.getCenter(find.text('CHAT')).dx;
      expect(files, lessThan(canvas));
      expect(canvas, lessThan(chat));
      expect(
        find.byKey(const ValueKey('divider-files-canvas')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('divider-canvas-chat')), findsOneWidget);
    });

    testWidgets('na divisão estreita, o que não cabe com o mínimo espera', (
      tester,
    ) async {
      await mountPanels(
        tester,
        const BenchPanels(open: [PanelKind.canvas, PanelKind.chat]),
        size: const Size(700, 800),
      );
      expect(find.text('CANVAS'), findsOneWidget);
      expect(find.text('CHAT'), findsNothing);
    });

    testWidgets('a árvore que chega sem mudar a bancada não refaz os painéis', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1600, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await Injector.reset();
      var built = 0;
      final s = Shell(
        content: const Text('CANVAS'),
        chat: () {
          built++;
          return const Text('CHAT');
        },
      );
      await tester.pumpWidget(s.build(size: const Size(1600, 800)));
      const panels = BenchPanels(open: [PanelKind.canvas, PanelKind.chat]);
      const bench = Workbench(
        id: 'b1',
        name: 'deck',
        path: '~',
        panels: panels,
      );
      await s.show(tester, const ShellSnapshot(bench: bench));
      expect(built, 1);
      // Outra bancada mudou: o número do ícone, não a da tela.
      await s.show(tester, const ShellSnapshot(bench: bench, badge: 3));
      expect(built, 1);
      await s.show(
        tester,
        const ShellSnapshot(
          bench: Workbench(id: 'b1', name: 'outro', path: '~', panels: panels),
          badge: 3,
        ),
      );
      expect(built, 2);
    });

    testWidgets('painel fechado não monta', (tester) async {
      await mountPanels(tester, const BenchPanels(open: [PanelKind.chat]));
      expect(find.text('CHAT'), findsOneWidget);
      expect(find.text('CANVAS'), findsNothing);
      expect(find.text('ARQUIVOS'), findsNothing);
    });

    testWidgets('os cabeçalhos dos painéis descem com o ponteiro no '
        'cabeçalho da janela; arrastá-lo troca de lugar e o × fecha', (
      tester,
    ) async {
      final s = await mountPanels(
        tester,
        const BenchPanels(open: [PanelKind.canvas, PanelKind.chat]),
      );
      final header = find.byKey(const ValueKey('panel-header-chat'));
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find.ancestor(of: header, matching: find.byType(AnimatedOpacity)),
          )
          .opacity;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(
        location: tester.getCenter(find.byKey(const ValueKey('panel-chat'))),
      );
      await tester.pumpAndSettle();
      expect(opacity(), 0, reason: 'no meio do painel, não aparece');
      await mouse.moveTo(
        tester.getTopLeft(find.byKey(const ValueKey('panel-chat'))) +
            const Offset(100, 2),
      );
      await tester.pumpAndSettle();
      expect(
        opacity(),
        0,
        reason: 'a borda do painel é das abas do editor, não abre nada',
      );
      await mouse.moveTo(tester.getCenter(find.byType(TopBar)));
      await tester.pumpAndSettle();
      expect(opacity(), 1);
      // Do cabeçalho da janela até o do painel, sem piscar no caminho.
      await mouse.moveTo(tester.getCenter(header));
      await tester.pump(const Duration(milliseconds: 400));
      expect(opacity(), 1);
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('panel-chat'))),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 400));
      expect(opacity(), 0, reason: 'fora dos dois, sobe');
      await mouse.moveTo(tester.getCenter(find.byType(TopBar)));
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(header));
      await tester.pumpAndSettle();

      final grab = find.byKey(const ValueKey('panel-grab-chat'));
      final drag = await tester.startGesture(tester.getCenter(grab));
      await drag.moveBy(const Offset(0, 40));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('drop-0')),
        findsNothing,
        reason: 'pelo cabeçalho, o alvo é o painel inteiro, não a borda',
      );
      await drag.moveTo(
        tester.getCenter(find.byKey(const ValueKey('swap-canvas'))),
      );
      await tester.pump();
      expect(find.text('Trocar chat e canvas de lugar'), findsOneWidget);
      await drag.up();
      await tester.pump();
      expect(s.shell.panels.single.$2.order.take(2), [
        PanelKind.chat,
        PanelKind.canvas,
      ]);

      final chatTop = tester.getTopLeft(
        find.byKey(const ValueKey('panel-chat')),
      );
      await mouse.moveTo(chatTop + const Offset(100, 200));
      await tester.pump();
      await mouse.moveTo(tester.getCenter(find.byType(TopBar)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('panel-close-chat')));
      await tester.pump();
      expect(s.shell.panels.last.$2.open, [PanelKind.canvas]);
    });

    testWidgets('com um painel só, o cabeçalho não aparece', (tester) async {
      await mountPanels(tester, const BenchPanels(open: [PanelKind.chat]));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: tester.getCenter(find.byType(TopBar)));
      await tester.pumpAndSettle();
      final header = find.byKey(const ValueKey('panel-header-chat'));
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(of: header, matching: find.byType(AnimatedOpacity)),
            )
            .opacity,
        0,
      );
    });

    testWidgets('dividida, cada bancada ganha a sua divisão com a barra', (
      tester,
    ) async {
      final s = await mountPanels(tester, const BenchPanels());
      const other = Workbench(id: 'b2', name: 'outra', path: '~');
      await s.show(
        tester,
        ShellSnapshot(
          bench: const Workbench(id: 'b1', name: 'deck', path: '~'),
          splitDivisions: const [
            ShellDivision(
              bench: Workbench(id: 'b1', name: 'deck', path: '~'),
            ),
            ShellDivision(bench: other),
          ],
        ),
      );
      expect(find.byKey(const ValueKey('division-b1')), findsOneWidget);
      expect(find.byKey(const ValueKey('division-b2')), findsOneWidget);
      expect(find.text('2 bancadas lado a lado'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('division-close')).last);
      expect(s.shell.splits, ['close:b2']);
    });

    Future<Shell> mountSplit(WidgetTester tester) async {
      final s = await mountPanels(tester, const BenchPanels());
      await s.show(
        tester,
        const ShellSnapshot(
          bench: Workbench(id: 'b1', name: 'deck', path: '~'),
          splitDivisions: [
            ShellDivision(
              bench: Workbench(id: 'b1', name: 'deck', path: '~'),
            ),
            ShellDivision(
              bench: Workbench(id: 'b2', name: 'outra', path: '~'),
            ),
          ],
        ),
      );
      return s;
    }

    double widthOf(WidgetTester tester, String id) =>
        tester.getSize(find.byKey(ValueKey('division-$id'))).width;

    testWidgets(
      'a divisória entre bancadas redimensiona; duplo clique iguala',
      (tester) async {
        await mountSplit(tester);
        final before = widthOf(tester, 'b1');
        expect(widthOf(tester, 'b2'), moreOrLessEquals(before));
        final divider = find.byKey(const ValueKey('split-divider-0'));
        await tester.timedDrag(
          divider,
          const Offset(150, 0),
          const Duration(milliseconds: 300),
        );
        await tester.pump();
        expect(
          widthOf(tester, 'b1'),
          moreOrLessEquals(before + 150, epsilon: 2),
        );
        expect(
          widthOf(tester, 'b2'),
          moreOrLessEquals(before - 150, epsilon: 2),
        );
        await tester.tap(divider);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(divider);
        await tester.pumpAndSettle();
        expect(widthOf(tester, 'b1'), moreOrLessEquals(before));
      },
    );

    testWidgets('o ícone de painel na barra arrasta o painel, não a divisão', (
      tester,
    ) async {
      final s = await mountSplit(tester);
      final icon = find.descendant(
        of: find.byType(DivisionBar).last,
        matching: find.byKey(const ValueKey('panel-toggle-files')),
      );
      final gesture = await tester.startGesture(tester.getCenter(icon));
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump();
      await gesture.moveBy(const Offset(-30, 40));
      await tester.pump();
      expect(find.byKey(const ValueKey('drop-0')), findsWidgets);
      await gesture.up();
      await tester.pump();
      expect(s.shell.splits, isEmpty);
    });

    testWidgets('arrastar a barra até a outra divisão troca as duas', (
      tester,
    ) async {
      final s = await mountSplit(tester);
      final bar = find.byType(DivisionBar);
      final from = tester.getTopLeft(bar.last) + const Offset(60, 20);
      final to = tester.getCenter(find.byKey(const ValueKey('division-b1')));
      final gesture = await tester.startGesture(from);
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
      await gesture.moveTo(to);
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(s.shell.splits, ['place:b2:0']);
    });
  });
}

class _FakeProbe implements CanvasProbe {
  final windows = <canvas.WindowFrame>[];
  final shots = <(String, String)>[];

  @override
  String get workbenchId => 'b1';

  @override
  Map<String, Object?> geometry(
    canvas.WindowFrame window, {
    String mode = 'canvas',
  }) {
    windows.add(window);
    return {
      'workbench': 'b1',
      'mode': 'canvas',
      'nodes': [
        {'id': 'claude'},
      ],
    };
  }

  @override
  Future<String> snapshot(String cardId, String file) async {
    shots.add((cardId, file));
    return file;
  }
}
