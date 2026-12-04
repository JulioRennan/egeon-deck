import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/sidebar_bench.dart';

/// De onde a bancada vem, na aba Recentes, no canvas e no chat: a inicial do workspace (14, raio 4)
/// e o nome do projeto.
class BenchOrigin extends StatelessWidget {
  const BenchOrigin({required this.owner, required this.project, super.key});

  final BenchOwner? owner;
  final String project;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Row(
      children: [
        if (owner != null) ...[
          SizedBox(
            width: 14,
            height: 14,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.steelActive,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Center(
                child: Text(
                  owner!.initial,
                  key: const ValueKey('bench-origin-initial'),
                  style: TextStyle(
                    fontFamily: EgeonType.sans,
                    fontFamilyFallback: EgeonType.sansFallback,
                    fontSize: 9,
                    height: 1,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            project,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.caption.copyWith(
              color: c.textSecondary,
              fontWeight: FontWeight.w400,
              letterSpacing: 0,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ],
    );
  }
}
