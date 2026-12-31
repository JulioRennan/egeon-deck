import 'dart:async';

import 'package:egeon_client/core/domain/repository/preview_reviews.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../chat/presentation/widgets/people.dart';
import '../cubit/review_cubit.dart';
import 'passage_panel.dart';

/// Os comentários que esperam: quantos, para quem, e o envio de todos. Tocar
/// na conta abre a lista.
class ReviewBar extends StatelessWidget {
  const ReviewBar(
    this.state, {
    required this.onShow,
    required this.onSent,
    super.key,
  });

  final ReviewState state;

  /// Escolheu um na lista.
  final ValueChanged<ReviewComment> onShow;

  /// Foi: o que dizer, na tela que fica quando a barra sai.
  final ValueChanged<String> onSent;

  Future<void> _send(BuildContext context, String name) async {
    final review = context.read<ReviewCubit>();
    if (await attempt(context, review.sendAll)) {
      onSent('Revisão enviada a $name');
    }
  }

  Future<void> _open(BuildContext context, String name) async {
    final review = context.read<ReviewCubit>();
    final asked = await showSheet<Object>(
      context,
      (_) => BlocProvider.value(value: review, child: const _ReviewList()),
    );
    if (!context.mounted) return;
    switch (asked) {
      case final ReviewComment comment:
        onShow(comment);
      case _ReviewList.send:
        await _send(context, name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agent = state.agent;
    final name = agent == null ? '' : People.nameOf(context, agent);
    return Container(
      key: const ValueKey('review-bar'),
      padding: const EdgeInsets.fromLTRB(4, 5, 5, 5),
      decoration: BoxDecoration(
        color: c.carbon.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(EgeonRadius.xl),
        border: Border.all(color: EgeonColors.overlay14),
        boxShadow: EgeonShadow.glass,
      ),
      child: Row(
        children: [
          Expanded(
            child: Pressable(
              key: const ValueKey('review-count'),
              semanticLabel: state.pending.length == 1
                  ? '1 comentário na revisão. Ver'
                  : '${state.pending.length} comentários na revisão. Ver',
              onPressed: () => unawaited(_open(context, name)),
              builder: (context, s) => Container(
                height: touchTarget,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: s.pressed ? c.steelActive : EgeonColors.clear,
                  borderRadius: BorderRadius.circular(EgeonRadius.md),
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    _Count(state.pending.length),
                    if (agent != null)
                      Flexible(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(text: 'para '),
                              People.name(context, agent),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TouchType.body,
                        ),
                      ),
                    EgIcon.scaled(
                      EgIcons.chevronUp,
                      dimension: 14,
                      color: c.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          TouchButton(
            key: const ValueKey('review-send'),
            label: 'Enviar revisão',
            kind: TouchKind.primary,
            loading: state.sending,
            onPressed: agent == null
                ? null
                : () => unawaited(_send(context, name)),
          ),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.value);

  final int value;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: c.accent,
        borderRadius: BorderRadius.circular(EgeonRadius.full),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          '$value',
          style: TouchType.small.copyWith(
            color: c.obsidian,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Os comentários na ordem dos números. Fecha com o que se escolheu, ou com
/// [send].
class _ReviewList extends StatelessWidget {
  const _ReviewList();

  static const send = 'send';

  @override
  Widget build(BuildContext context) => BlocConsumer<ReviewCubit, ReviewState>(
    listenWhen: (before, now) =>
        before.pending.isNotEmpty && now.pending.isEmpty,
    listener: (context, _) {
      // Enviada daqui, a lista já está saindo: outro `pop` levaria a bancada.
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    },
    builder: (context, state) {
      final c = context.eg;
      final review = context.read<ReviewCubit>();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Revisão', style: TouchType.sheet),
          const SizedBox(height: 4),
          for (final (i, comment) in state.pending.indexed)
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Pressable(
                      key: ValueKey('review-item-${i + 1}'),
                      semanticLabel: 'Comentário ${i + 1}: ${comment.text}',
                      onPressed: () => Navigator.of(context).pop(comment),
                      builder: (context, s) => Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        color: s.pressed ? c.steelActive : EgeonColors.clear,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 10,
                          children: [
                            _Count(i + 1),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 2,
                                children: [
                                  Text(
                                    _where(comment),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TouchType.hint.copyWith(
                                      color: c.textSecondary,
                                    ),
                                  ),
                                  Text(
                                    comment.text,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TouchType.body,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(12, 0),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: TouchIcon(
                        EgIcons.trash,
                        key: ValueKey('review-delete-${i + 1}'),
                        label: 'Apagar o comentário ${i + 1}',
                        size: 18,
                        onPressed: () => review.remove(comment),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          ButtonRow([
            TouchButton(
              key: const ValueKey('review-discard'),
              label: 'Descartar',
              onPressed: review.discard,
            ),
            TouchButton(
              key: const ValueKey('review-list-send'),
              label: 'Enviar revisão',
              kind: TouchKind.primary,
              onPressed: state.agent == null
                  ? null
                  : () => Navigator.of(context).pop(send),
            ),
          ]),
        ],
      );
    },
  );

  /// O trecho; no comentário do bloco inteiro, a seção.
  static String _where(ReviewComment comment) {
    final excerpt = oneLine(comment.excerpt);
    return excerpt.isEmpty ? '§ ${comment.section}' : '“$excerpt”';
  }
}
