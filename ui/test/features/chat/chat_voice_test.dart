import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';

import 'dart:async';

import 'package:egeon_deck/commons/widgets/eg/attention_ring.dart';
import 'package:egeon_deck/commons/widgets/eg/toast.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_voice.dart';
import 'package:egeon_deck/features/chat/domain/errors/chat_error.dart';
import 'package:egeon_deck/features/chat/domain/usecase/chat_actions.dart';
import 'package:egeon_deck/features/chat/domain/usecase/watch_chat.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_conversation_cubit.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_voice_cubit.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fake_chat_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/pump.dart';
import 'chat_page_test.dart' show deliver, mount;

ChatParticipantInfo _agent(String id, {bool voice = false}) =>
    ChatParticipantInfo.fromMap({
      'id': id,
      'address': 'deck/$id',
      'is_agent': true,
      if (voice) 'voice': true,
    });

final _mic = find.byKey(const ValueKey('composer-mic'));
final _status = find.byKey(const ValueKey('voice-status'));
final _time = find.byKey(const ValueKey('voice-time'));

const _recording = 'Gravando para front · solte para enviar';

/// O chat com `front` em foco (com voz, se [voice]) e `back` sem ela.
Future<FakeChatRepository> _open(
  WidgetTester tester, {
  bool voice = true,
  Size size = const Size(1000, 640),
}) async {
  final repository = await mount(tester, size: size);
  await deliver(
    tester,
    repository,
    1,
    [prompt(0)],
    participants: [
      _agent('front', voice: voice),
      _agent('back'),
    ],
  );
  return repository;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

/// O core conta um passo da voz de `front`.
Future<void> _core(
  WidgetTester tester,
  FakeChatRepository repository,
  VoicePhase phase, {
  String message = '',
}) async {
  repository.say(VoiceEvent(node: 'front', phase: phase, message: message));
  await _settle(tester);
}

Future<TestGesture> _press(WidgetTester tester) async {
  final gesture = await tester.startGesture(tester.getCenter(_mic));
  await _settle(tester);
  return gesture;
}

Future<void> _lift(WidgetTester tester, TestGesture gesture) async {
  await gesture.up();
  await _settle(tester);
}

/// Tab passa o "Para" ao próximo agente.
Future<void> _tab(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await _settle(tester);
}

void main() {
  test('quem tem voz vem do core; sem o campo, não tem', () {
    expect(_agent('a').voice, isFalse);
    expect(_agent('a', voice: true).voice, isTrue);
  });

  test('o evento de voz passa ao largo da conversa e não se repete', () async {
    final repository = FakeChatRepository();
    final cubit = ChatConversationCubit(
      workbenchId: 'b1',
      watch: WatchChat(repository),
      actions: ChatActions(repository),
    );
    addTearDown(cubit.close);
    final shown = <ChatConversationState>[];
    final heard = <VoiceEvent>[];
    cubit.stream.listen(shown.add);
    cubit.voiceEvents.listen(heard.add);
    repository.reset(1, [prompt(0)]);
    await pump();
    repository.say(const VoiceEvent(node: 'front', phase: VoicePhase.error));
    await pump();
    expect(heard, hasLength(1));
    expect(shown, hasLength(1), reason: 'a conversa não se reconstrói');
    expect((await cubit.threads.first).voice, isNull);
  });

  test('apertado na conversa privada, o soltar diz que é privado', () async {
    final repository = FakeChatRepository();
    final cubit = ChatVoiceCubit(
      workbenchId: 'b1',
      events: const Stream.empty(),
      actions: ChatActions(repository),
    );
    addTearDown(cubit.close);
    cubit
      ..hold('front', private: true)
      ..release();
    await pump();
    expect(repository.voice, ['hold:front', 'release:front:privado']);
  });

  testWidgets('o microfone só aparece com o destino sendo um agente com voz', (
    tester,
  ) async {
    await _open(tester);
    expect(_mic, findsOneWidget);
    expect(
      tester.getRect(_mic).right,
      lessThanOrEqualTo(
        tester.getRect(find.byKey(const ValueKey('composer-send'))).left,
      ),
    );
    expectHandOnEveryClickable(tester);
    await _tab(tester);
    expect(_mic, findsNothing, reason: 'o back não tem voz');
    await _tab(tester);
    expect(_mic, findsOneWidget);
  });

  testWidgets('sem voz no destino, não há botão', (tester) async {
    await _open(tester, voice: false);
    expect(_mic, findsNothing);
  });

  testWidgets('para todos, fica desabilitado e diz por quê', (tester) async {
    final repository = await _open(tester);
    await tester.tap(find.byKey(const ValueKey('composer-target')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todos').last);
    await tester.pumpAndSettle();
    await _lift(tester, await _press(tester));
    expect(repository.voice, isEmpty);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(_mic));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Escolha um agente em "Para" para falar'), findsOneWidget);
  });

  testWidgets('apertar chama hold; os passos do core até soltar e enviar', (
    tester,
  ) async {
    final repository = await _open(tester);
    expect(_status, findsNothing);
    final gesture = await _press(tester);
    expect(repository.voice, ['hold:front']);
    expect(find.text('Preparando… segure'), findsOneWidget);
    await _core(tester, repository, VoicePhase.enabling);
    expect(find.text('Ligando a voz do CLI… segure'), findsOneWidget);
    await _core(tester, repository, VoicePhase.warming);
    expect(find.text('Preparando… segure'), findsOneWidget);
    expect(_time, findsNothing, reason: 'ainda não ouve');
    await _core(tester, repository, VoicePhase.recording);
    expect(find.text(_recording), findsOneWidget);
    expect(find.byKey(const ValueKey('voice-pulse')), findsOneWidget);
    expect(find.byType(AttentionRing), findsWidgets);
    expect(tester.widget<Text>(_time).data, '00:00');
    await tester.pump(const Duration(seconds: 3));
    expect(tester.widget<Text>(_time).data, '00:03');
    // O mesmo passo repetido não recomeça o relógio.
    await _core(tester, repository, VoicePhase.recording);
    expect(tester.widget<Text>(_time).data, '00:03');
    // Solto longe do botão, solta do mesmo jeito.
    await gesture.moveTo(const Offset(5, 5));
    await _lift(tester, gesture);
    expect(repository.voice, ['hold:front', 'release:front']);
    expect(find.text('Transcrevendo…'), findsOneWidget);
    await _lift(tester, await _press(tester));
    expect(repository.voice, hasLength(2), reason: 'transcrevendo não grava');
    await _core(tester, repository, VoicePhase.sent);
    expect(_status, findsNothing);
    expect(find.text('pergunta 0'), findsOneWidget, reason: 'a thread fica');
  });

  testWidgets('solto antes de gravar, volta ao repouso', (tester) async {
    final repository = await _open(tester);
    final gesture = await _press(tester);
    await _core(tester, repository, VoicePhase.warming);
    await _lift(tester, gesture);
    expect(_status, findsNothing);
    await _core(tester, repository, VoicePhase.idle);
    expect(_status, findsNothing);
    expect(repository.voice, ['hold:front', 'release:front']);
  });

  testWidgets('o aviso de quando liga a voz sobra para ser lido, sem erro', (
    tester,
  ) async {
    const warning = 'Ligando o voice mode do Claude com /voice hold';
    final repository = await _open(tester);
    final gesture = await _press(tester);
    await _core(tester, repository, VoicePhase.enabling, message: warning);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text(warning), findsOneWidget);
    expect(tester.widget<Toast>(find.byType(Toast)).tone, ToastTone.info);
    expect(find.text('Ligando a voz do CLI… segure'), findsOneWidget);
    await _core(tester, repository, VoicePhase.recording);
    expect(find.text(warning), findsOneWidget, reason: 'sobra ao ligar');
    await _lift(tester, gesture);
    expect(repository.voice, ['hold:front', 'release:front']);
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    expect(find.text(warning), findsNothing);
  });

  testWidgets('o recado de quem acabou sem gravar fica depois de soltar', (
    tester,
  ) async {
    const said = 'Voz ligada: segure o botão enquanto fala';
    final repository = await _open(tester);
    final gesture = await _press(tester);
    await _core(tester, repository, VoicePhase.enabling);
    await _core(tester, repository, VoicePhase.idle, message: said);
    expect(find.text(said), findsOneWidget);
    await _lift(tester, gesture);
    expect(find.text(said), findsOneWidget);
    expect(repository.voice, ['hold:front', 'release:front']);
    await tester.pump(const Duration(seconds: 7));
    expect(_status, findsNothing);
  });

  testWidgets('o "enviado" da vez anterior não derruba o botão apertado', (
    tester,
  ) async {
    final repository = await _open(tester);
    final gesture = await _press(tester);
    await _core(tester, repository, VoicePhase.sent);
    await _lift(tester, gesture);
    expect(repository.voice, ['hold:front', 'release:front']);
  });

  testWidgets('o erro do core aparece, sai sozinho e deixa tentar de novo', (
    tester,
  ) async {
    final repository = await _open(tester);
    final gesture = await _press(tester);
    await _core(
      tester,
      repository,
      VoicePhase.error,
      message: 'No speech detected.',
    );
    expect(find.text('No speech detected.'), findsOneWidget);
    await _lift(tester, gesture);
    expect(repository.voice, ['hold:front'], reason: 'o core já encerrou');
    await _lift(tester, await _press(tester));
    expect(repository.voice, ['hold:front', 'hold:front', 'release:front']);
    await _core(tester, repository, VoicePhase.error, message: 'sem áudio');
    await tester.pump(const Duration(seconds: 7));
    expect(_status, findsNothing);
  });

  testWidgets('recusado ao gravar, mostra o texto do core e não solta', (
    tester,
  ) async {
    final repository = await _open(tester);
    repository.refuseVoice = const ChatRefused('o Codex não tem voz');
    await _lift(tester, await _press(tester));
    expect(repository.voice, ['hold:front']);
    expect(find.text('o Codex não tem voz'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    expect(_status, findsNothing);
  });

  testWidgets('solto antes da resposta: o release espera o aceite', (
    tester,
  ) async {
    final repository = await _open(tester);
    repository.answerVoice = Completer<void>();
    await _lift(tester, await _press(tester));
    expect(repository.voice, ['hold:front']);
    repository.answerVoice!.complete();
    await _settle(tester);
    expect(repository.voice, ['hold:front', 'release:front']);
  });

  testWidgets('solto antes da recusa: não solta e fica o motivo dela', (
    tester,
  ) async {
    final repository = await _open(tester);
    repository
      ..answerVoice = Completer<void>()
      ..refuseVoice = const ChatRefused('terminal parado');
    await _lift(tester, await _press(tester));
    repository.answerVoice!.complete();
    await _settle(tester);
    expect(repository.voice, ['hold:front']);
    expect(find.text('terminal parado'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('a janela sem o foco solta', (tester) async {
    final repository = await _open(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final gesture = await _press(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await _settle(tester);
    expect(repository.voice, ['hold:front', 'release:front']);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _lift(tester, gesture);
    expect(repository.voice, hasLength(2));
  });

  testWidgets('o destino trocado no meio não muda quem é solto', (
    tester,
  ) async {
    final repository = await _open(tester);
    final gesture = await _press(tester);
    await _tab(tester);
    expect(_mic, findsOneWidget, reason: 'apertado, o botão fica');
    await _lift(tester, gesture);
    expect(repository.voice, ['hold:front', 'release:front']);
    expect(_mic, findsNothing);
  });

  testWidgets('fechar o chat com o botão apertado solta', (tester) async {
    final repository = await _open(tester);
    await _press(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await _settle(tester);
    expect(repository.voice, ['hold:front', 'release:front']);
  });

  testWidgets('em Fila a voz não vale: ela vai direto ao agente', (
    tester,
  ) async {
    promptQueues = true;
    addTearDown(() => promptQueues = false);
    final repository = await _open(tester);
    await tester.tap(find.byKey(const ValueKey('composer-mode')));
    await _settle(tester);
    await tester.tap(find.text('Pôr na fila'));
    await _settle(tester);
    await _lift(tester, await _press(tester));
    expect(repository.voice, isEmpty);
  });

  testWidgets('na janela mínima do app o microfone cabe', (tester) async {
    await _open(tester, size: const Size(1000, 600));
    final gesture = await _press(tester);
    expect(tester.takeException(), isNull);
    await _lift(tester, gesture);
  });
}
