import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/repository/preview_reviews.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/chat_pending_reviews_cubit.dart';

/// "1 comentário esperando na revisão de spec-checkout.md" entre fios, no
/// fim da conversa do agente que vai receber a revisão (decisão 98). Na
/// Geral ([room] nulo) aparecem as de todos.
class PendingReviewLine extends StatelessWidget {
  const PendingReviewLine({required this.room, super.key});

  final String? room;

  static String text(PendingReview review) {
    final n = review.comments.length;
    final name = review.path.split('/').last;
    return n == 1
        ? '1 comentário esperando na revisão de $name'
        : '$n comentários esperando na revisão de $name';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final reviews = context.watch<ChatPendingReviewsCubit>().state;
    final shown = [
      for (final r in reviews)
        if (room == null || r.agent == room) r,
    ];
    if (shown.isEmpty) return const SizedBox();
    Widget rule() => Expanded(child: Container(height: 1, color: c.lineSubtle));
    return Padding(
      padding: const EdgeInsets.only(bottom: EgeonSpace.s3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s1,
        children: [
          for (final r in shown)
            Row(
              key: ValueKey('pending-review-${r.path}'),
              spacing: EgeonSpace.s2,
              children: [
                rule(),
                Text(
                  text(r),
                  style: EgeonType.caption.copyWith(
                    color: c.textMuted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                rule(),
              ],
            ),
        ],
      ),
    );
  }
}
