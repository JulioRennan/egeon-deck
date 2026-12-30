import 'dart:async';

import 'package:egeon_deck/features/chat/domain/entities/dictation.dart';
import 'package:egeon_deck/features/chat/domain/repository/dictation_repository.dart';

/// O ditado de mentira: o teste empurra o que o core mandaria. Nada escuta.
class FakeDictationRepository implements DictationRepository {
  final _changes = StreamController<DictationStatus>.broadcast(sync: true);
  final sent = <String>[];
  String? key;
  Object? refusal;

  void push(DictationPhase? phase, {String text = '', String? notice}) =>
      _changes.add(
        DictationStatus(
          available: true,
          current: phase == null
              ? null
              : DictationText(
                  key: key!,
                  phase: phase,
                  text: text,
                  notice: notice,
                ),
        ),
      );

  @override
  Stream<DictationStatus> watch() => _changes.stream;

  @override
  Future<void> start(String key) async {
    this.key = key;
    sent.add('start');
    if (refusal case final refusal?) throw refusal;
  }

  @override
  Future<void> finish(String key) async => sent.add('finish');

  @override
  Future<void> cancel(String key) async => sent.add('cancel');
}
