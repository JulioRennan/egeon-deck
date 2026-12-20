import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../core/domain/repository/preview_reviews.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_preview.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/preview_review_cubit.dart';
import '../../../../commons/utils/agent_identity.dart';

/// A barra de vidro no pé: "2 comentários na revisão para claude",
/// Descartar e Enviar revisão. O contador abre, em cima da barra, a lista dos
/// comentários: cada um com o número, o trecho, o texto e a lixeira.
class PreviewReviewBar extends StatefulWidget {
  const PreviewReviewBar({
    required this.state,
    required this.onShow,
    super.key,
  });

  final PreviewReviewState state;

  /// A linha da lista clicada: leva ao trecho e reabre a caixa dele.
  final ValueChanged<ReviewComment> onShow;

  @override
  State<PreviewReviewBar> createState() => _PreviewReviewBarState();
}

class _PreviewReviewBarState extends State<PreviewReviewBar> {
  var _list = false;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final state = widget.state;
    final review = context.read<PreviewReviewCubit>();
    final count = state.pending.length;
    final agent = state.agent!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: EgeonSpace.s2,
      children: [
        if (_list)
          _ReviewList(
            comments: state.pending,
            onShow: (comment) {
              setState(() => _list = false);
              widget.onShow(comment);
            },
            onRemove: review.remove,
          ),
        GlassSurface(
          key: const ValueKey('review-bar'),
          radius: 14,
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: EgeonSpace.s3,
            children: [
              Pressable(
                key: const ValueKey('review-count'),
                semanticLabel: 'Ver os comentários',
                onPressed: () => setState(() => _list = !_list),
                builder: (context, s) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: EgeonSpace.s2,
                    vertical: EgeonSpace.s1,
                  ),
                  decoration: BoxDecoration(
                    color: s.hovered || _list
                        ? EgeonColors.overlay8
                        : EgeonColors.clear,
                    borderRadius: BorderRadius.circular(EgeonRadius.sm),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: EgeonSpace.s2,
                    children: [
                      _Count(count),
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
                              style: TextStyle(
                                color: agentIdentity(agent).color(c),
                              ),
                            ),
                          ],
                        ),
                        style: EgeonType.small.copyWith(color: c.textPrimary),
                      ),
                      EgIcon(
                        _list ? EgIcons.chevronDown : EgIcons.chevronUp,
                        size: EgeonEditorSize.iconXs,
                        color: c.textSecondary,
                      ),
                    ],
                  ),
                ),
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
        ),
      ],
    );
  }
}

/// O número na pílula de destaque: a contagem na barra, o de cada linha na
/// lista.
class _Count extends StatelessWidget {
  const _Count(this.value);

  final int value;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.accent,
        borderRadius: BorderRadius.circular(EgeonRadius.full),
      ),
      child: Text(
        '$value',
        style: EgeonEditorType.tag.copyWith(
          color: c.obsidian,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// A lista de vidro dos comentários juntados, na ordem dos números.
class _ReviewList extends StatelessWidget {
  const _ReviewList({
    required this.comments,
    required this.onShow,
    required this.onRemove,
  });

  final List<ReviewComment> comments;
  final ValueChanged<ReviewComment> onShow;
  final ValueChanged<ReviewComment> onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return GlassSurface(
      key: const ValueKey('review-list'),
      radius: EgeonRadius.lg,
      padding: const EdgeInsets.all(EgeonSpace.s1),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: EgeonPreviewSize.reviewList,
          minWidth: EgeonPreviewSize.reviewList,
          maxHeight: EgeonPreviewSize.reviewListMax,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            for (final (i, comment) in comments.indexed)
              Pressable(
                key: ValueKey('review-item-${i + 1}'),
                semanticLabel: 'Comentário ${i + 1}',
                onPressed: () => onShow(comment),
                builder: (context, s) => Container(
                  padding: const EdgeInsets.fromLTRB(
                    EgeonSpace.s2,
                    EgeonSpace.s2,
                    EgeonSpace.s1,
                    EgeonSpace.s2,
                  ),
                  decoration: BoxDecoration(
                    color: s.hovered ? EgeonColors.overlay6 : EgeonColors.clear,
                    borderRadius: BorderRadius.circular(EgeonRadius.sm),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: EgeonSpace.s2,
                    children: [
                      _Count(i + 1),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: EgeonSpace.s05,
                          children: [
                            Text(
                              _excerpt(comment),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: EgeonType.caption.copyWith(
                                color: c.textSecondary,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                            Text(
                              comment.text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: EgeonType.small.copyWith(
                                color: c.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: ValueKey('review-delete-${i + 1}'),
                        icon: EgIcons.trash,
                        tooltip: 'Apagar o comentário ${i + 1}',
                        compact: true,
                        onPressed: () => onRemove(comment),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// O trecho citado, numa linha; o comentário do bloco inteiro diz a seção.
  static String _excerpt(ReviewComment comment) {
    final excerpt = comment.excerpt.trim().replaceAll(RegExp(r'\s+'), ' ');
    return excerpt.isEmpty ? '§ ${comment.section}' : '“$excerpt”';
  }
}
