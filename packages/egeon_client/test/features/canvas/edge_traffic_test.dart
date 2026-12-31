import 'dart:ui';

import 'package:egeon_client/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_flow.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_layout.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_traffic.dart';
import 'package:egeon_client/features/node/card/domain/entities/card_activity.dart';
import 'package:flutter_test/flutter_test.dart';

CanvasCard _card(String id, Rect frame, {List<String> talkingTo = const []}) =>
    CanvasCard(
      id: id,
      kind: NodeKind.agent,
      address: 'loja/$id',
      frame: frame,
      activity: CardActivity.fromMap({
        'state': 'working',
        'talking_to': talkingTo,
      }),
    );

void main() {
  const link = EdgeLink(a: 'back', b: 'front', bToA: true);
  const left = Rect.fromLTWH(0, 0, 300, 200);
  const right = Rect.fromLTWH(600, 0, 300, 200);

  test('ninguém esperando, nada corre', () {
    final cards = [_card('back', left), _card('front', right)];
    expect(EdgeTraffic.of(const [link], cards), isEmpty);
  });

  test('corre de quem falou para quem deve a resposta', () {
    expect(
      EdgeTraffic.of(
        const [link],
        [
          _card('back', left, talkingTo: ['loja/front']),
          _card('front', right),
        ],
      ),
      {link: EdgeTraffic.aToB},
    );
    expect(
      EdgeTraffic.of(
        const [link],
        [
          _card('back', left),
          _card('front', right, talkingTo: ['loja/back']),
        ],
      ),
      {link: EdgeTraffic.bToA},
    );
  });

  test('esperar alguém de outra ligação não mexe nesta', () {
    final cards = [
      _card('back', left, talkingTo: ['loja/revisor', 'outra/front']),
      _card('front', right),
    ];
    expect(EdgeTraffic.of(const [link], cards), isEmpty);
  });

  test('os traços andam no sentido da conversa, de qualquer lado', () {
    // O começo do segundo traço, longe das pontas cortadas.
    double at(Rect a, Rect b, EdgeTraffic traffic, double phase) =>
        EdgeFlow.dashes(
          EdgeLayout.lay(link, a, b),
          traffic,
          phase,
        ).computeMetrics().elementAt(2).getTangentForOffset(0)!.position.dx;
    for (final (a, b) in [(left, right), (right, left)]) {
      final toB =
          at(a, b, EdgeTraffic.aToB, 0.6) - at(a, b, EdgeTraffic.aToB, 0.4);
      final toA =
          at(a, b, EdgeTraffic.bToA, 0.6) - at(a, b, EdgeTraffic.bToA, 0.4);
      expect(toB.sign, (b.left - a.left).sign);
      expect(toA.sign, (a.left - b.left).sign);
    }
  });
}
