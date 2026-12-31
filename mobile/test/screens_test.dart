import 'dart:io';
import 'dart:ui' as ui;

import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';
import 'package:egeon_mobile/commons/widgets/people.dart';
import 'package:egeon_mobile/core/cubits/tab_cubit.dart';
import 'package:egeon_mobile/core/domain/errors/remote_trouble.dart';
import 'package:egeon_mobile/core/domain/repository/owner_check.dart';
import 'package:egeon_mobile/features/access/presentation/cubit/access_cubit.dart';
import 'package:egeon_mobile/features/access/presentation/page/lock_page.dart';
import 'package:egeon_mobile/features/agent/presentation/page/agent_page.dart';
import 'package:egeon_mobile/features/agent/presentation/page/agent_settings_page.dart';
import 'package:egeon_mobile/features/agent/presentation/page/equip_page.dart';
import 'package:egeon_mobile/features/bench/presentation/page/bench_page.dart';
import 'package:egeon_mobile/features/canvas/presentation/widgets/team_sheet.dart';
import 'package:egeon_mobile/features/duo/presentation/page/duo_page.dart';
import 'package:egeon_mobile/features/library/presentation/page/component_form_page.dart';
import 'package:egeon_mobile/features/library/presentation/page/component_page.dart';
import 'package:egeon_mobile/features/library/presentation/page/template_page.dart';
import 'package:egeon_mobile/features/new_bench/presentation/page/pick_project_page.dart';
import 'package:egeon_mobile/features/pairing/presentation/page/pairing_page.dart';
import 'package:egeon_mobile/features/processes/presentation/page/processes_page.dart';
import 'package:egeon_mobile/features/search/presentation/page/search_page.dart';
import 'package:egeon_mobile/features/shell/presentation/page/shell_page.dart';
import 'package:egeon_mobile/features/skills/presentation/page/skill_page.dart';
import 'package:egeon_mobile/features/terminal/presentation/page/terminal_page.dart';
import 'package:egeon_mobile/features/usage/presentation/page/usage_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/design_duos.dart';
import 'support/design_team.dart';
import 'support/fake_computer.dart';
import 'support/fake_pages.dart';
import 'support/phone.dart';

/// Com `EGEON_SHOTS=<pasta>`, cada tela vira um PNG lá, do tamanho das pranchas
/// de `design/mobile`, para pôr as duas lado a lado.
final _shots = Platform.environment['EGEON_SHOTS'];

