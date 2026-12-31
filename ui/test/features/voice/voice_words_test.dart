import 'package:egeon_deck/commons/widgets/eg/toggle.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/features/home/presentation/widgets/settings_dialog.dart';
import 'package:egeon_deck/features/update/presentation/cubit/update_cubit.dart';
import 'package:egeon_deck/features/usage/presentation/cubit/limits_cubit.dart';
import 'package:egeon_deck/features/voice/domain/entities/voice_words.dart';
import 'package:egeon_deck/features/voice/domain/errors/voice_error.dart';
import 'package:egeon_deck/features/voice/domain/repository/socket_voice_words_repository.dart';
import 'package:egeon_deck/features/voice/presentation/cubit/voice_words_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_app_repository.dart';
import '../../support/fake_voice_words_repository.dart';
import '../../support/inject_fakes.dart';
import '../../support/protocol_fixtures.dart';
import '../../support/pump.dart';
import '../../support/socket_fixture_harness.dart';

Future<void> _open(WidgetTester tester, FakeVoiceWordsRepository words) async {
  tester.view
    ..physicalSize = const Size(1100, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  injectFakes(app: FakeAppRepository(), voiceWords: words);
  addTearDown(Injector.reset);
  await tester.pumpWidget(
    egHost(
      fill: true,
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => inject<UpdateCubit>()),
          BlocProvider(create: (_) => inject<LimitsCubit>()),
          BlocProvider(create: (_) => inject<VoiceWordsCubit>()),
        ],
        child: Center(child: SettingsPanel(onClose: () {})),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Finder _field(int at) => find.byType(EditableText).at(at);

void main() {
  testWidgets('sem voz no computador a seção não aparece', (tester) async {
    await _open(tester, FakeVoiceWordsRepository());
    expect(find.text('Sistema'), findsOneWidget);
    expect(find.text('Voz'), findsNothing);
  });

  testWidgets('adiciona, ouve, corrige e remove', (tester) async {
    final words = FakeVoiceWordsRepository(const [VoiceWord('cache', 'késh')]);
    await _open(tester, words);
    await tester.tap(find.text('Voz'));
    await tester.pump();
    expect(find.text('Pronúncia da voz'), findsOneWidget);

    await tester.tap(find.byType(Toggle));
    await tester.pump();
    await tester.pump();
    expect(words.agents, isTrue);
    expect(tester.widget<Toggle>(find.byType(Toggle)).on, isTrue);

    await tester.enterText(_field(0), 'JSON');
    await tester.enterText(_field(1), 'jêizon');
    await tester.pump();
    await tester.tap(find.text('Masculina'));
    await tester.pump();
    expect(find.text('cache'), findsNothing, reason: 'o campo filtra a lista');
    expect(find.textContaining('Ainda não está na lista'), findsOneWidget);
    for (final text in ['JSON', 'jêizon']) {
      await tester.tap(find.bySemanticsLabel('Ouvir "$text"'));
      await tester.pump();
    }
    expect(words.heard, ['male: JSON', 'male: jêizon']);
    expect(words.words!.length, 1, reason: 'ouvir não guarda');

    words.refusal = const VoiceRefused('"JSON" já está no dicionário');
    await tester.tap(find.text('Adicionar'));
    await tester.pump();
    expect(find.text('"JSON" já está no dicionário'), findsOneWidget);
    expect(find.text('jêizon'), findsOneWidget, reason: 'o texto não se perde');
    words.refusal = null;
    await tester.tap(find.text('Adicionar'));
    await tester.pump();
    await tester.pump();
    expect(words.words!.map((w) => w.toMap()), [
      {'word': 'cache', 'spoken': 'késh'},
      {'word': 'JSON', 'spoken': 'jêizon'},
    ]);
    expect(find.text('"JSON" já está no dicionário'), findsNothing);

    for (final text in ['cache', 'késh']) {
      await tester.tap(find.bySemanticsLabel('Ouvir "$text"'));
      await tester.pump();
    }
    expect(words.heard.skip(2), ['male: cache', 'male: késh']);

    await tester.enterText(_field(0), 'json');
    await tester.enterText(_field(1), 'djêisson');
    await tester.pump();
    await tester.tap(find.text('Corrigir'));
    await tester.pump();
    await tester.pump();
    expect(words.words!.last.toMap(), {'word': 'JSON', 'spoken': 'djêisson'});
    expect(words.words!.length, 2, reason: 'a que já existe não se repete');

    await tester.enterText(_field(2), 'quéche');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump();
    expect(words.words!.first.spoken, 'quéche');

    await tester.tap(find.bySemanticsLabel('Remover cache'));
    await tester.pump();
    await tester.pump();
    expect(words.words!.map((w) => w.word), ['JSON']);
    expect(tester.takeException(), isNull);
  });

  test('fala o protocolo do core', () async {
    final harness = await SocketHarness.start();
    addTearDown(harness.dispose);
    final repository = SocketVoiceWordsRepository(harness.client);
    final commands = loadProtocolFixture('commands');
    final seen = <VoiceWords>[];
    final sub = repository.watch().listen(seen.add);
    await pump();
    expect(
      withoutId(harness.connection.sent.last),
      withoutId(commands['subscribe_voice_words']!),
    );
    harness.connection.say(loadProtocolFixture('events')['voice_words']!);
    await pump();
    expect(seen.single.available, isTrue);
    expect(seen.single.words.single.spoken, 'quéche');
    expect(seen.single.agents, isTrue);
    expect(seen.single.trying!.playing, isTrue);
    for (final (name, act) in [
      (
        'set_voice_words',
        () => repository.save(const [VoiceWord('cache', 'quéche')]),
      ),
      ('voice_words_agents', () => repository.allowAgents(on: true)),
      ('try_voice_word', () => repository.listen('quéche', voice: 'male')),
    ]) {
      act().ignore();
      await pump();
      expect(
        withoutId(harness.connection.sent.last),
        withoutId(commands[name]!),
      );
    }
    await sub.cancel();
  });
}
