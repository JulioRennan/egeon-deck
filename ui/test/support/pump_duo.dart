import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/duo_presence_cubit.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/duo_screen_cubit.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/duos_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'eg_host.dart';
import 'fake_duo_repository.dart';
import 'inject_fakes.dart';

/// Monta [child] com o que a casca reparte aos Duos e espera a primeira
/// notícia. Devolve o cubit da tela, para o teste ver onde ela está.
Future<DuoScreenCubit> pumpDuo(
  WidgetTester tester,
  FakeDuoRepository repository,
  Widget child, {
  Size size = const Size(1000, 800),
  String? open,
  bool fill = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  injectFakes(duo: repository);
  final screen = inject<DuoScreenCubit>();
  if (open != null) screen.show(open);
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<DuosCubit>(create: (_) => inject(), lazy: false),
        BlocProvider<DuoScreenCubit>(create: (_) => screen),
        BlocProvider<DuoPresenceCubit>(create: (_) => inject()),
      ],
      child: egHost(child, size: size, fill: fill),
    ),
  );
  await settleDuo(tester);
  return screen;
}

/// O que chega do repositório falso leva um par de quadros até a tela.
Future<void> settleDuo(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Finder byKey(String key) => find.byKey(ValueKey(key));
