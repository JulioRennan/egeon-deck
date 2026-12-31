import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/usage/domain/entities/account_limits.dart';
import 'account_texts.dart';
import 'spend_bars.dart';

/// Uma conta do Claude por inteiro: as 5 horas e a semana, ou o gasto da que
/// não tem limite.
class AccountPanel extends StatelessWidget {
  const AccountPanel(this.account, this.now, {super.key});

  static const width = 320.0;

  final AccountLimits account;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final spend = account.spend;
    final session = account.fiveHour;
    final week = account.sevenDay;
    return Container(
      width: width,
      padding: const EdgeInsets.all(EgeonSpace.s4),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.xl),
        boxShadow: EgeonShadow.popCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  account.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.label.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              Text(
                account.waiting
                    ? 'esperando o número'
                    : spend != null
                    ? 'limite desconhecido'
                    : seenAgo(account.changedAt, now),
                style: _caption(c),
              ),
            ],
          ),
          if (spend != null)
            _Spend(spend)
          else if (account.waiting)
            Text(
              'O limite aparece na próxima resposta de um agente desta conta.',
              style: _caption(c),
            )
          else ...[
            _Window(
              '5 horas',
              session,
              now,
              sessionColor(c, session?.usedPercentage ?? 0),
            ),
            _Window(
              '7 dias',
              week,
              now,
              weekColor(c, week?.usedPercentage ?? 0),
            ),
          ],
        ],
      ),
    );
  }
}

/// O DS dá 500 e um respiro entre letras ao `caption`, que é de rótulo; aqui é
/// texto corrido.
TextStyle _caption(EgeonColors c) => EgeonType.caption.copyWith(
  color: c.textSecondary,
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
  decoration: TextDecoration.none,
);

/// Uma linha do painel: o nome, a nota à direita e o valor.
class _Line extends StatelessWidget {
  const _Line(
    this.label,
    this.value, {
    this.note,
    this.valueColor,
    this.lit = false,
  });

  final String label;
  final String value;
  final String? note;
  final Color? valueColor;

  /// A nota em destaque: a hora em que a conta esgotada volta.
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 8,
      children: [
        Text(
          label,
          style: EgeonType.small.copyWith(
            color: c.textPrimary,
            fontWeight: FontWeight.w500,
            decoration: TextDecoration.none,
          ),
        ),
        Expanded(
          child: Text(
            note ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: _caption(
              c,
            ).copyWith(height: 18 / 12, color: lit ? c.textPrimary : null),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 36),
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: EgeonType.code.copyWith(
              height: 18 / 13,
              fontWeight: FontWeight.w500,
              color: valueColor ?? c.textPrimary,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ],
    );
  }
}

class _Window extends StatelessWidget {
  const _Window(this.label, this.window, this.now, this.color);

  final String label;
  final LimitWindow? window;
  final DateTime now;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final used = window?.usedPercentage ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        _Line(
          label,
          limitPercent(window),
          note: limitReset(window, now),
          lit: window?.isFull ?? false,
          valueColor: color == c.running ? null : color,
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: SizedBox(
            height: 4,
            child: ColoredBox(
              color: c.steelActive,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: (used / 100).clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Spend extends StatelessWidget {
  const _Spend(this.spend);

  final AccountSpend spend;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final caption = _caption(c);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Line(
          'Hoje',
          dollars(spend.today, floor: spend.unpriced),
          valueColor: spend.isUnusual ? c.attention : null,
        ),
        if (againstUsual(spend) case final text?) ...[
          const SizedBox(height: 2),
          Text(text, style: caption),
        ],
        const SizedBox(height: 12),
        SpendBars(spend: spend, height: 40, gap: 6),
        const SizedBox(height: 4),
        Row(
          spacing: 6,
          children: [
            for (final (i, day) in spend.days.indexed)
              Expanded(
                child: Text(
                  i == spend.days.length - 1 ? 'hoje' : weekdayOf(day.date),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: caption.copyWith(fontSize: 11, height: 14 / 11),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _Line('Últimos 30 dias', dollars(spend.month, floor: spend.unpriced)),
        const SizedBox(height: 12),
        Text(
          'Estimativa pela tabela de preços; a cobrança pode ser outra.',
          style: caption,
        ),
      ],
    );
  }
}
