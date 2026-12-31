import 'dart:async';

import 'package:egeon_deck/features/voice/domain/entities/voice_conversation.dart';
import 'package:egeon_deck/features/voice/domain/repository/voice_repository.dart';

/// O modo voz de mentira: o teste empurra o que o core mandaria e lê os gestos.
/// Nada escuta nem toca.
class FakeVoiceRepository implements VoiceRepository {
  final _changes = StreamController<VoiceConversation?>.broadcast();
  final sent = <String>[];

  void push(VoiceConversation? conversation) => _changes.add(conversation);

  @override
  Stream<VoiceConversation?> watch() => _changes.stream;

  @override
  Future<void> start({
    required String workbenchId,
    required String nodeId,
  }) async => sent.add('start $workbenchId/$nodeId');

  @override
  Future<void> startDuo(String duo) async => sent.add('start duo $duo');

  @override
  Future<void> stop() async => sent.add('stop');

  @override
  Future<void> interrupt() async => sent.add('interrupt');

  @override
  Future<void> setMuted({required bool on}) async => sent.add('mute $on');

  @override
  Future<void> chooseVoice(String voice) async => sent.add('voice $voice');
}
