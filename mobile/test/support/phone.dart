import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_theme.dart';
import 'package:egeon_ds/theme/egeon_type.dart';
import 'package:egeon_mobile/commons/texts.dart';
import 'package:egeon_mobile/commons/widgets/ticking.dart';
import 'package:egeon_mobile/core/adapters/dependencies.dart';
import 'package:egeon_mobile/core/adapters/injector.dart';
import 'package:egeon_mobile/core/cubits/duos_cubit.dart';
import 'package:egeon_mobile/core/cubits/session_cubit.dart';
import 'package:egeon_mobile/core/cubits/tab_cubit.dart';
import 'package:egeon_mobile/core/cubits/team_cubit.dart';
import 'package:egeon_mobile/core/domain/entities/paired_computer.dart';
import 'package:egeon_mobile/core/domain/errors/remote_trouble.dart';
import 'package:egeon_mobile/core/domain/repository/device_vault.dart';
import 'package:egeon_mobile/core/domain/repository/owner_check.dart';
import 'package:egeon_mobile/features/access/presentation/cubit/guard_cubit.dart';
import 'package:egeon_mobile/features/pairing/presentation/cubit/pairing_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import 'design_team.dart';
import 'fake_computer.dart';
import 'fake_pages.dart';

class _Session extends Cubit<SessionState> implements SessionCubit {
  _Session(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Vault implements DeviceVault {
  _Vault({required this.on});

  bool on;

  @override
  Future<bool> guarded() async => on;

  @override
  Future<void> guard({required bool on}) async => this.on = on;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Owner implements OwnerCheck {
  _Owner(this.answer);

  final OwnerAnswer answer;

  @override
  Future<OwnerAnswer> ask(String reason) async => answer;
}

const _mac = PairedComputer(name: 'MacBook', relay: '', room: '', key: '');

/// O que se vê agora, para fotografar.
final phoneShot = GlobalKey();

/// Abre [page] num celular, com o [computer] do outro lado.
Future<void> showPhone(
  WidgetTester tester,
  Widget page, {
  FakeComputer? computer,
  AppTab tab = AppTab.home,
  RemoteTrouble? trouble,
  Size size = const Size(390, 844),
  EdgeInsets safe = const EdgeInsets.only(top: 47, bottom: 34),
  double text = 1,
  bool guarded = false,
  OwnerAnswer owner = OwnerAnswer.yes,
  FakePages? pages,
}) async {
  final border = FakeViewPadding(
    left: safe.left * 2,
    top: safe.top * 2,
    right: safe.right * 2,
    bottom: safe.bottom * 2,
  );
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2
    ..padding = border
    ..viewPadding = border;
  addTearDown(tester.view.reset);
  final fake = computer ?? designComputer();
  setUpDependencies(
    client: fake.client,
    vault: _Vault(on: guarded),
    owner: _Owner(owner),
    pages: pages ?? FakePages(),
  );
  TickingClock.clock = () => designNow;
  addTearDown(() => TickingClock.clock = DateTime.now);
  await tester.pumpWidget(
    RepaintBoundary(
      key: phoneShot,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>(
            create: (_) => _Session(
              SessionPaired(_mac, online: trouble == null, trouble: trouble),
            ),
          ),
          BlocProvider(create: (_) => inject<GuardCubit>()),
          BlocProvider(lazy: false, create: (_) => inject<TeamCubit>()),
          BlocProvider(lazy: false, create: (_) => inject<DuosCubit>()),
          BlocProvider(create: (_) => inject<TabCubit>()..open(tab)),
          BlocProvider(create: (_) => inject<PairingCubit>()),
        ],
        child: WidgetsApp(
          debugShowCheckedModeBanner: false,
          color: EgeonColors.dark.obsidian,
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: const [
            SystemTexts.delegate,
            DefaultWidgetsLocalizations.delegate,
          ],
          textStyle: EgeonType.body.copyWith(
            color: EgeonColors.dark.textPrimary,
          ),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
          builder: (_, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: text,
            maxScaleFactor: text,
            child: Theme(data: EgeonTheme.dark(), child: child!),
          ),
          home: page,
        ),
      ),
    ),
  );
  await settle(tester);
}

/// As imagens carregam fora do relógio do teste, e as animações não param.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  await tester.pump(const Duration(milliseconds: 400));
}

/// Fecha o app e deixa os relógios dele acabarem.
Future<void> leavePhone(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(Injector.reset);
  await tester.pump(const Duration(minutes: 1));
}
