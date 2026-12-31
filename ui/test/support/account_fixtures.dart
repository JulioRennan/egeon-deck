int _seconds(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;

/// Uma conta com limite, como o core a manda.
Map<String, Object?> limited(
  String account,
  double session,
  double week, {
  bool alert = false,
  Duration seen = Duration.zero,
}) {
  final now = DateTime.now();
  return {
    'account': account,
    'changed_at': _seconds(now.subtract(seen)),
    'five_hour': {
      'used_percentage': session,
      'resets_at': _seconds(now.add(const Duration(hours: 2))),
    },
    'seven_day': {
      'used_percentage': week,
      'resets_at': _seconds(now.add(const Duration(days: 3))),
    },
    'seven_day_alert': alert,
  };
}

/// Uma conta sem limite, com sete dias de gasto.
Map<String, Object?> unlimited(double today, {double? usual = 20}) => {
  'account': '.claude-agro-key',
  'changed_at': _seconds(DateTime.now()),
  'spend': {
    'today': today,
    'usual_day': ?usual,
    'month': 1240.5,
    'days': [
      for (final (i, dollars) in [12.0, 30.0, 0.0, 18.0, 25.0, 9.0].indexed)
        {'date': '2026-12-${22 + i}', 'dollars': dollars},
      {'date': '2026-12-28', 'dollars': today},
    ],
  },
};

/// Uma conta com assinatura cujo número ainda não chegou.
Map<String, Object?> waitingFor(String account) => {
  'account': account,
  'changed_at': _seconds(DateTime.now()),
  'waiting': true,
};
