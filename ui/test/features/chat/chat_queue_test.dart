import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';

import 'dart:convert';
import 'dart:io';

import 'package:egeon_deck/features/chat/domain/entities/chat_queue.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_thread.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_update.dart';
import 'package:flutter_test/flutter_test.dart';

// O chat não mostra mais as filas (a coluna é só a Geral e as conversas de cada
// participante); o op `queues` continua chegando do core e tem de ser lido.
void main() {
  setUp(() => promptQueues = true);
  tearDown(() => promptQueues = false);
  test('o op queues da fixture do core vira a lista de filas', () {
    final raw = jsonDecode(
      File('../rust/crates/egeon-core/fixtures/chat/events.json')
          .readAsStringSync(),
    ) as Map<String, Object?>;
    final ops = <Map<String, Object?>>[];
    void walk(Object? node) {
      if (node is Map<String, Object?>) {
        if (node['op'] == 'queues') ops.add(node);
        node.values.forEach(walk);
      } else if (node is List<Object?>) {
        node.forEach(walk);
      }
    }

    walk(raw);
    expect(ops, isNotEmpty);
    for (final map in ops) {
      final op = BlockOp.fromMap(map);
      expect(op, isA<QueuesOp>());
      expect((op as QueuesOp).list.length, (map['list']! as List).length);
    }

    final withItems = [
      for (final map in ops)
        if ((map['list']! as List).isNotEmpty) map,
    ];
    expect(withItems, isNotEmpty, reason: 'a fixture traz filas de verdade');
    for (final map in withItems) {
      for (final raw in map['list']! as List) {
        final item = raw as Map<String, Object?>;
        final read = ChatQueueInfo.fromMap(item);
        expect(read.id, item['id']);
        expect(read.summary, item['summary']);
        expect(read.asking, item['asking']);
      }
    }

    final thread = const ChatThread().apply(
      ChatUpdate(
        workbench: 'w',
        rev: 1,
        ops: [
          BlockOp.fromMap({
            'op': 'queues',
            'list': [
              {'id': 'f', 'summary': '? pergunta', 'asking': true},
            ],
          }),
        ],
      ),
    );
    expect(thread.queues.single.asking, isTrue);
    expect(thread.queues.single.summary, '? pergunta');
  });
}
