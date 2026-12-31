import 'dart:async';

import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/dictation.dart';
import 'package:egeon_deck/features/chat/domain/errors/chat_error.dart';
import 'package:egeon_deck/features/chat/domain/usecase/dictate.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_dictation_cubit.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_voice_cubit.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_composer.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/dictation_button.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_dictation_repository.dart';

const _front = ChatParticipantInfo(
  id: 'front',
  address: 'deck/front',
  isAgent: true,
);

final _mic = find.byKey(const ValueKey('composer-dictate'));
final _oldMic = find.byKey(const ValueKey('composer-mic'));
final _talk = find.byKey(const ValueKey('composer-talk'));
final _send = find.byKey(const ValueKey('composer-send'));

void main() {
  late FakeDictationRepository core;
  late ChatDictationCubit cubit;
  late List<String> sent;

  Future<void> mount(WidgetTester tester) async {
    core = FakeDictationRepository();
    cubit = ChatDictationCubit(dictate: Dictate(core));
    sent = [];
    addTearDown(() => unawaited(cubit.close()));
    await tester.pumpWidget(
      egHost(
        fill: true,
        BlocBuilder<ChatDictationCubit, ChatDictationState>(
          bloc: cubit,
          builder: (context, _) => ChatComposer(
            target: _front,
            participants: const [_front],
            onSend: sent.add,
            voice: const VoiceReady('front'),
            talkStarter: (builder) => builder(() {}),
            dictation: ComposerDictation.of(cubit),
          ),
        ),
      ),
    );
  }

  String field(WidgetTester tester) =>
      tester.widget<EditableText>(find.byType(EditableText)).controller.text;

  testEg('o microfone dita ao lado do botão de conversar', (tester) async {
    await mount(tester);
    expect(_mic, findsNothing);
    expect(_oldMic, findsOneWidget, reason: 'sem a nossa voz, a do CLI');

    core.push(null);
    await tester.pump();
    expect(_oldMic, findsNothing);
    expect(_talk, findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'Spec:');
    await tester.tap(_mic);
    core.push(DictationPhase.recording);
    await tester.pump();
    expect(find.textContaining('Ditando'), findsOneWidget);
    core.push(DictationPhase.recording, text: 'Dois campos.');
    core.push(DictationPhase.recording, text: 'Dois campos.');
    await tester.pump();
    expect(field(tester), 'Spec: Dois campos.');

    await tester.tap(_mic);
    core.push(DictationPhase.finishing, text: 'Dois campos.');
    core.push(DictationPhase.done, text: 'Dois campos. E um botão.');
    await tester.pump();
    expect(field(tester), 'Spec: Dois campos. E um botão.');
    expect(core.sent, ['start', 'finish']);
    expect(sent, isEmpty, reason: 'quem manda é você');
  });

  testEg('enviar ditando espera o fim da fala', (tester) async {
    await mount(tester);
    core.push(null);
    await tester.pump();
    await tester.tap(_mic);
    core.push(DictationPhase.recording);
    await tester.pump();
    expect(_talk, findsNothing);
    await tester.tap(_send);
    await tester.pump();
    expect(sent, isEmpty);
    core.push(DictationPhase.done, text: 'Faz o login.');
    await tester.pump();
    await tester.pump();
    expect(sent, ['Faz o login.']);
    expect(field(tester), isEmpty);
  });

  testEg('a recusa e a falha se mostram, e o texto fica', (tester) async {
    await mount(tester);
    core.push(null);
    await tester.pump();
    core.refusal = const ChatRefused('Encerre a conversa por voz para ditar');
    await tester.tap(_mic);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Encerre a conversa'), findsOneWidget);

    core.refusal = null;
    await tester.tap(_mic);
    core.push(DictationPhase.recording, text: 'Metade');
    await tester.pump();
    await tester.tap(_send);
    core.push(DictationPhase.failed, text: 'Metade', notice: 'A voz caiu');
    await tester.pump();
    await tester.pump();
    expect(find.text('A voz caiu'), findsOneWidget);
    expect(field(tester), 'Metade');
    expect(sent, isEmpty);
  });

  test('fechar o campo ditando fecha o microfone', () async {
    core = FakeDictationRepository();
    cubit = ChatDictationCubit(dictate: Dictate(core));
    core.push(null);
    cubit.toggle();
    await cubit.close();
    expect(core.sent, ['start', 'cancel']);
  });
}
