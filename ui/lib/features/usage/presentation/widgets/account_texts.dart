import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import 'package:egeon_client/features/usage/domain/entities/account_limits.dart';

/// A cor das 5 horas: normal, perto do fim, quase no fim.
Color sessionColor(EgeonColors c, double used) => used >= 90
    ? c.danger
    : used >= 70
    ? c.attention
    : c.running;

/// A cor da semana, que aperta mais tarde: ela dura dias, e 70% nela é comum.
Color weekColor(EgeonColors c, double used) => used >= 95
    ? c.danger
    : used >= 80
    ? c.attention
    : c.running;

String limitPercent(LimitWindow? window) =>
    '${(window?.usedPercentage ?? 0).round()}%';

const _weekdays = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

String weekdayOf(DateTime day) => _weekdays[day.weekday - 1];

String clockOf(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:'
    '${at.minute.toString().padLeft(2, '0')}';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// `renova às 18:00`, ou com o dia quando não é hoje; esgotada, `volta às…`.
String limitReset(LimitWindow? window, DateTime now) {
  if (window == null) return 'sem uso nesta janela';
  final at = window.resetsAt;
  final verb = window.isFull ? 'volta' : 'renova';
  return _sameDay(at, now)
      ? '$verb às ${clockOf(at)}'
      : '$verb ${weekdayOf(at)} ${at.day}, ${clockOf(at)}';
}

/// Só o que cabe numa linha de menu: `renova 18:00`, `volta qua.`.
String _shortReset(LimitWindow window, DateTime now) {
  final verb = window.isFull ? 'volta' : 'renova';
  final at = window.resetsAt;
  return '$verb ${_sameDay(at, now) ? clockOf(at) : '${weekdayOf(at)}.'}';
}

/// Uma conta em uma linha: o número que importa agora, a cor dele e o resto.
class AccountReading {
  const AccountReading(this.value, this.color, this.rest, {this.tight = false});

  factory AccountReading.of(
    EgeonColors c,
    AccountLimits account,
    DateTime now,
  ) {
    if (account.spend case final spend?) {
      return AccountReading(
        dollars(spend.today, floor: spend.unpriced),
        spend.isUnusual ? c.attention : c.textPrimary,
        'hoje',
        tight: spend.isUnusual,
      );
    }
    if (account.waiting) {
      return AccountReading('esperando', c.textPrimary, 'a próxima resposta');
    }
    final blocked = account.blockedBy;
    final week = account.sevenDay;
    if (blocked == null && week != null && week.usedPercentage >= 80) {
      return AccountReading(
        'semana ${limitPercent(week)}',
        weekColor(c, week.usedPercentage),
        '· ${_shortReset(week, now)}',
        tight: true,
      );
    }
    final window = blocked ?? account.fiveHour;
    final used = window?.usedPercentage ?? 0;
    return AccountReading(
      limitPercent(window),
      used >= 70 ? sessionColor(c, used) : c.textPrimary,
      window == null ? '' : '· ${_shortReset(window, now)}',
      tight: used >= 70,
    );
  }

  final String value;
  final Color color;

  /// `hoje` ou `· renova 18:00`; vazio sem janela.
  final String rest;

  /// Está perto do fim, ou gastando mais que o normal.
  final bool tight;
}

/// `visto agora`, `visto há 11 min`, `visto há 3 h`, `visto há 2 dias`.
String seenAgo(DateTime at, DateTime now) {
  final gone = now.difference(at);
  if (gone.inMinutes < 1) return 'visto agora';
  if (gone.inHours < 1) return 'visto há ${gone.inMinutes} min';
  if (gone.inDays < 1) return 'visto há ${gone.inHours} h';
  return gone.inDays == 1 ? 'visto há 1 dia' : 'visto há ${gone.inDays} dias';
}

/// `US$ 1.234,50`; com modelo sem preço, `US$ 1.234,50+`.
String dollars(double value, {bool floor = false}) {
  final fixed = value.toStringAsFixed(2).split('.');
  final whole = fixed[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+$)'),
    (_) => '.',
  );
  return 'US\$ $whole,${fixed[1]}${floor ? '+' : ''}';
}

/// Hoje perto do dia típico: `2,3× o dia típico`, `abaixo do dia típico`.
String? againstUsual(AccountSpend spend) {
  final usual = spend.usualDay;
  if (usual == null || usual <= 0) return null;
  final times = spend.today / usual;
  if (times < 0.8) return 'abaixo do dia típico (${dollars(usual)})';
  if (times < 1.25) return 'perto do dia típico (${dollars(usual)})';
  final text = times.toStringAsFixed(1).replaceFirst('.', ',');
  return '$text× o dia típico (${dollars(usual)})';
}
