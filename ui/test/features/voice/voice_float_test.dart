import 'package:egeon_deck/features/voice/domain/entities/voice_conversation.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/features/voice/presentation/cubit/voice_cubit.dart';
import 'package:egeon_deck/features/voice/presentation/widgets/voice_float.dart';
import 'package:egeon_deck/features/voice/presentation/widgets/voice_orb.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_voice_repository.dart';
import '../../support/inject_fakes.dart';

VoiceConversation talk(
  VoicePhase phase, {
  bool muted = false,
  String? notice,
  VoiceWith partner = const VoiceWithAgent(
    workbenchId: 'b1',
    nodeId: 'revisor',
    bench: 'deck',
  ),
}) => VoiceConversation(
  partner: partner,
  phase: phase,
  voice: 'female',
  options: const [
    VoiceOption(value: 'female', label: 'Feminina'),
    VoiceOption(value: 'male', label: 'Masculina'),
  ],
  muted: muted,
  heard: 'Terminou a revisão?',
  reply: 'Terminei. Achei dois problemas no login e um na senha.',
  notice: notice,
);

void main() {
  late FakeVoiceRepository voice;
  var words = 0;

  Future<void> show(WidgetTester tester, VoiceConversation? value) async {
    voice.push(value);
    await tester.pump();
    await tester.pump();
  }

  Future<void> host(WidgetTester tester, {bool inChat = false}) async {
    voice = FakeVoiceRepository();
    injectFakes(voice: voice);
    await tester.pumpWidget(
      BlocProvider(
        lazy: false,
        create: (_) => inject<VoiceCubit>(),
        child: egHost(
          VoiceFloat(hidden: (_) => inChat, onWords: () => words++),
          fill: true,
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  testEg('fechado não ocupa nada; aberto mostra de quem é a vez', (
    tester,
  ) async {
    await host(tester);
    expect(find.byType(VoiceOrb), findsNothing);
    const texts = {
      VoicePhase.loading: 'Abrindo o microfone…',
      VoicePhase.listening: 'Pode falar',
      VoicePhase.hearing: 'Ouvindo você…',
      VoicePhase.thinking: 'Trabalhando na resposta…',
      VoicePhase.speaking: 'Toque para interromper',
      VoicePhase.failed: 'A conversa parou',
    };
    for (final MapEntry(:key, :value) in texts.entries) {
      await show(tester, talk(key));
      expect(find.text(value), findsOneWidget);
    }
    expect(find.text('revisor · deck'), findsOneWidget);
    await show(tester, talk(VoicePhase.listening, muted: true));
    expect(find.text('Microfone desligado'), findsOneWidget);
    await show(tester, null);
    expect(find.byType(VoiceOrb), findsNothing);
  });

  testEg('o anel gira só enquanto o microfone abre', (tester) async {
    await host(tester);
    final ring = find.byKey(const ValueKey('voice-loading'));
    await show(tester, talk(VoicePhase.loading));
    expect(ring, findsOneWidget);
    await show(tester, talk(VoicePhase.listening));
    expect(ring, findsNothing);
  });

  testEg('com o chat da conversa à vista, quem a mostra é ele', (tester) async {
    await host(tester, inChat: true);
    await show(tester, talk(VoicePhase.listening));
    expect(find.byType(VoiceOrb), findsNothing);
  });

  testEg('mudo, voz, interromper na esfera e encerrar', (tester) async {
    await host(tester);
    await show(tester, talk(VoicePhase.listening));
    expect(find.byKey(const ValueKey('voice-interrupt')), findsNothing);
    await tap(tester, 'voice-mute');
    await tap(tester, 'voice-menu');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Voz masculina'));
    await tester.pump(const Duration(milliseconds: 300));
    await show(tester, talk(VoicePhase.speaking));
    await tap(tester, 'voice-interrupt');
    await tap(tester, 'voice-close');
    expect(voice.sent, ['mute true', 'voice male', 'interrupt', 'stop']);
  });

  testEg('o menu leva à pronúncia, com o microfone fechado enquanto isso', (
    tester,
  ) async {
    await host(tester);
    await show(tester, talk(VoicePhase.listening));
    await tap(tester, 'voice-menu');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Corrigir pronúncia…'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(words, 1);

    final cubit = tester
        .element(find.byKey(const ValueKey('voice-float')))
        .read<VoiceCubit>();
    await cubit.pausedDuring(() async => voice.sent.add('janela'));
    expect(voice.sent, ['mute true', 'janela', 'mute false']);
    voice.sent.clear();
    await show(tester, talk(VoicePhase.listening, muted: true));
    await cubit.pausedDuring(() async {});
    expect(voice.sent, isEmpty, reason: 'mudo por você continua mudo');
  });

  testEg('na falha, o motivo e tentar de novo', (tester) async {
    await host(tester);
    await show(
      tester,
      talk(VoicePhase.failed, notice: 'A voz caiu; o motivo está no log.'),
    );
    expect(find.text('A voz caiu; o motivo está no log.'), findsOneWidget);
    await tap(tester, 'voice-retry');
    expect(voice.sent, ['start b1/revisor']);
  });

  testEg('com o Duo, diz o nome dele e tenta de novo com ele', (tester) async {
    await host(tester);
    const duo = VoiceWithDuo(id: 'egeon', name: 'Egeon');
    await show(tester, talk(VoicePhase.failed, partner: duo));
    expect(find.text('Egeon'), findsOneWidget);
    await tap(tester, 'voice-retry');
    expect(voice.sent, ['start duo egeon']);
  });
}
