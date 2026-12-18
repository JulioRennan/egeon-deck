import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/preview_review_cubit.dart';
import 'files_rows.dart';

/// A barra de vidro no pé: "2 comentários na revisão para claude",
/// Descartar e Enviar revisão.
class PreviewReviewBar extends StatelessWidget {
  const PreviewReviewBar({required this.state, super.key});

  final PreviewReviewState state;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final review = context.read<PreviewReviewCubit>();
    final count = state.pending.length;
    final agent = state.agent!;
    return GlassSurface(
      key: const ValueKey('review-bar'),
      radius: 14,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s3,
        children: [
          Container(
            constraints: const BoxConstraints(minWidth: 20),
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.accent,
              borderRadius: BorderRadius.circular(EgeonRadius.full),
            ),
            child: Text(
              '$count',
              style: EgeonEditorType.tag.copyWith(
                color: c.obsidian,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: count == 1
                      ? 'comentário na revisão para '
                      : 'comentários na revisão para ',
                ),
                TextSpan(
                  text: agent,
                  style: TextStyle(color: agentColor(c, agent)),
                ),
              ],
            ),
            style: EgeonType.small.copyWith(color: c.textPrimary),
          ),
          Button(
            key: const ValueKey('review-discard'),
            label: 'Descartar',
            kind: ButtonKind.ghost,
            size: ButtonSize.sm,
            onPressed: review.discard,
          ),
          Button(
            key: const ValueKey('review-send'),
            label: 'Enviar revisão',
            kind: ButtonKind.primary,
            size: ButtonSize.sm,
            loading: state is ReviewSending,
            onPressed: () => unawaited(review.sendAll()),
          ),
        ],
      ),
    );
  }
}
