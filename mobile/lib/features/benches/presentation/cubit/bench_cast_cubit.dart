import 'dart:async';

import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:egeon_client/core/adapters/event_parsing.dart';
import 'package:egeon_client/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Quem está numa bancada, para os personagens dela aparecerem na lista.
class BenchCastCubit extends Cubit<List<CanvasCard>> {
  BenchCastCubit(EgeonSocketClient client, String bench) : super(const []) {
    final topic = 'workbench/$bench/nodes';
    _subscription = client.subscribe(topic).parsed(topic, _agents).listen(emit);
  }

  late final StreamSubscription<List<CanvasCard>> _subscription;

  static List<CanvasCard> _agents(EgeonMessage event) => [
    for (final node in event['nodes'] as List<Object?>? ?? const [])
      if (CanvasCard.fromNode(node! as Map<String, Object?>) case final card
          when card.kind == NodeKind.agent)
        card,
  ];

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
