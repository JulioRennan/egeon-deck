import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/field.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_job.dart';
import '../cubit/duos_cubit.dart';
import 'duo_parts.dart';

/// Encerrar joga fora o trabalho que não entrou: pergunta antes.
Future<void> dropJob(BuildContext context, Duo duo, DuoJob job) async {
  final duos = context.read<DuosCubit>();
  final sure = await confirmDialog(
    context,
    title: 'Encerrar "${job.title}"?',
    message: job.workbench == null
        ? 'A tarefa sai da fila.'
        : '${duo.name} para de mexer nela e o merge não acontece. A bancada '
              'e a branch ficam com você.',
    confirmLabel: 'Encerrar',
    destructive: true,
  );
  if (sure) unawaited(duos.move(duo.id, job.id, DuoMove.drop));
}

/// O pedido a você, dentro do cartão da tarefa: a pergunta que ele não pode
/// responder, o que travou, ou a entrega esperando o seu sim.
class DuoAsk extends StatelessWidget {
  const DuoAsk({required this.duo, required this.job, super.key});

  final Duo duo;
  final DuoJob job;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final duos = context.read<DuosCubit>();
    void move(DuoMove move) => unawaited(duos.move(duo.id, job.id, move));
    final (title, line, actions) = switch (job.state) {
      DuoJobState.asking => (
        job.question ?? 'Ele precisa de uma resposta sua',
        'Enquanto isso, esta tarefa espera.',
        _Answer(
          key: ValueKey('duo-answer-${job.id}'),
          onSend: (text) => duos.answer(duo.id, job.id, text),
        ),
      ),
      DuoJobState.blocked => (
        'Travou',
        job.notice ?? 'Ele não conseguiu seguir.',
        Wrap(
          spacing: EgeonSpace.s2,
          runSpacing: EgeonSpace.s2,
          children: [
            Button(
              key: ValueKey('duo-retry-${job.id}'),
              label: 'Tentar de novo',
              kind: ButtonKind.primary,
              size: ButtonSize.sm,
              onPressed: () => move(DuoMove.retry),
            ),
            Button(
              label: 'Encerrar',
              kind: ButtonKind.ghost,
              size: ButtonSize.sm,
              onPressed: () => unawaited(dropJob(context, duo, job)),
            ),
          ],
        ),
      ),
      _ => (
        'Aprovar o merge em ${job.base ?? 'principal'}',
        job.notice ??
            job.delivery?.review ??
            'Passou na revisão, com a lista toda conferida.',
        Wrap(
          spacing: EgeonSpace.s2,
          runSpacing: EgeonSpace.s2,
          children: [
            Button(
              key: ValueKey('duo-merge-${job.id}'),
              label: 'Aprovar merge',
              kind: ButtonKind.primary,
              size: ButtonSize.sm,
              onPressed: () => move(DuoMove.merge),
            ),
            Button(
              label: 'Já fiz o merge',
              kind: ButtonKind.ghost,
              size: ButtonSize.sm,
              onPressed: () => move(DuoMove.merged),
            ),
          ],
        ),
      ),
    };
    return Semantics(
      container: true,
      label: 'Pedido para você',
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(
          color: c.attention.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(EgeonRadius.corner),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: duoText(context, strong: true)),
            const SizedBox(height: 2),
            Text(line, style: duoSmall(context)),
            const SizedBox(height: EgeonSpace.s3),
            actions,
          ],
        ),
      ),
    );
  }
}

class _Answer extends StatefulWidget {
  const _Answer({required this.onSend, super.key});

  /// Falso, o core não recebeu: o texto fica.
  final Future<bool> Function(String text) onSend;

  @override
  State<_Answer> createState() => _AnswerState();
}

class _AnswerState extends State<_Answer> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final sent = await widget.onSend(text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (sent) _text.clear();
  }

  @override
  Widget build(BuildContext context) => FieldSurface(
    color: context.eg.obsidian,
    child: Row(
      spacing: EgeonSpace.s2,
      children: [
        Expanded(
          child: TextField(
            controller: _text,
            placeholder: 'A sua resposta',
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => unawaited(_send()),
          ),
        ),
        Button(
          label: 'Responder',
          kind: ButtonKind.primary,
          onPressed: _text.text.trim().isEmpty || _sending
              ? null
              : () => unawaited(_send()),
        ),
      ],
    ),
  );
}
