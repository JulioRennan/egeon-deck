import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_theme.dart';
import 'package:egeon_ds/theme/egeon_type.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' show Theme;
import 'package:flutter/widgets.dart';

import 'commons/texts.dart';
import 'commons/widgets/screen.dart';
import 'core/adapters/injector.dart';
import 'core/cubits/duos_cubit.dart';
import 'core/cubits/session_cubit.dart';
import 'core/cubits/tab_cubit.dart';
import 'core/cubits/team_cubit.dart';
import 'features/access/presentation/cubit/access_cubit.dart';
import 'features/access/presentation/cubit/guard_cubit.dart';
import 'features/access/presentation/widgets/lock_gate.dart';
import 'features/pairing/presentation/cubit/pairing_cubit.dart';
import 'features/pairing/presentation/page/pairing_page.dart';
import 'features/shell/presentation/page/shell_page.dart';

/// O app: o bloqueio por cima de tudo e, embaixo, parear ou as abas.
class EgeonMobileApp extends StatefulWidget {
  const EgeonMobileApp({this.links, super.key});

  /// Os links `egeon://` que abrem o app; nulo, os do sistema.
  final Stream<Uri>? links;

  @override
  State<EgeonMobileApp> createState() => _EgeonMobileAppState();
}

class _EgeonMobileAppState extends State<EgeonMobileApp> {
  final _access = inject<AccessCubit>();
  final _session = inject<SessionCubit>();
  final _pairing = inject<PairingCubit>();
  final _navigator = GlobalKey<NavigatorState>();
  late final AppLifecycleListener _lifecycle;
  late final List<StreamSubscription<Object?>> _subscriptions;

  /// Fora da frente: o sistema fotografa a tela para o seletor de apps, e
  /// terminal não é coisa para ficar nessa foto.
  var _hidden = false;

  /// Saiu de verdade. O pedido de biometria só tira o app da frente, e a volta
  /// dele não pode pedir de novo: quem cancelou ficaria preso no pedido.
  var _away = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: () => setState(() => _hidden = true),
      onHide: () {
        _away = true;
        _access.left();
      },
      onResume: _resumed,
    );
    _subscriptions = [
      _access.stream.listen(_onAccess),
      _pairing.stream.listen((state) {
        if (state is PairingDone) _session.adopt(state.computer);
      }),
      (widget.links ?? AppLinks().uriLinkStream).listen((link) {
        if (_session.state is! SessionPaired) _pairing.offer('$link');
      }),
    ];
    unawaited(_access.unlock());
  }

  void _resumed() {
    setState(() => _hidden = false);
    final wasAway = _away;
    _away = false;
    _access.returned();
    switch (_access.state) {
      case AccessGranted():
        _session.wake();
      case AccessLocked():
        if (wasAway) unawaited(_access.unlock());
      case AccessAsking():
        break;
    }
  }

  void _onAccess(AccessState state) {
    switch (state) {
      case AccessGranted():
        unawaited(_session.open());
      case AccessLocked():
        _session.lock();
      case AccessAsking():
        break;
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_access.close());
    unawaited(_session.close());
    unawaited(_pairing.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const c = EgeonColors.dark;
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _access),
        BlocProvider.value(value: _session),
        BlocProvider.value(value: _pairing),
        BlocProvider(create: (_) => inject<GuardCubit>()),
        BlocProvider(create: (_) => inject<TeamCubit>()),
        BlocProvider(create: (_) => inject<DuosCubit>()),
        BlocProvider(create: (_) => inject<TabCubit>()),
      ],
      child: WidgetsApp(
        title: 'Egeon',
        debugShowCheckedModeBanner: false,
        color: c.obsidian,
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: const [
          SystemTexts.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        textStyle: EgeonType.body.copyWith(color: c.textPrimary),
        navigatorKey: _navigator,
        pageRouteBuilder: <T>(settings, builder) =>
            CupertinoPageRoute<T>(settings: settings, builder: builder),
        home: const _Root(),
        // A letra grande do sistema vale até onde os botões ainda cabem.
        builder: (context, navigator) => MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Theme(
            data: EgeonTheme.dark(),
            child: BlocBuilder<AccessCubit, AccessState>(
              builder: (context, access) {
                final locked = access is! AccessGranted;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    ExcludeFocus(
                      excluding: locked,
                      child: ExcludeSemantics(
                        excluding: locked,
                        child: navigator,
                      ),
                    ),
                    // Embaixo da passagem: por cima, a tela piscava lisa entre a
                    // biometria aceitar e o mago abrir.
                    if (!locked && _hidden) ColoredBox(color: c.obsidian),
                    LockGate(state: access, hidden: _hidden),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) => BlocBuilder<SessionCubit, SessionState>(
    builder: (context, state) => switch (state) {
      SessionOpening() => const Screen(child: Center(child: Spinner(size: 24))),
      SessionUnpaired() => const PairingPage(),
      SessionPaired() => const ShellPage(),
    },
  );
}
