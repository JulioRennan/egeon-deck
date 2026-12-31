import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/menu_entry.dart';
import '../../../../commons/widgets/side_header.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// Uma seção do menu aberto: o título, que abre e fecha, o `+` e o conteúdo.
/// Fechada, diz quantas coisas ali dentro esperam você.
class SidebarSection extends StatelessWidget {
  const SidebarSection({
    required this.title,
    required this.open,
    required this.onToggle,
    required this.addTooltip,
    required this.onAdd,
    required this.child,
    this.icon,
    this.emblem,
    this.attention = 0,
    super.key,
  }) : assert((icon == null) != (emblem == null), 'um desenho só');

  final EgIconData? icon;

  /// O desenho que não é um ícone do app (o dragão dos Duos).
  final Widget? emblem;
  final String title;
  final bool open;
  final VoidCallback onToggle;
  final String addTooltip;

  /// Nulo, ainda não dá para criar: o `+` não aparece.
  final VoidCallback? onAdd;
  final int attention;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.only(top: EgeonSpace.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Pressable(
                  onPressed: onToggle,
                  semanticLabel: '$title, ${open ? 'aberta' : 'fechada'}',
                  builder: (context, s) => SizedBox(
                    height: MenuEntry.height,
                    child: Padding(
                      padding: const EdgeInsets.only(left: MenuEntry.inset),
                      child: Row(
                        children: [
                          if (icon case final icon?)
                            EgIcon(
                              icon,
                              size: EgIconSize.lg,
                              color: s.hovered
                                  ? c.textPrimary
                                  : c.textSecondary,
                            ),
                          ?emblem,
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: EgeonType.caption.copyWith(
                                color: s.hovered
                                    ? c.textPrimary
                                    : c.textSecondary,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          AnimatedRotation(
                            turns: open ? 0.25 : 0,
                            duration: egDuration(context, EgeonMotion.fast),
                            child: EgIcon(
                              EgIcons.chevronRight,
                              size: EgIconSize.xs,
                              color: c.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (!open && attention > 0) ...[
                AttentionCount(attention),
                const SizedBox(width: EgeonSpace.s1),
              ],
              if (onAdd != null)
                SideHeaderButton(
                  icon: EgIcons.plus,
                  tooltip: addTooltip,
                  onPressed: onAdd,
                ),
            ],
          ),
          if (open) ...[const SizedBox(height: EgeonSpace.s1), child],
        ],
      ),
    );
  }
}

/// Quantas coisas ali esperam você: o selo laranja do menu.
class AttentionCount extends StatelessWidget {
  const AttentionCount(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      label: '$count esperando você',
      child: Container(
        height: 16,
        constraints: const BoxConstraints(minWidth: 16),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.attention,
          borderRadius: BorderRadius.circular(EgeonRadius.full),
        ),
        child: Text(
          '$count',
          style: EgeonType.monoMeta.copyWith(
            color: c.onAttention,
            fontSize: 10,
            height: 1,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}
