import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/done_check.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/duo_job.dart';
import 'duo_words.dart';

/// As peças que a conversa e o lado direito da tela do Duo repartem.

TextStyle duoText(BuildContext context, {bool strong = false, Color? color}) =>
    EgeonType.body.copyWith(
      color: color ?? context.eg.textPrimary,
      height: 20 / 14,
      fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
      decoration: TextDecoration.none,
    );

TextStyle duoSmall(BuildContext context, {Color? color}) =>
    EgeonType.small.copyWith(
      color: color ?? context.eg.textSecondary,
      fontWeight: FontWeight.w400,
      decoration: TextDecoration.none,
    );

/// O cartão das telas do Duo: `carbon`, raio 12 e um fio.
class DuoBox extends StatelessWidget {
  const DuoBox({
    required this.child,
    this.padding = const EdgeInsets.all(EgeonSpace.s4),
    this.border,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? border;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: context.eg.carbon,
      borderRadius: BorderRadius.circular(EgeonRadius.lg),
      border: Border.all(color: border ?? context.eg.line),
    ),
    child: child,
  );
}

/// Um traço por item da lista, na cor do estado dele. Sem lista, não há barra:
/// progresso antes dela é chute.
class JobBar extends StatelessWidget {
  const JobBar(this.job, {super.key});

  final DuoJob job;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final items = job.counted.toList();
    if (items.isEmpty || job.state == DuoJobState.listing) {
      return const SizedBox.shrink();
    }
    return Semantics(
      label: '${jobCount(job)} itens conferidos',
      child: Row(
        spacing: items.length > 24 ? 1 : EgeonSpace.s1,
        children: [
          for (final item in items)
            Expanded(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: switch (item.state) {
                    DuoItemState.verified || DuoItemState.waived => c.success,
                    DuoItemState.doing || DuoItemState.claimed => c.running,
                    DuoItemState.pending || DuoItemState.removed => c.lineHover,
                  },
                  borderRadius: BorderRadius.circular(EgeonRadius.full),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A lista de pronto: cada item com o estado e o que o provou.
class JobItems extends StatelessWidget {
  const JobItems(this.job, {required this.duo, super.key});

  final DuoJob job;

  /// O nome dele, para dizer quem ainda vai conferir.
  final String duo;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final item in job.items)
        Padding(
          key: ValueKey('duo-item-${job.id}-${item.id}'),
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: _Item(item, duo: duo),
        ),
    ],
  );
}

class _Item extends StatelessWidget {
  const _Item(this.item, {required this.duo});

  final DuoItem item;
  final String duo;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final (glyph, state) = switch (item.state) {
      DuoItemState.verified => (const DoneCheck(size: 14), 'Conferido'),
      DuoItemState.waived => (const DoneCheck(size: 14), 'Aceito por você'),
      DuoItemState.claimed => (
        EgIcon(EgIcons.check, size: EgIconSize.sm, color: c.textSecondary),
        'Falta conferir',
      ),
      DuoItemState.doing => (const Spinner(size: 14), 'Fazendo'),
      DuoItemState.pending => (
        const StatusDot(Status.idle, size: StatusDotSize.sm),
        'Falta fazer',
      ),
      DuoItemState.removed => (
        const StatusDot(Status.dead, size: StatusDotSize.sm),
        'Saiu da lista',
      ),
    };
    final note = switch (item.state) {
      DuoItemState.claimed => 'Feito, falta $duo conferir',
      DuoItemState.waived => 'Aceito por você',
      DuoItemState.removed when item.note == null => 'Saiu da lista',
      _ => item.note,
    };
    final off =
        item.state == DuoItemState.pending ||
        item.state == DuoItemState.removed;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Tooltip(
            message: state,
            child: SizedBox.square(dimension: 14, child: Center(child: glyph)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.text,
                style: duoText(context, color: off ? c.textSecondary : null)
                    .copyWith(
                      decoration: item.state == DuoItemState.removed
                          ? TextDecoration.lineThrough
                          : null,
                    ),
              ),
              if (note != null) Text(note, style: duoSmall(context)),
            ],
          ),
        ),
      ],
    );
  }
}

/// O botão miúdo do pé de um cartão, só texto.
class DuoLink extends StatelessWidget {
  const DuoLink(this.label, {required this.onPressed, super.key});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Button(
    label: label,
    kind: ButtonKind.ghost,
    size: ButtonSize.sm,
    onPressed: onPressed,
  );
}

/// A cor do estado de uma tarefa.
Color jobTone(EgeonColors c, DuoJobState state) => switch (state) {
  DuoJobState.asking || DuoJobState.blocked => c.attention,
  DuoJobState.ready || DuoJobState.merged => c.success,
  _ when state.isRunning => c.running,
  _ => c.textPrimary,
};
