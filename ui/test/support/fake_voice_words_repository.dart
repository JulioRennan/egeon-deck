import 'dart:async';

import 'package:egeon_deck/features/voice/domain/entities/voice_conversation.dart';
import 'package:egeon_deck/features/voice/domain/entities/voice_words.dart';
import 'package:egeon_deck/features/voice/domain/repository/voice_words_repository.dart';

/// O dicionário de mentira: guarda em memória e não faz som. Sem [words], o
/// computador não tem voz.
class FakeVoiceWordsRepository implements VoiceWordsRepository {
  FakeVoiceWordsRepository([this.words]);

  List<VoiceWord>? words;
  VoiceTrying? trying;
  final heard = <String>[];
  Object? refusal;
  bool agents = false;
  final _changes = StreamController<VoiceWords>.broadcast();

  VoiceWords get _book => VoiceWords(
    available: words != null,
    words: words ?? const [],
    agents: agents,
    options: const [
      VoiceOption(value: 'female', label: 'Feminina'),
      VoiceOption(value: 'male', label: 'Masculina'),
    ],
    trying: trying,
  );

  void push() => _changes.add(_book);

  @override
  Stream<VoiceWords> watch() async* {
    yield _book;
    yield* _changes.stream;
  }

  @override
  Future<void> save(List<VoiceWord> words) async {
    if (refusal case final refusal?) throw refusal;
    this.words = words;
    push();
  }

  @override
  Future<void> allowAgents({required bool on}) async {
    agents = on;
    push();
  }

  @override
  Future<void> listen(String spoken, {required String voice}) async =>
      heard.add('$voice: $spoken');
}
