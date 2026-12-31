import 'dart:async';

import 'package:egeon_client/features/duo/domain/duo_words.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_board.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../duo_actions.dart';
import 'duo_face.dart';

/// O título, a conta, a barra e em que pé está uma tarefa.
class JobHead extends StatelessWidget {
  const JobHead({
    required this.duo,
    required this.board,
    required this.job,
    this.trailing,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoJob job;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final count = jobCount(job);
    final bench = board.benchOf(job);
    // Quem espera você ou tem a lista à vista já diz o resto: falta saber onde.
    final where = bench != null && job.state.waitsYou;
    final why = jobWhy(job, duo, board);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                job.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TouchType.name,
              ),
            ),
            if (count.isNotEmpty) ...[
              const SizedBox(width: 12),
              Text(
                count,
                style: TouchType.small.copyWith(
                  height: 22 / 13,
                  color: c.textSecondary,
                ),
              ),
            ],
            ?trailing,
          ],
        ),
        _Bar(job),
        const SizedBox(height: 10),
        Text(
          jobNow(job),
          style: TouchType.button.copyWith(color: jobTone(c, job)),
        ),
        if (where)
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Bancada '),
                benchSpan(c, bench),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TouchType.small.copyWith(color: c.textSecondary),
          )
        else if (why.isNotEmpty)
          Text(
            why,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TouchType.small.copyWith(color: c.textSecondary),
          ),
      ],
    );
  }
}

/// Abre o que ficou guardado numa concluída fora da principal.
class KeptButton extends StatelessWidget {
  const KeptButton(this.job, {required this.onPressed, super.key});

  final DuoJob job;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TouchButton(
    key: ValueKey('duo-kept-${job.id}'),
    label: 'Ver o resultado',
    padding: 8,
    onPressed: onPressed,
  );
}

/// Um traço por item da lista. Sem lista não há barra: progresso antes dela é
/// chute.
class _Bar extends StatelessWidget {
  const _Bar(this.job);

  final DuoJob job;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final items = job.counted.toList();
    if (items.isEmpty || job.state == DuoJobState.listing) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        spacing: items.length > 24 ? 1 : 3,
        children: [
          for (final item in items)
            Expanded(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: switch (item.state) {
                    DuoItemState.verified || DuoItemState.waived => c.success,
                    DuoItemState.doing => c.running,
                    DuoItemState.claimed => c.running.withValues(alpha: 0.45),
                    DuoItemState.pending ||
                    DuoItemState.removed => c.steelActive,
                  },
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// O fundo do item em que a bancada está agora.
class _Underway extends StatelessWidget {
  const _Underway({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.eg.running.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(padding: const EdgeInsets.all(8), child: child),
  );
}

/// O que a bancada faz agora, onde a lista não aparece.
class JobUnderway extends StatelessWidget {
  const JobUnderway(this.job, {super.key});

  final DuoJob job;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Em andamento',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        for (final item in job.underway)
          _Underway(
            key: ValueKey('duo-now-${job.id}-${item.id}'),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 3),
                  child: Spinner(size: 14),
                ),
                Expanded(
                  child: Text(
                    item.text,
                    style: TouchType.hint.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Os itens da lista de pronto, com o que provou cada um.
class JobItems extends StatelessWidget {
  const JobItems(this.job, {super.key});

  final DuoJob job;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [for (final item in job.items) _Item(item)],
  );
}

class _Item extends StatelessWidget {
  const _Item(this.item);

  final DuoItem item;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final (glyph, state) = switch (item.state) {
      DuoItemState.verified => (
        EgIcon(EgIcons.check, color: c.success),
        'Conferido',
      ),
      DuoItemState.waived => (
        EgIcon(EgIcons.check, color: c.textSecondary),
        'Aceito por você',
      ),
      DuoItemState.doing => (const Spinner(size: 14), 'Fazendo agora'),
      DuoItemState.claimed => (
        EgIcon(EgIcons.check, color: c.textSecondary),
        'Feito, falta conferir',
      ),
      DuoItemState.removed => (
        EgIcon(EgIcons.x, color: c.textSecondary),
        'Saiu da lista',
      ),
      DuoItemState.pending => (
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: c.lineStrong, width: 1.5),
          ),
        ),
        'Pendente',
      ),
    };
    final off =
        item.state == DuoItemState.pending ||
        item.state == DuoItemState.removed;
    final note = switch (item.state) {
      DuoItemState.waived => 'Aceito por você',
      DuoItemState.doing => 'Fazendo agora',
      DuoItemState.claimed => 'Feito, falta conferir',
      _ => item.note,
    };
    final now = item.state == DuoItemState.doing;
    final row = Semantics(
      label: state,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 16, height: 20, child: Center(child: glyph)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.text,
                  style: TouchType.hint.copyWith(
                    color: off ? c.textSecondary : c.textPrimary,
                    fontWeight: now ? FontWeight.w600 : null,
                    decoration: item.state == DuoItemState.removed
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                if (note != null && note.isNotEmpty)
                  Text(
                    note,
                    style: TouchType.small.copyWith(color: c.textSecondary),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (!now) return row;
    return _Underway(key: ValueKey('duo-now-${item.id}'), child: row);
  }
}

/// Os pontos que você confere se quiser: marcar não segura o merge.
class JobChecks extends StatelessWidget {
  const JobChecks({required this.duo, required this.job, super.key});

  final Duo duo;
  final DuoJob job;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, check) in job.checks.indexed)
        MergeSemantics(
          child: Semantics(
            checked: check.seen,
            child: Pressable(
              key: ValueKey('duo-check-${job.id}-$i'),
              onPressed: () => unawaited(
                askDuo(
                  context,
                  (duos) => duos.check(duo.id, job.id, i, seen: !check.seen),
                ),
              ),
              builder: (context, s) => ConstrainedBox(
                constraints: const BoxConstraints(minHeight: touchTarget),
                child: Row(
                  children: [
                    CheckSquare(on: check.seen),
                    const SizedBox(width: 12),
                    Expanded(child: Text(check.text, style: TouchType.body)),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
