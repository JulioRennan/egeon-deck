import '../../../../commons/utils/account_name.dart';

/// Uma janela de uso da conta do Claude.
class LimitWindow {
  const LimitWindow({required this.usedPercentage, required this.resetsAt});

  /// De 0 a 100.
  final double usedPercentage;
  final DateTime resetsAt;

  bool get isFull => usedPercentage >= 100;

  static LimitWindow? fromMap(Object? map) {
    if (map is! Map<String, Object?>) return null;
    final resets = (map['resets_at'] as num?)?.toInt();
    if (resets == null) return null;
    return LimitWindow(
      usedPercentage: (map['used_percentage'] as num?)?.toDouble() ?? 0,
      resetsAt: DateTime.fromMillisecondsSinceEpoch(resets * 1000),
    );
  }
}

/// O gasto de um dia, em dólares.
class DaySpend {
  const DaySpend({required this.date, required this.dollars});

  final DateTime date;
  final double dollars;
}

/// Quanto gastou uma conta sem limite (chave de API ou gateway), estimado pela
/// tabela de preços (decisão 135).
class AccountSpend {
  const AccountSpend({
    required this.today,
    required this.month,
    required this.days,
    this.usualDay,
    this.unpriced = false,
  });

  final double today;

  /// O dia típico; nulo com pouco histórico.
  final double? usualDay;

  /// Os últimos 30 dias.
  final double month;

  /// Os últimos 7 dias, hoje no fim.
  final List<DaySpend> days;

  /// Houve modelo sem preço: os valores são um piso.
  final bool unpriced;

  /// Hoje já passou do dobro do dia típico.
  bool get isUnusual {
    final usual = usualDay;
    return usual != null && today >= usual * 2;
  }

  static AccountSpend? fromMap(Object? map) {
    if (map is! Map<String, Object?>) return null;
    double dollars(Object? value) => (value as num?)?.toDouble() ?? 0;
    return AccountSpend(
      today: dollars(map['today']),
      month: dollars(map['month']),
      usualDay: (map['usual_day'] as num?)?.toDouble(),
      unpriced: map['unpriced'] as bool? ?? false,
      days: [
        for (final day in map['days'] as List<Object?>? ?? const [])
          if (day is Map<String, Object?>)
            if (DateTime.tryParse(day['date'] as String? ?? '')
                case final date?)
              DaySpend(date: date, dollars: dollars(day['dollars'])),
      ],
    );
  }
}

/// Uma conta do Claude: quanto usou das janelas dela (decisão 132) ou, se não
/// tem limite, quanto gastou. Janela ausente é a que renovou e ainda não foi
/// usada.
class AccountLimits {
  const AccountLimits({
    required this.account,
    required this.changedAt,
    this.fiveHour,
    this.sevenDay,
    this.sevenDayAlert = false,
    this.waiting = false,
    this.spend,
  });

  /// A pasta de configuração do Claude, que separa as contas.
  final String account;

  /// Quando o número mudou pela última vez.
  final DateTime changedAt;
  final LimitWindow? fiveHour;
  final LimitWindow? sevenDay;

  /// A semana está acabando e o aviso ainda não foi fechado.
  final bool sevenDayAlert;

  /// Tem limite, mas nenhum número chegou ainda.
  final bool waiting;
  final AccountSpend? spend;

  String get name => accountName(account);

  /// A janela que está travando a conta: a que renova por último entre as
  /// esgotadas.
  LimitWindow? get blockedBy => [fiveHour, sevenDay]
      .whereType<LimitWindow>()
      .where((w) => w.isFull)
      .fold(
        null,
        (last, w) =>
            last == null || w.resetsAt.isAfter(last.resetsAt) ? w : last,
      );

  factory AccountLimits.fromMap(Map<String, Object?> map) => AccountLimits(
    account: map['account'] as String? ?? '',
    changedAt: DateTime.fromMillisecondsSinceEpoch(
      ((map['changed_at'] as num?)?.toInt() ?? 0) * 1000,
    ),
    fiveHour: LimitWindow.fromMap(map['five_hour']),
    sevenDay: LimitWindow.fromMap(map['seven_day']),
    sevenDayAlert: map['seven_day_alert'] as bool? ?? false,
    waiting: map['waiting'] as bool? ?? false,
    spend: AccountSpend.fromMap(map['spend']),
  );
}

/// O tópico `limits`: as contas e se o aviso da semana está ligado.
class ClaudeAccounts {
  const ClaudeAccounts({this.accounts = const [], this.weekAlerts = true});

  /// Em ordem de nome.
  final List<AccountLimits> accounts;
  final bool weekAlerts;

  factory ClaudeAccounts.fromMap(Map<String, Object?> map) => ClaudeAccounts(
    weekAlerts: map['week_alerts'] as bool? ?? true,
    accounts: [
      for (final account in map['accounts'] as List<Object?>? ?? const [])
        if (account is Map<String, Object?>) AccountLimits.fromMap(account),
    ],
  );
}