void main() {
  Future<void> snap(WidgetTester tester, String name) async {
    final folder = _shots;
    if (folder == null) return;
    await tester.runAsync(() async {
      final boundary =
          phoneShot.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$folder/$name.png').writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    });
  }

  /// As telas, com o nome da prancha.
  final screens = <String, Future<void> Function(WidgetTester, _Show)>{
    'Bloqueado': (t, show) => show(t, const _Gate(AccessLocked())),
    'Sem-senha': (t, show) =>
        show(t, const _Gate(AccessLocked(noPassword: true))),
    'Main': (t, show) => show(t, const ShellPage()),
    'Em-dia': (t, show) =>
        show(t, const ShellPage(), computer: designComputer(calm: true)),
    'Bancadas': (t, show) => show(t, const ShellPage(), tab: AppTab.benches),
    'Todas': (t, show) async {
      await show(t, const ShellPage(), tab: AppTab.benches);
      await t.tap(find.text('Todas'));
      await settle(t);
    },
    'Sem-conexao': (t, show) => show(
      t,
      const ShellPage(),
      tab: AppTab.benches,
      trouble: RemoteTrouble.away,
    ),
    'Ajustes': (t, show) => show(t, const ShellPage(), tab: AppTab.settings),
    'Componentes': (t, show) => _library(t, show, 'Componentes'),
    'Templates': (t, show) => _library(t, show, 'Templates'),
    'Skills': (t, show) => _library(t, show, 'Skills'),
    'Componente': (t, show) => show(t, const ComponentPage('gateway')),
    'Componente-novo': (t, show) async {
      await show(t, const ComponentFormPage());
      final fields = find.byType(EditableText);
      await t.enterText(fields.at(0), 'infra');
      await t.enterText(fields.at(1), 'Deploy e servidores');
      await t.ensureVisible(find.byKey(const ValueKey('avatar-d-inventora')));
      await t.tap(find.byKey(const ValueKey('avatar-d-inventora')));
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(t);
      await t.drag(
        find.byKey(const ValueKey('avatar-d-inventora')),
        const Offset(0, 300),
      );
      await settle(t);
    },
    'Template': (t, show) => show(t, const TemplatePage('Time completo')),
    'Skill': (t, show) =>
        show(t, const SkillPage(benchId: 'loja', name: 'testes')),
    'Skill-escolher': (t, show) async {
      await show(t, const EquipPage(benchId: 'loja', agentId: 'front'));
      for (final name in const ['testes', 'revisão']) {
        await t.ensureVisible(find.text(name));
        await t.tap(find.text(name));
        await t.pump();
      }
    },
    'Chat': (t, show) => show(t, const BenchPage(benchId: 'loja')),
    'Passos': (t, show) => show(
      t,
      const BenchPage(benchId: 'loja', room: 'front'),
      computer: designComputer(steps: true),
    ),
    'Pergunta': (t, show) async {
      await show(t, const BenchPage(benchId: 'pagamentos'));
      await t.tap(find.text('Sandbox'));
      await settle(t);
    },
    'Compositor': (t, show) async {
      await show(t, const BenchPage(benchId: 'loja'));
      await t.tap(find.byKey(const ValueKey('send-options')));
      await settle(t);
    },
    'Canvas': (t, show) =>
        show(t, const BenchPage(benchId: 'loja', side: BenchSide.canvas)),
    'Previa-aviso': (t, show) => show(
      t,
      const BenchPage(benchId: 'loja'),
      computer: designComputer(opened: true),
    ),
    'Previa-documento': (t, show) async {
      final computer = designComputer();
      computer.topics['file/loja/docs%2Fpedidos.md'] = fileNow(
        'docs/pedidos.md',
        text: designText(ending: false),
        writer: 'back',
      );
      await show(t, _preview, computer: computer);
      computer.say({
        'topic': 'file/loja/docs%2Fpedidos.md',
        ...fileNow('docs/pedidos.md', text: designText(), writer: 'back'),
      });
      await settle(t);
    },
    'Previa-indice': (t, show) async {
      await show(t, _preview);
      await t.tap(find.byKey(const ValueKey('sections')));
      await settle(t);
    },
    'Previa-cheia': (t, show) async {
      await show(t, _preview);
      await t.tap(find.byKey(const ValueKey('full')));
      await settle(t);
    },
    'Previa-codigo': (t, show) => show(
      t,
      _preview,
      computer: designComputer(
        previews: const {designDocument: 'back', 'src/rotas.ts': 'back'},
        seen: 'src/rotas.ts',
      ),
    ),
    'Previa-pagina': (t, show) => _page(t, show),
    'Previa-pagina-escolhido': (t, show) async {
      final page = await _page(t, show);
      page.at('${designPage}carrinho', canGoBack: true);
      await t.tap(find.byKey(const ValueKey('page-pick')));
      page.pick();
      await settle(t);
    },
    'Previa-pagina-citado': (t, show) async {
      final page = await _page(t, show);
      await t.tap(find.byKey(const ValueKey('page-pick')));
      page.pick();
      await settle(t);
      await t.tap(find.byKey(const ValueKey('page-cite')));
      await settle(t);
    },
    'Previa-pagina-console': (t, show) async {
      final page = await _page(t, show);
      page
        ..say({
          'type': 'console',
          'level': 'error',
          'text': 'TypeError: total is null (Resumo.tsx:41)',
        })
        ..say({
          'type': 'console',
          'level': 'warn',
          'text': 'Each child in a list should have a unique "key" prop.',
        });
      await settle(t);
      await snap(t, 'Previa-pagina-reclama');
      await t.tap(find.byKey(const ValueKey('page-console')));
      await settle(t);
    },
    'Previa-pagina-endereco': (t, show) async {
      await _page(t, show);
      await t.tap(find.byKey(const ValueKey('preview-$designPage')));
      await settle(t);
    },
    'Previa-pagina-parada': (t, show) async {
      final page = await _page(t, show);
      page.at(designPage, failed: true);
      await settle(t);
    },
    'Previa-vazia': (t, show) => show(
      t,
      _preview,
      computer: designComputer(previews: const {}, seen: null),
    ),
    'Duo-inicio': (t, show) =>
        show(t, const ShellPage(), computer: duoComputer()),
    'Duos': (t, show) =>
        show(t, const ShellPage(), tab: AppTab.duos, computer: duoComputer()),
    'Duos-vazio': (t, show) => show(t, const ShellPage(), tab: AppTab.duos),
    'Duo-conversa': (t, show) =>
        show(t, const DuoPage('egeon'), computer: duoComputer()),
    'Duo-pergunta': (t, show) => show(
      t,
      const DuoPage('egeon'),
      computer: duoComputer(
        first: designDuo(
          jobs: [
            workingJob(
              state: 'asking',
              question: 'Qual ambiente uso no teste: sandbox ou produção?',
            ),
          ],
        ),
      ),
    ),
    'Duo-calado': (t, show) =>
        show(t, const DuoPage('clarinha'), computer: duoComputer()),
    'Duo-tarefas': (t, show) => show(
      t,
      const DuoPage('egeon', side: DuoSide.jobs),
      computer: duoComputer(),
    ),
    'Duo-resultado': (t, show) => _result(t, show),
    'Duo-resultado-escolhido': (t, show) async {
      final page = await _result(t, show);
      await t.tap(find.byKey(const ValueKey('page-pick')));
      page.pick();
      await settle(t);
    },
    'Duo-resultado-citado': (t, show) async {
      final page = await _result(t, show);
      await t.tap(find.byKey(const ValueKey('page-pick')));
      page.pick();
      await settle(t);
      await t.tap(find.byKey(const ValueKey('page-cite')));
      await settle(t);
    },
    'Duo-resultado-subindo': (t, show) => show(
      t,
      const DuoPage('egeon', side: DuoSide.results, job: 'busca'),
      computer: duoComputer(),
    ),
    'Duo-resultado-documento': (t, show) => show(
      t,
      const DuoPage('egeon', side: DuoSide.results, job: 'busca'),
      computer: duoComputer(first: designDuo(jobs: [readyJob(web: false)])),
    ),
    'Duo-bancada': (t, show) =>
        show(t, const BenchPage(benchId: 'vitrine'), computer: duoComputer()),
    'Duo-assumida': (t, show) => show(
      t,
      const BenchPage(benchId: 'vitrine'),
      computer: duoComputer(
        first: designDuo(jobs: [workingJob(state: 'with_you')]),
      ),
    ),
    'Time': (t, show) async {
      await show(t, const BenchPage(benchId: 'loja'));
      await t.tap(find.byKey(const ValueKey('team')));
      await settle(t);
    },
    'Time-tirar': (t, show) async {
      await show(t, const BenchPage(benchId: 'loja'));
      await t.tap(find.byKey(const ValueKey('team')));
      await settle(t);
      await t.ensureVisible(find.byKey(const ValueKey('remove-revisor')));
      await t.tap(find.byKey(const ValueKey('remove-revisor')));
      await settle(t);
    },
    'Soltar': (t, show) async {
      await show(t, const BenchPage(benchId: 'loja', side: BenchSide.canvas));
      final card = find.byKey(const ValueKey('card-front'));
      final finger = await t.startGesture(t.getCenter(card));
      await t.pump(const Duration(milliseconds: 600));
      await finger.moveBy(const Offset(20, 20));
      await t.pump();
      await finger.moveTo(
        t.getCenter(find.byKey(const ValueKey('bin'))) - const Offset(80, 30),
      );
      await settle(t);
    },
    'Trazer': (t, show) async {
      await show(t, const BenchPage(benchId: 'loja', side: BenchSide.canvas));
      await t.tap(find.byKey(const ValueKey('team')));
      await settle(t);
      final first = find.byType(ComponentFigure).first;
      await t.ensureVisible(first);
      final finger = await t.startGesture(t.getCenter(first));
      await t.pump(const Duration(milliseconds: 600));
      await finger.moveTo(const Offset(200, 400));
      await settle(t);
    },
    'Fila': (t, show) {
      promptQueues = true;
      addTearDown(() => promptQueues = false);
      return show(t, const BenchPage(benchId: 'loja', side: BenchSide.queue));
    },
    'Ficha': (t, show) =>
        show(t, const AgentPage(benchId: 'loja', agentId: 'front')),
    'Agente': (t, show) =>
        show(t, const AgentSettingsPage(benchId: 'loja', agentId: 'front')),
    'Terminal': (t, show) => show(
      t,
      const TerminalPage(
        benchId: 'loja',
        screen: 'tela.front',
        title: 'front',
        agentId: 'front',
        who: Persona('front', avatar: 'd-pintora-afro', color: 'iris'),
      ),
    ),
    'Processos': (t, show) => show(t, const ProcessesPage(computer: 'MacBook')),
    'Consumo': (t, show) => show(t, const UsagePage(benchId: 'loja')),
    'Consumo-modelo': (t, show) =>
        show(t, const UsagePage(benchId: 'loja', byModel: true)),
    'Ir-para': (t, show) async {
      await show(t, const SearchPage());
      await t.enterText(find.byType(EditableText), 'vit');
      await settle(t);
    },
    'Nova-bancada': (t, show) => show(t, const PickProjectPage()),
    'Nova-bancada-time': (t, show) async {
      await show(t, const PickProjectPage());
      await t.tap(find.text('loja').first);
      await settle(t);
    },
    'Conectar': (t, show) => show(t, PairingPage(scanner: (_, aim) => aim)),
  };

  testWidgets('Previa-deitada cabe na tela', (tester) async {
    await showPhone(
      tester,
      _preview,
      size: const Size(844, 390),
      safe: const EdgeInsets.fromLTRB(47, 0, 47, 21),
    );
    await snap(tester, 'Previa-deitada');
    await leavePhone(tester);
  });

  for (final MapEntry(key: name, value: open) in screens.entries) {
    testWidgets('$name cabe na tela', (tester) async {
      await open(tester, showPhone);
      await snap(tester, name);
      await leavePhone(tester);
    });
    testWidgets('$name cabe num celular pequeno com letra grande', (
      tester,
    ) async {
      await open(
        tester,
        (t, page, {computer, tab = AppTab.home, trouble, pages}) => showPhone(
          t,
          page,
          computer: computer,
          tab: tab,
          trouble: trouble,
          pages: pages,
          size: const Size(320, 640),
          text: 1.3,
        ),
      );
      await leavePhone(tester);
    });
  }
}

/// A página da loja aberta na prévia.
Future<FakePage> _page(WidgetTester t, _Show show) async {
  final pages = FakePages();
  await show(
    t,
    _preview,
    computer: designComputer(seen: designPage),
    pages: pages,
  );
  pages.page.at(designPage);
  await settle(t);
  return pages.page;
}

/// O resultado da busca, com o site já de pé.
Future<FakePage> _result(WidgetTester t, _Show show) async {
  final pages = FakePages();
  await show(
    t,
    const DuoPage('egeon', side: DuoSide.results, job: 'busca'),
    computer: duoComputer(
      first: designDuo(showing: {'task': 'busca', 'state': 'open'}),
    ),
    pages: pages,
  );
  pages.page.at(designPage);
  await settle(t);
  return pages.page;
}

const _preview = BenchPage(benchId: 'loja', side: BenchSide.preview);

class _Gate extends StatelessWidget {
  const _Gate(this.state);

  final AccessState state;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => AccessCubit(const _Nobody()),
    child: LockPage(state: state),
  );
}

class _Nobody implements OwnerCheck {
  const _Nobody();

  @override
  Future<OwnerAnswer> ask(String reason) async => OwnerAnswer.no;
}

Future<void> _library(WidgetTester t, _Show show, String section) async {
  await show(t, const ShellPage(), tab: AppTab.library);
  await t.tap(find.text(section).first);
  await settle(t);
}

typedef _Show =
    Future<void> Function(
      WidgetTester tester,
      Widget page, {
      FakeComputer? computer,
      AppTab tab,
      RemoteTrouble? trouble,
      FakePages? pages,
    });
