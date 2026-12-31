import 'package:egeon_client/features/usage/domain/entities/account_limits.dart';
import 'package:egeon_deck/features/usage/presentation/widgets/account_texts.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/account_fixtures.dart';

const _c = EgeonColors.dark;

void main() {
  test('o nome da conta sai da pasta dela', () {
    String name(String account) =>
        AccountLimits(account: account, changedAt: DateTime(2026)).name;
    expect(name('.claude'), 'Claude');
    expect(name('.claude-personal'), 'Personal');
    expect(name('.claude-agro-key'), 'Agro key');
    expect(name('perfil_novo'), 'Perfil novo');
  });

  test('o dinheiro sai no formato daqui, com + quando falta preço', () {
    expect(dollars(1234567.5), r'US$ 1.234.567,50');
    expect(dollars(12, floor: true), r'US$ 12,00+');
  });

  test('a renovação diz a hora, o dia quando não é hoje e a volta', () {
    final at = DateTime(2026, 12, 25, 18, 5);
    LimitWindow window(double used) =>
        LimitWindow(usedPercentage: used, resetsAt: at);
    expect(limitReset(window(4), DateTime(2026, 12, 25, 9)), 'renova às 18:05');
    expect(
      limitReset(window(4), DateTime(2026, 12, 24, 9)),
      'renova sex 25, 18:05',
    );
    expect(
      limitReset(window(100), DateTime(2026, 12, 25, 9)),
      'volta às 18:05',
    );
    expect(limitReset(null, at), 'sem uso nesta janela');
  });

  AccountReading read(Map<String, Object?> map, [DateTime? now]) =>
      AccountReading.of(_c, AccountLimits.fromMap(map), now ?? DateTime.now());

  test('em uma linha: as 5 horas, e a semana só quando ela aperta', () {
    final calm = read(limited('.claude', 42, 18));
    expect(
      (calm.value, calm.color, calm.tight),
      ('42%', _c.textPrimary, false),
    );
    expect(calm.rest, startsWith('· renova '));
    final session = read(limited('.claude', 76, 18));
    expect((session.color, session.tight), (_c.attention, true));
    final week = read(limited('.claude', 31, 82));
    expect((week.value, week.color), ('semana 82%', _c.attention));
    final full = read(limited('.claude', 100, 85));
    expect((full.value, full.color), ('100%', _c.danger));
    expect(full.rest, startsWith('· volta '));
  });

  test('a conta sem limite diz o gasto, em destaque no dobro do típico', () {
    final calm = read(unlimited(21.6));
    expect((calm.value, calm.rest, calm.tight), (r'US$ 21,60', 'hoje', false));
    final high = read(unlimited(46));
    expect((high.color, high.tight), (_c.attention, true));
    expect(read(unlimited(46, usual: null)).tight, isFalse);
  });

  test('assinatura sem número espera: nem gasto, nem 0%', () {
    final waiting = read(waitingFor('.claude-personal'));
    expect('${waiting.value} ${waiting.rest}', 'esperando a próxima resposta');
    expect(waiting.tight, isFalse);
  });
}
