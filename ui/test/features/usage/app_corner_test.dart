import 'package:egeon_deck/commons/widgets/eg/toggle.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/features/home/presentation/widgets/app_corner.dart';
import 'package:egeon_deck/features/home/presentation/widgets/settings_dialog.dart';
import 'package:egeon_deck/features/remote/presentation/cubit/remote_cubit.dart';
import 'package:egeon_deck/features/update/presentation/cubit/update_cubit.dart';
import 'package:egeon_client/features/usage/domain/entities/account_limits.dart';
import 'package:egeon_deck/features/usage/presentation/cubit/limits_cubit.dart';
import 'package:egeon_deck/features/usage/presentation/widgets/account_panel.dart';
import 'package:egeon_deck/features/usage/presentation/widgets/spend_bars.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/account_fixtures.dart';
import '../../support/eg_host.dart';
import '../../support/fake_app_repository.dart';
import '../../support/fake_assistant_repository.dart';
import '../../support/fake_remote_repository.dart';
import '../../support/fake_usage_repository.dart';
import '../../support/inject_fakes.dart';

class _Rig {
  final usage = FakeUsageRepository();
  final app = FakeAppRepository();
  final assistant = FakeAssistantRepository();
  final log = <String>[];

  Future<void> pump(
    WidgetTester tester,
    List<Map<String, Object?>> accounts, {
    bool wide = false,
  }) async {
    tester.view
      ..physicalSize = const Size(1100, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    injectFakes(
      usage: usage,
      app: app,
      assistant: assistant,
      remote: FakeRemoteRepository(),
    );
    addTearDown(Injector.reset);
    await tester.pumpWidget(
      egHost(
        fill: true,
        MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => inject<UpdateCubit>()),
            BlocProvider(create: (_) => inject<LimitsCubit>()),
            BlocProvider(create: (_) => inject<RemoteCubit>()),
          ],
          child: Builder(
            builder: (context) => Align(
              alignment: Alignment.bottomLeft,
              child: AppCorner(
                wide: wide,
                onSettings: () => showSettings(
                  context,
                  context.read<UpdateCubit>(),
                  context.read<RemoteCubit>(),
                ),
                onProcesses: () => log.add('processos'),
              ),
            ),
          ),
        ),
      ),
    );
    await push(tester, accounts);
  }

  Future<void> push(
    WidgetTester tester,
    List<Map<String, Object?>> accounts, {
    bool alerts = true,
  }) async {
    usage.limits.add(
      ClaudeAccounts.fromMap({'accounts': accounts, 'week_alerts': alerts}),
    );
    await settle(tester);
  }
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> open(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Provedores e configurações'));
  await settle(tester);
}

Finder _rich(String text) => find.textContaining(text, findRichText: true);

