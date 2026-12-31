import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/icons.dart';

/// Os testes de skills medem com as fontes do app: com a Ahem cada letra é um
/// quadrado e as abas e os nomes do painel de 380 estouram só aqui.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> load(String family, String asset) async {
    final loader = FontLoader(family)..addFont(rootBundle.load(asset));
    await loader.load();
  }

  await load('Noto Sans', 'assets/fonts/NotoSans-Variable.ttf');
  await load('JetBrains Mono', 'assets/fonts/JetBrainsMono-Variable.ttf');
  useAppIcons();
  await testMain();
}
