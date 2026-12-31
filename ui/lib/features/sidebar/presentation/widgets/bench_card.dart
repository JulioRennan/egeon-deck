import 'package:flutter/widgets.dart';

import '../../../../commons/utils/bench_identity.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/typed_text.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/sidebar_bench.dart';
import 'bench_origin.dart';
import 'bench_signal.dart';
import 'sidebar_item.dart';

/// A bancada em "Suas bancadas": as iniciais num círculo e o nome na cor dela,
/// o sinal do estado à direita e, embaixo, de onde ela vem (a inicial do
/// workspace e o projeto).
class BenchCard extends StatelessWidget {
  const BenchCard({
    required this.bench,
    required this.onPressed,
    required this.onMenu,
    super.key,
  });

  final SidebarBench bench;
  final VoidCallback onPressed;
  final ItemMenu onMenu;

  static const tile = 32.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final color = BenchIdentity.of(bench.color).color(c);
    final current = bench.selected;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (d) =>
          onMenu(Rect.fromLTWH(d.globalPosition.dx, d.globalPosition.dy, 0, 0)),
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: '${bench.name} · ${BenchSignal.textOf(bench)}',
        builder: (context, s) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: current
                ? color.withValues(alpha: 0.12)
                : s.hovered
                ? EgeonColors.overlay4
                : null,
            borderRadius: BorderRadius.circular(EgeonRadius.corner),
          ),
          child: Row(
            children: [
              Container(
                width: tile,
                height: tile,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: current
                      ? Border.all(color: color.withValues(alpha: 0.4))
                      : null,
                ),
                child: Text(
                  benchInitials(bench.name),
                  key: ValueKey('bench-initials-${bench.id}'),
                  style: EgeonType.caption.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TypedText(
                            bench.name,
                            typing: bench.autoName,
                            maxLines: 1,
                            style: EgeonType.label.copyWith(
                              fontWeight: FontWeight.w600,
                              color: bench.removing ? c.textDisabled : color,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                        const SizedBox(width: EgeonSpace.s2),
                        BenchSignal(bench, showIdle: true),
                      ],
                    ),
                    if (bench.project case final project?) ...[
                      const SizedBox(height: 3),
                      BenchOrigin(owner: bench.owner, project: project),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
