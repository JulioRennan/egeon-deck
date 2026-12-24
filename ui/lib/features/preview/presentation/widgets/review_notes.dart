import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/domain/repository/preview_reviews.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// O fundo das linhas de um pedido no código e no diff (decisão 125), ou nada
/// quando o agente já terminou.
Color? reviewTint(EgeonColors c, SentReview sent) => switch (sent.progress) {
  ReviewProgress.sent || ReviewProgress.working => agentIdentity(
    sent.agent,
  ).color(c).withValues(alpha: 0.12),
  ReviewProgress.needsYou => c.attentionSoft,
  ReviewProgress.failed => c.dangerSoft,
  ReviewProgress.done => null,
};

/// As etiquetas na ponta da primeira linha comentada: o número do comentário
/// juntado e, do que já foi, em que pé o agente está.
class ReviewNotes extends StatelessWidget {
  const ReviewNotes({
    required this.pending,
    required this.sent,
    required this.onReopen,
    required this.onDismiss,
    this.onTalkTo,
    super.key,
  });

  final List<(int, ReviewComment)> pending;
  final List<SentReview> sent;
  final ValueChanged<ReviewComment> onReopen;
  final ValueChanged<SentReview> onDismiss;

  /// Abre a conversa com o agente do pedido.
  final ValueChanged<String>? onTalkTo;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: EgeonSpace.s1,
    children: [
      for (final (number, comment) in pending)
        _Note(
          key: ValueKey('note-pending-$number'),
          tooltip: comment.text,
          onPressed: () => onReopen(comment),
          leading: EgIcon(
            EgIcons.message,
            size: EgeonEditorSize.iconXs,
            color: context.eg.accent,
          ),
          text: TextSpan(text: 'comentário $number'),
        ),
      for (final s in sent) _sent(context, s),
    ],
  );

  Widget _sent(BuildContext context, SentReview s) {
    final c = context.eg;
    final name = TextSpan(
      text: s.agent,
      style: TextStyle(color: agentIdentity(s.agent).color(c)),
    );
    Widget icon(EgIconData data, Color color) =>
        EgIcon(data, size: EgeonEditorSize.iconXs, color: color);
    final (leading, text) = switch (s.progress) {
      ReviewProgress.sent => (
        icon(EgIcons.message, c.textMuted),
        TextSpan(
          children: [
            const TextSpan(text: 'enviado a '),
            name,
          ],
        ),
      ),
      ReviewProgress.working => (
        const Spinner(size: EgeonEditorSize.iconXs),
        TextSpan(
          children: [
            name,
            const TextSpan(text: ' resolvendo…'),
          ],
        ),
      ),
      ReviewProgress.needsYou => (
        icon(EgIcons.alert, c.attention),
        TextSpan(
          children: [
            name,
            const TextSpan(text: ' precisa de você'),
          ],
        ),
      ),
      ReviewProgress.done => (
        icon(EgIcons.check, c.success),
        TextSpan(
          children: [
            name,
            const TextSpan(text: ' terminou'),
          ],
        ),
      ),
      ReviewProgress.failed => (
        icon(EgIcons.alert, c.danger),
        TextSpan(
          children: [
            name,
            const TextSpan(text: ' parou no meio'),
          ],
        ),
      ),
    };
    final talk = onTalkTo;
    return _Note(
      key: ValueKey('note-${s.progress.name}'),
      tooltip: s.comment.text,
      onPressed: talk == null ? null : () => talk(s.agent),
      leading: leading,
      text: text,
      trailing: s.progress.open
          ? null
          : IconButton(
              key: const ValueKey('note-dismiss'),
              icon: EgIcons.x,
              tooltip: 'Tirar a marca',
              compact: true,
              onPressed: () => onDismiss(s),
            ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({
    required this.tooltip,
    required this.onPressed,
    required this.leading,
    required this.text,
    this.trailing,
    super.key,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final Widget leading;
  final InlineSpan text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => GlassSurface(
    radius: EgeonRadius.md,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: tooltip,
          child: Pressable(
            onPressed: onPressed,
            builder: (context, s) => Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: EgeonSpace.s2,
                vertical: EgeonSpace.s05,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: EgeonSpace.s1,
                children: [
                  leading,
                  Text.rich(
                    text,
                    style: EgeonType.caption.copyWith(
                      color: s.hovered
                          ? context.eg.textPrimary
                          : context.eg.textSecondary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}
