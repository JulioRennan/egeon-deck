import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/icons.dart';

/// Os testes da prévia medem com as fontes do app: com a Ahem cada letra é
/// um quadrado e a caixa de comentário estoura só aqui.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> load(String family, String asset) async {
    final loader = FontLoader(family)..addFont(rootBundle.load(asset));
    await loader.load();
  }

  await load('Noto Sans', 'packages/egeon_ds/fonts/NotoSans-Variable.ttf');
  await load(
    'JetBrains Mono',
    'packages/egeon_ds/fonts/JetBrainsMono-Variable.ttf',
  );
  useAppIcons();
  await testMain();
}
