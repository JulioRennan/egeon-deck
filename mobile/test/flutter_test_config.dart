import 'dart:async';
import 'dart:convert';

import 'package:egeon_ds/commons/widgets/eg/icon_set.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_computer.dart';

/// Com os ícones e a fonte do app: a de teste tem todo glifo quadrado, e nenhuma linha
/// caberia na largura de um celular.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json'));
  for (final family in (manifest as List).cast<Map<String, Object?>>()) {
    final loader = FontLoader(family['family']! as String);
    for (final font
        in (family['fonts']! as List).cast<Map<String, Object?>>()) {
      loader.addFont(rootBundle.load(font['asset']! as String));
    }
    await loader.load();
  }
  await EgIconSet.load();
  tearDown(() {
    final asked = {...FakeComputer.forbidden};
    FakeComputer.forbidden.clear();
    expect(asked, isEmpty, reason: 'o celular pediu o que é só da janela');
  });
  await testMain();
}
