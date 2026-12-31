import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

import 'package:egeon_client/features/usage/domain/entities/account_limits.dart';

import '../../../usage/presentation/widgets/account_texts.dart';

/// "Personal já usou 82% da semana", acima do botão, até você fechar.
class WeekAlert extends StatelessWidget {
  const WeekAlert(
    this.account,
    this.now, {
    required this.link,
    required this.onDismiss,
    super.key,
  });

  final AccountLimits account;
  final DateTime now;
  final LayerLink link;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final week = account.sevenDay;
    final reset = limitReset(week, now);
    return Align(
      alignment: Alignment.topLeft,
      child: CompositedTransformFollower(
        link: link,
        followerAnchor: Alignment.bottomLeft,
        offset: const Offset(0, -EgeonSpace.s2),
        child: Semantics(
          liveRegion: true,
          explicitChildNodes: true,
          child: Container(
            key: const ValueKey('account-alert'),
            width: 304,
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            decoration: BoxDecoration(
              color: c.carbon,
              borderRadius: BorderRadius.circular(EgeonRadius.xl),
              boxShadow: EgeonShadow.popAlert,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: EgeonSpace.s2,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    spacing: EgeonSpace.s05,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '${account.name} já usou '),
                            TextSpan(
                              text: limitPercent(week),
                              style: TextStyle(
                                color: weekColor(c, week?.usedPercentage ?? 0),
                              ),
                            ),
                            const TextSpan(text: ' da semana'),
                          ],
                        ),
                        style: EgeonType.small.copyWith(
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      Text(
                        '${reset[0].toUpperCase()}${reset.substring(1)}.',
                        style: EgeonType.caption.copyWith(
                          fontWeight: FontWeight.w400,
                          letterSpacing: 0,
                          color: c.textSecondary,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
                Pressable(
                  onPressed: onDismiss,
                  semanticLabel: 'Fechar o aviso',
                  builder: (context, s) => Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: s.hovered ? c.steel : null,
                      borderRadius: BorderRadius.circular(EgeonRadius.md),
                    ),
                    child: EgIcon(
                      EgIcons.x,
                      size: EgeonSize.iconSm,
                      color: s.hovered ? c.textPrimary : c.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
