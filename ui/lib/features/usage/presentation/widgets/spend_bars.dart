import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import 'package:egeon_client/features/usage/domain/entities/account_limits.dart';

/// O gasto dos últimos dias em barras, a de hoje na cor. Dia sem gasto fica
/// com um traço: a semana tem sempre o mesmo desenho.
class SpendBars extends StatelessWidget {
  const SpendBars({
    required this.spend,
    required this.height,
    this.gap = 2,
    super.key,
  });

  final AccountSpend spend;
  final double height;
  final double gap;

  static const _least = 2.0;

  static Color todayColor(EgeonColors c, AccountSpend spend) =>
      spend.isUnusual ? c.attention : c.running;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final top = spend.days.fold(0.0, (m, d) => math.max(m, d.dollars));
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: gap,
        children: [
          for (final (i, day) in spend.days.indexed)
            Expanded(
              child: SizedBox(
                height: top == 0
                    ? _least
                    : math.max(_least, height * day.dollars / top),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: i == spend.days.length - 1
                        ? todayColor(c, spend)
                        : c.lineStrong,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
