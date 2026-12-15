import 'package:egeon_deck/commons/widgets/code_editor.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

/// O embrulho do re_editor: o texto chega pelo método de entrada em deltas
/// (tecla morta do macOS), a revisão só muda com o texto e o somente leitura
/// não aceita nada.
final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

int _client(WidgetTester t) {
  final call = t.testTextInput.log.lastWhere(
    (c) => c.method == 'TextInput.setClient',
  );
  return (call.arguments as List)[0] as int;
}

Future<void> _delta(
  WidgetTester t,
  String old,
  String text,
  int start,
  int end,
  int caret, {
  int composingStart = -1,
  int composingEnd = -1,
}) async {
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        SystemChannels.textInput.name,
        SystemChannels.textInput.codec.encodeMethodCall(
          MethodCall('TextInputClient.updateEditingStateWithDeltas', <Object?>[
            _client(t),
            {
              'deltas': [
                {
                  'oldText': old,
                  'deltaText': text,
                  'deltaStart': start,
                  'deltaEnd': end,
                  'selectionBase': caret,
                  'selectionExtent': caret,
                  'selectionAffinity': 'TextAffinity.downstream',
                  'selectionIsDirectional': false,
                  'composingBase': composingStart,
                  'composingExtent': composingEnd,
                },
              ],
            },
          ]),
        ),
        (_) {},
      );
  await t.pump();
}

Future<void> _mount(
  WidgetTester tester,
  CodeEditorController controller, {
  bool readOnly = false,
}) async {
  final focus = FocusNode();
  addTearDown(focus.dispose);
  await tester.pumpWidget(
    egHost(
      CodeEditorView(
        controller: controller,
        language: 'typescript',
        readOnly: readOnly,
        focusNode: focus,
        barColor: (line) => line == 1 ? const Color(0x00000000) : null,
      ),
    ),
  );
  focus.requestFocus();
  await tester.pump();
  controller.selectLines((from: 1, to: 1));
  await tester.pump();
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  testWidgets('tecla morta: ´ + a vira á', (tester) async {
    final controller = CodeEditorController('x');
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    controller.revealLine(1);
    await tester.pump();
    final before = controller.textRevision;
    await _delta(
      tester,
      controller.text,
      '´',
      1,
      1,
      2,
      composingStart: 1,
      composingEnd: 2,
    );
    await _delta(tester, controller.text, 'á', 1, 2, 2);
    expect(controller.text.endsWith('á'), isTrue, reason: controller.text);
    expect(controller.textRevision, greaterThan(before));
    await _unmount(tester);
  }, variant: macOS);

  testWidgets('somente leitura não muda o texto', (tester) async {
    final controller = CodeEditorController('x');
    addTearDown(controller.dispose);
    await _mount(tester, controller, readOnly: true);
    final hasClient = tester.testTextInput.log.any(
      (c) => c.method == 'TextInput.setClient',
    );
    if (hasClient) await _delta(tester, 'x', 'y', 1, 1, 2);
    expect(controller.text, 'x');
    await _unmount(tester);
  }, variant: macOS);

  test('CRLF fica CRLF e a troca de fora mantém a linha', () {
    final controller = CodeEditorController('a\r\nb\r\nc');
    addTearDown(controller.dispose);
    expect(controller.text, 'a\r\nb\r\nc');
    controller.selectLines((from: 3, to: 3));
    controller.replaceText('a\r\nb\r\nc\r\nd');
    expect(controller.cursor.line, 3);
  });
}
