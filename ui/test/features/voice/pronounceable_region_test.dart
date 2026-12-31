import 'package:egeon_deck/commons/widgets/eg/button.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/features/voice/domain/entities/voice_words.dart';
import 'package:egeon_deck/features/voice/domain/errors/voice_error.dart';
import 'package:egeon_deck/features/voice/presentation/cubit/voice_cubit.dart';
import 'package:egeon_deck/features/voice/presentation/cubit/voice_words_cubit.dart';
import 'package:egeon_deck/features/voice/presentation/widgets/pronounceable_region.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_voice_words_repository.dart';
import '../../support/inject_fakes.dart';

Future<void> _open(WidgetTester tester, FakeVoiceWordsRepository words) async {
  injectFakes(voiceWords: words);
  addTearDown(Injector.reset);
  final focus = FocusNode();
  addTearDown(focus.dispose);
  await tester.pumpWidget(
    egHost(
      fill: true,
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => inject<VoiceCubit>()),
          BlocProvider(lazy: false, create: (_) => inject<VoiceWordsCubit>()),
        ],
        child: PronounceableRegion(
          focusNode: focus,
          child: ListView(
            children: const [
              SizedBox(height: 80),
              Text('deploy, pronto'),
              Text('uma frase inteira com palavras demais para ser um termo'),
              SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _doubleClick(WidgetTester tester) async {
  final at =
      tester.getTopLeft(find.text('deploy, pronto')) + const Offset(8, 8);
  for (var i = 0; i < 2; i++) {
    await tester.tapAt(at, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 60));
  }
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

final _offer = find.text('Corrigir pronúncia');

void main() {
  test('só um termo se corrige, sem a pontuação em volta', () {
    expect(VoiceWord.pick(' "deploy", '), 'deploy');
    expect(VoiceWord.pick('pull request.'), 'pull request');
    expect(VoiceWord.pick('uma frase com cinco palavras'), isNull);
    expect(VoiceWord.pick('uma\noutra'), isNull);
    expect(VoiceWord.pick('123 …'), isNull);
    expect(VoiceWord.pick(''), isNull);
  });

  testWidgets('seleciona, ouve, guarda e desfaz', (tester) async {
    final words = FakeVoiceWordsRepository(const []);
    await _open(tester, words);
    await _doubleClick(tester);
    final offer = find.ancestor(of: _offer, matching: find.byType(Button));
    expect(tester.getSize(offer).width, lessThan(400), reason: 'não estica');
    await tester.tap(_offer);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_offer, findsNothing);

    await tester.enterText(find.byType(EditableText), 'diplói');
    await tester.pump();
    for (final text in ['deploy', 'diplói']) {
      await tester.tap(find.bySemanticsLabel('Ouvir "$text"'));
      await tester.pump();
    }
    expect(words.heard, ['female: deploy', 'female: diplói']);

    words.refusal = const VoiceRefused('não deu');
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(find.text('não deu'), findsOneWidget);
    words.refusal = null;
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(words.words!.single.toMap(), {'word': 'deploy', 'spoken': 'diplói'});
    expect(find.text('Guardar'), findsNothing);

    expect(find.text('"deploy" agora soa "diplói"'), findsOneWidget);
    await tester.tap(find.text('Desfazer'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(words.words, isEmpty);
  });

  testWidgets('a já corrigida abre com o que está guardado', (tester) async {
    await _open(
      tester,
      FakeVoiceWordsRepository(const [VoiceWord('Deploy', 'diplói')]),
    );
    await _doubleClick(tester);
    await tester.tap(_offer);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('diplói'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Guardar'), findsNothing);
  });

  testWidgets('rolar ou clicar fora tira a oferta', (tester) async {
    await _open(tester, FakeVoiceWordsRepository(const []));
    await _doubleClick(tester);
    expect(_offer, findsOneWidget);
    await tester.tapAt(const Offset(300, 400), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(seconds: 1));
    expect(_offer, findsNothing);
    await _doubleClick(tester);
    expect(_offer, findsOneWidget);
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(40);
    await tester.pump(const Duration(seconds: 1));
    expect(_offer, findsNothing);
  });

  testWidgets('sem voz no computador, só a seleção', (tester) async {
    await _open(tester, FakeVoiceWordsRepository());
    await _doubleClick(tester);
    expect(_offer, findsNothing);
  });
}
