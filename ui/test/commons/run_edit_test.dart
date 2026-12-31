import 'package:egeon_deck/commons/utils/focused_edit.dart';
import 'package:egeon_deck/commons/widgets/eg/text_field.dart';
import 'package:egeon_deck/core/adapters/native_edit.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/eg_host.dart';

class _Native implements NativeEdit {
  var onPage = false;
  final page = <EditAction>[];
  final chain = <EditAction>[];

  @override
  Future<void> send(EditAction action) async => chain.add(action);

  @override
  Future<bool> sendToPage(EditAction action) async {
    if (onPage) page.add(action);
    return onPage;
  }
}

void main() {
  testWidgets('com a página em foco o atalho é dela; fora dela, do campo', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.getData' => {'text': 'colado'},
        'Clipboard.hasStrings' => {'value': true},
        _ => null,
      },
    );
    final composer = TextEditingController(text: 'rascunho');
    addTearDown(composer.dispose);
    await tester.pumpWidget(
      egHost(TextField(controller: composer, autofocus: true)),
    );
    await tester.pump();
    final native = _Native()..onPage = true;

    for (final action in EditAction.values) {
      await runEdit(action, native);
    }
    await tester.pump();
    expect(native.page, EditAction.values);
    expect(composer.text, 'rascunho', reason: 'o campo fica como estava');

    native.onPage = false;
    await runEdit(EditAction.selectAll, native);
    await runEdit(EditAction.paste, native);
    await tester.pump();
    expect(composer.text, 'colado', reason: 'de volta ao campo');
    expect(native.chain, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
