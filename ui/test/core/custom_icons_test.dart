import 'dart:io';

import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_deck/core/adapters/custom_icons.dart';
import 'package:egeon_deck/core/adapters/egeon_paths.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/icons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory home;
  setUp(() => home = Directory.systemTemp.createTempSync('egeon-icons'));
  tearDown(() {
    home.deleteSync(recursive: true);
    useAppIcons();
  });

  Future<void> load() => loadIcons(EgeonPaths({'EGEON_HOME': home.path}));

  test('o icons.json da pasta de dados vale por cima do de fábrica', () async {
    File('${home.path}/icons.json')
        .writeAsStringSync('{"sizes": {"md": {"px": 18, "stroke": 2}}}');
    await load();
    expect(EgIconSize.md.px, 18);
    expect(EgIconSize.lg.px, 20);
  });

  test('sem arquivo, ou com um que não vale, fica o de fábrica', () async {
    await load();
    expect(EgIconSize.md.px, 16);
    File('${home.path}/icons.json').writeAsStringSync('{');
    await load();
    expect(EgIconSize.md.px, 16);
  });
}
