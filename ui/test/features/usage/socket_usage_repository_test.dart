import 'package:egeon_client/features/usage/domain/entities/usage_view.dart';
import 'package:egeon_client/features/usage/domain/repository/socket_usage_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/protocol_fixtures.dart';
import '../../support/pump.dart';
import '../../support/socket_fixture_harness.dart';

/// O consumo contra a fixture `usage` do core.
void main() {
  late SocketHarness harness;
  late SocketUsageRepository repository;
  final events = loadProtocolFixture('events');

  setUp(() async {
    harness = await SocketHarness.start();
    repository = SocketUsageRepository(harness.client);
  });
  tearDown(() => harness.dispose());

  test(
    'assina workbench/<id>/usage e lê a pastilha e o painel prontos',
    () async {
      final first = repository.watch('1a2b3c4d').first;
      await pump();
      expect(
        harness.connection.sent.single['topic'],
        'workbench/1a2b3c4d/usage',
      );
      harness.connection.say(events['usage']!);
      final view = await first;

      expect(view.pill.text, 'US\$ 1,23');
      expect(view.pill.tooltip, 'Consumo da bancada');

      final panel = view.panel!;
      expect(panel.heading, 'CONSUMO DA BANCADA');
      expect(panel.totalAmount, 'US\$ 12,34');
      expect(panel.totalTokens, '1,2M tokens');
      expect(panel.split.map((s) => s.tariff), [
        Tariff.output,
        Tariff.input,
        Tariff.cacheWrite,
        Tariff.cacheRead,
      ]);
      expect(panel.split.first.dollars, 6.0);
      expect(panel.agents.single.name, 'claude');
      expect(panel.agents.single.tag, 'maestro');
      expect(panel.agents.single.fraction, 1.0);
      expect(panel.models.single.family, 'opus');
      expect(panel.prices.columns, [
        '',
        'Entrada',
        'Saída',
        '5 min',
        '1 h',
        'Lido',
      ]);
      expect(panel.prices.rows.single.lit, isTrue);
      expect(panel.prices.rows.single.values.last, '0,500');
      expect(panel.prices.fileNote, '~/.egeon-next/pricing.json');
      expect(panel.prices.ruleNote, startsWith('Cache gravado'));
    },
  );

  test('lê as contas com janelas e com gasto, e fecha o aviso', () async {
    final first = repository.watchLimits().first;
    await pump();
    expect(harness.connection.sent.single['topic'], 'limits');
    harness.connection.say(events['limits']!);
    final seen = await first;
    expect(seen.weekAlerts, isTrue);
    final [limited, spending] = seen.accounts;
    expect(limited.fiveHour!.usedPercentage, 42.5);
    expect(limited.sevenDayAlert, isTrue);
    expect(limited.spend, isNull);
    expect(spending.fiveHour, isNull);
    expect(spending.spend!.today, 12.4);
    expect(spending.spend!.usualDay, 18);
    expect(spending.spend!.days.last.date, DateTime(2026, 12, 25));

    repository.dismissLimitAlert('.claude').ignore();
    await pump();
    final command = loadProtocolFixture('commands')['dismiss_limit_alert']!;
    expect(harness.connection.sent.last..remove('id'), command..remove('id'));

    repository.setLimitAlerts(on: false).ignore();
    await pump();
    final alerts = loadProtocolFixture('commands')['limit_alerts']!;
    expect(harness.connection.sent.last..remove('id'), alerts..remove('id'));
  });

  test('o consumo de outra bancada não chega', () async {
    final seen = <UsageView>[];
    final sub = repository.watch('outra').listen(seen.add);
    await pump();
    harness.connection.say(events['usage']!);
    await pump();
    expect(seen, isEmpty);
    await sub.cancel();
  });
}
