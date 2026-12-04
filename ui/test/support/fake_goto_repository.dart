import 'dart:async';

import 'package:egeon_deck/features/goto/domain/entities/goto_bench.dart';
import 'package:egeon_deck/features/goto/domain/errors/goto_error.dart';
import 'package:egeon_deck/features/goto/domain/repository/goto_repository.dart';

/// A paleta falsa: o teste dá as bancadas e lê os gestos que a UI mandou. Como
/// o feed do core, quem chega depois recebe a última lista.
class FakeGotoRepository implements GotoRepository {
  final _lists = StreamController<List<GotoBench>>.broadcast();
  List<GotoBench>? last;
  final commands = <String>[];

  /// Faz `open` ser recusado, como o core que não aceita a troca.
  var refuse = false;
  var watchers = 0;

  void push(List<GotoBench> benches) {
    last = benches;
    _lists.add(benches);
  }

  @override
  Stream<List<GotoBench>> watch() => Stream<List<GotoBench>>.multi((out) {
    watchers++;
    if (last case final now?) out.add(now);
    final inner = _lists.stream.listen(out.add);
    out.onCancel = () {
      watchers--;
      return inner.cancel();
    };
  });

  @override
  Future<void> open(String benchId) async {
    if (refuse) throw const GotoRefused('recusado');
    commands.add('abrir:$benchId');
  }

  @override
  Future<void> showChat(String benchId) async => commands.add('chat:$benchId');
}