void main() {
  final both = [unlimited(21.6), limited('.claude-personal', 42, 18)];
  final summary = find.byKey(const ValueKey('account-summary'));
  final dot = find.byKey(const ValueKey('account-tight'));

  testWidgets(
    'recolhido é só o ícone; com o menu aberto, o nome e a conta com limite',
    (tester) async {
      await _Rig().pump(tester, both);
      expect(summary, findsNothing);
      expect(dot, findsNothing);
      expect(tester.getSize(find.byType(AppCorner)), const Size(36, 36));
      await tester.pumpWidget(const SizedBox());
      await Injector.reset();
      await _Rig().pump(tester, both, wide: true);
      expect(
        find.descendant(of: summary, matching: find.text('42%')),
        findsOneWidget,
      );
      expect(find.text('Contas e configurações'), findsOneWidget);
    },
  );

  testWidgets('assinatura sem número nunca diz limite desconhecido', (
    tester,
  ) async {
    await _Rig().pump(tester, [waitingFor('.claude-personal')]);
    await open(tester);
    await tester.tap(find.text('Personal'));
    await settle(tester);
    expect(find.text('limite desconhecido'), findsNothing);
    expect(find.text('esperando o número'), findsOneWidget);
    expect(find.byType(SpendBars), findsNothing);
  });

  testWidgets('o menu abre acima do botão, e a conta abre o detalhe ao lado', (
    tester,
  ) async {
    await _Rig().pump(tester, both);
    await open(tester);
    expect(_rich('42% · renova'), findsOneWidget);
    expect(_rich(r'US$ 21,60 hoje'), findsOneWidget);
    final menu = tester.getRect(find.text('Configurações'));
    expect(menu.bottom, lessThan(tester.getRect(find.byType(AppCorner)).top));
    await tester.tap(find.text('Agro key'));
    await settle(tester);
    expect(find.byType(SpendBars), findsOneWidget);
    expect(find.text('limite desconhecido'), findsOneWidget);
    await tester.tap(find.text('Personal'));
    await settle(tester);
    expect(find.byType(SpendBars), findsNothing);
    expect(find.text('7 dias'), findsOneWidget);
    expect(find.text('Configurações'), findsOneWidget, reason: 'segue aberto');
    await tester.tapAt(const Offset(900, 100));
    await settle(tester);
    expect(find.text('Configurações'), findsNothing);
  });

  testWidgets('só a conta clicada fica acesa, e o detalhe acompanha a linha', (
    tester,
  ) async {
    await _Rig().pump(tester, both);
    await open(tester);
    Iterable<Color?> lit() => tester
        .widgetList<Container>(
          find.descendant(
            of: find.byKey(const ValueKey('app-menu')),
            matching: find.byType(Container),
          ),
        )
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.color)
        .where((c) => c == EgeonColors.dark.line);
    expect(lit(), isEmpty);
    await tester.tap(find.text('Agro key'));
    await settle(tester);
    expect(lit(), hasLength(1));
    final menu = tester.getRect(find.byKey(const ValueKey('app-menu')));
    expect(tester.getTopLeft(find.byType(AccountPanel)).dx, menu.right + 6);
    await tester.tap(find.text('Personal'));
    await settle(tester);
    expect(lit(), hasLength(1));
  });

  testWidgets('sem conta o botão existe e leva ao resto', (tester) async {
    final rig = _Rig();
    await rig.pump(tester, []);
    await open(tester);
    expect(find.text('Provedores cadastrados'), findsNothing);
    await tester.tap(find.text('Processos'));
    await settle(tester);
    expect(rig.log, ['processos']);
    expect(find.text('Processos'), findsNothing);
  });

  testWidgets('a semana acabando põe o ponto e o aviso, que se fecha', (
    tester,
  ) async {
    final rig = _Rig();
    await rig.pump(tester, [
      limited('.claude', 31, 82, alert: true),
      limited('.claude-personal', 42, 18),
    ]);
    expect(dot, findsOneWidget);
    expect(_rich('Claude já usou 82% da semana'), findsOneWidget);
    final alert = find.byKey(const ValueKey('account-alert'));
    final toast = tester.getRect(alert);
    final button = tester.getRect(find.byType(AppCorner));
    expect(toast.bottom, button.top - 8);
    expect(toast.left, button.left);
    await tester.tap(find.bySemanticsLabel('Fechar o aviso'));
    expect(rig.usage.dismissed, ['.claude']);
    await rig.push(tester, [limited('.claude', 31, 82)]);
    expect(alert, findsNothing);
    expect(dot, findsOneWidget);
  });

  testWidgets('nas configurações, a chave do aviso vai ao core', (
    tester,
  ) async {
    final rig = _Rig();
    await rig.pump(tester, both);
    await open(tester);
    await tester.tap(find.text('Configurações'));
    await settle(tester);
    await rig.push(tester, both);
    expect(find.text('7 dias'), findsOneWidget);
    expect(find.byType(SpendBars), findsOneWidget);
    await tester.tap(find.byType(Toggle));
    expect(rig.usage.weekAlerts, [false]);
    await rig.push(tester, both, alerts: false);
    expect(tester.widget<Toggle>(find.byType(Toggle)).on, isFalse);
  });

  testWidgets('as configurações só fecham no X', (tester) async {
    await _Rig().pump(tester, both);
    await open(tester);
    await tester.tap(find.text('Configurações'));
    await settle(tester);
    expect(find.byType(SettingsPanel), findsOneWidget);
    await tester.tapAt(const Offset(2, 2));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byType(SettingsPanel), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Fechar'));
    await settle(tester);
    expect(find.byType(SettingsPanel), findsNothing);
  });

  testWidgets(
    'a IA do Egeon troca na hora, e o CLI novo volta ao padrão dele',
    (tester) async {
      final rig = _Rig();
      await rig.pump(tester, both);
      await open(tester);
      await tester.tap(find.text('Configurações'));
      await settle(tester);
      await tester.tap(find.text('IA do Egeon'));
      await settle(tester);
      expect(find.text('B'), findsOneWidget);
      await tester.tap(find.text('Claude Code'));
      await settle(tester);
      await tester.tap(find.text('Codex'));
      await settle(tester);
      expect(find.text('B'), findsNothing);
      expect(find.text('Mini'), findsOneWidget);
      expect(rig.assistant.chosen.single.toMap(), {
        'agent': 'codex',
        'model': 'mini',
      });
    },
  );

  testWidgets('em Sistema ficam a atualização e a limpeza de órfãos', (
    tester,
  ) async {
    final rig = _Rig();
    await rig.pump(tester, both);
    await open(tester);
    await tester.tap(find.text('Configurações'));
    await settle(tester);
    await tester.tap(find.text('Sistema'));
    await settle(tester);
    expect(find.text('Atualizar automaticamente'), findsOneWidget);
    expect(find.text('Limpar processos órfãos'), findsOneWidget);
    expect(find.byType(Toggle), findsNWidgets(2));
  });
}
