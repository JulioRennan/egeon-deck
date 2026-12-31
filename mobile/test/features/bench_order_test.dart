import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_mobile/features/benches/domain/bench_order.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _bench(
  String id, {
  bool live = true,
  Map<String, Object?> activity = const {},
}) => {
  'id': id,
  'name': id,
  'path': '/x/$id',
  'live': live,
  'exists': true,
  'agents': 1,
  'activity': activity,
};

void main() {
  test('quem espera você vem no topo; o resto segue a ordem do computador', () {
    final org = Organization.fromMap({
      'workspaces': const <Object?>[],
      'orphans': const <Object?>[],
      'workbenches': [
        _bench('parada'),
        _bench('trabalha', activity: {'working': 1}),
        _bench('fechada', live: false, activity: {'attention': 1}),
        _bench('terminou', activity: {'done': 1}),
        _bench('pede', activity: {'attention': 1, 'working': 1}),
        _bench('parada2'),
      ],
      'active': [
        {'workbench': 'parada2', 'state': 'recent'},
        {'workbench': 'parada', 'state': 'recent'},
      ],
    });
    expect(
      [for (final b in liveBenches(org)) b.id],
      ['pede', 'parada2', 'parada', 'trabalha', 'terminou'],
    );
  });
}
