import 'package:egeon_deck/commons/widgets/eg/menu.dart';
import 'package:egeon_deck/commons/widgets/eg/talk_button.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_send_mode_cubit.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_composer.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_talk.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

const _front = ChatParticipantInfo(
  id: 'front',
  address: 'deck/front',
  isAgent: true,
);

final _talkButton = find.byType(TalkButton);
final _pill = find.byKey(const ValueKey('composer-send-pill'));
final _send = find.byKey(const ValueKey('composer-send'));

void main() {
  final picked = <String>[];

  Future<List<String>> mount(
    WidgetTester tester, {
    VoidCallback? start,
    bool talking = false,
    ChatSendMode? mode,
  }) async {
    final sent = <String>[];
    await tester.pumpWidget(
      egHost(
        fill: true,
        ChatComposer(
          target: _front,
          participants: const [_front],
          onSend: sent.add,
          mode: mode,
          talkStarter: (builder) => builder(start),
          talk: talking
              ? ChatTalk(
                  agent: 'front',
                  stage: const SizedBox(),
                  controls: const [Text('controles')],
                  menu: () => [
                    MenuItem(
                      'Voz masculina',
                      onSelected: () => picked.add('male'),
                    ),
                  ],
                )
              : null,
        ),
      ),
    );
    await tester.pump();
    return sent;
  }

  testEg('com o campo vazio, o botão abre a voz; com texto, é o enviar', (
    tester,
  ) async {
    var started = 0;
    final sent = await mount(tester, start: () => started++);
    expect(_pill, findsNothing);
    await tester.tap(_talkButton);
    expect(started, 1);
    await tester.enterText(find.byType(EditableText), 'oi');
    await tester.pump();
    expect(_talkButton, findsNothing);
    await tester.tap(_send);
    await tester.pump();
    expect(sent, ['oi']);
    expect(_talkButton, findsOneWidget);
  });

  testEg('sem voz instalada, ou pondo na fila, só o enviar', (tester) async {
    await mount(tester);
    expect(_talkButton, findsNothing);
    expect(_pill, findsOneWidget);
    await mount(tester, start: () {}, mode: const SendToQueue());
    expect(_talkButton, findsNothing);
  });

  testEg('na conversa por voz a barra tem uma linha e ainda manda texto', (
    tester,
  ) async {
    final sent = await mount(tester, start: () {}, talking: true);
    expect(find.text('Digite'), findsOneWidget);
    expect(find.text('controles'), findsOneWidget);
    expect(_talkButton, findsNothing);
    expect(_send, findsNothing);
    expect(
      tester.getSize(find.byKey(const ValueKey('composer-card'))).height,
      lessThanOrEqualTo(56),
    );
    await tester.enterText(find.byType(EditableText), 'veja o log');
    await tester.pump();
    await tester.tap(_send);
    await tester.pump();
    expect(sent, ['veja o log']);
  });

  testEg('as vozes ficam no menu do "+"', (tester) async {
    await mount(tester, talking: true);
    await tester.tap(find.bySemanticsLabel('Anexar, comandos e voz'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Voz masculina'));
    expect(picked, ['male']);
  });
}
