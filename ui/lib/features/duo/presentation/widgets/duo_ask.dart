import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/checkbox.dart';
import '../../../../commons/widgets/eg/field.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_job.dart';
import '../cubit/duo_screen_cubit.dart';
import '../cubit/duos_cubit.dart';
import 'duo_parts.dart';
import 'duo_words.dart';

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

/// Apagar a bancada que ficou leva junto o que só existe nela: pergunta antes.
Future<void> clearKept(BuildContext context, Duo duo, DuoJob job) async {
  final duos = context.read<DuosCubit>();
  final sure = await confirmDialog(
    context,
    title: 'Apagar a bancada de "${job.title}"?',
    message: 'Some o que só existe nela: ${job.kept}. Não dá para desfazer.',
    confirmLabel: 'Apagar',
    destructive: true,
  );
  if (sure) unawaited(duos.move(duo.id, job.id, DuoMove.clear));
}

/// O pedido a você, dentro do cartão da tarefa: a pergunta que ele não pode
/// responder, o que travou, ou a entrega esperando o seu sim.
class DuoAsk extends StatelessWidget {
  const DuoAsk({required this.duo, required this.job, super.key});

  final Duo duo;
  final DuoJob job;

  @override
  Widget build(BuildContext context) {
    final duos = context.read<DuosCubit>();
    return switch (job.state) {
      DuoJobState.asking => DuoAskBox(
        title: job.question ?? 'Ele precisa de uma resposta sua',
        line: 'Enquanto isso, esta tarefa espera.',
        child: _Answer(
          key: ValueKey('duo-answer-${job.id}'),
          onSend: (text) => duos.answer(duo.id, job.id, text),
        ),
      ),
      DuoJobState.blocked => DuoAskBox(
        title: 'O que travou',
        line: job.notice ?? 'Ele não conseguiu seguir.',
        child: DuoActions(
          children: [
            Button(
              key: ValueKey('duo-retry-${job.id}'),
              label: 'Tentar de novo',
              kind: ButtonKind.primary,
              size: ButtonSize.sm,
              onPressed: () =>
                  unawaited(duos.move(duo.id, job.id, DuoMove.retry)),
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
      _ => _Approve(duo: duo, job: job),
    };
  }
}

/// O bloco de um pedido a você, no tom de quem espera.
class DuoAskBox extends StatelessWidget {
  const DuoAskBox({
    required this.title,
    required this.child,
    this.line,
    super.key,
  });

  final String title;
  final String? line;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Pedido para você',
    child: Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: context.eg.attention.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(EgeonRadius.corner),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: duoText(context, strong: true)),
          if (line case final line?) ...[
            const SizedBox(height: 2),
            Text(line, style: duoSmall(context)),
          ],
          const SizedBox(height: EgeonSpace.s3),
          child,
        ],
      ),
    ),
  );
}

/// Os botões de um pedido, que quebram de linha quando não cabem.
class DuoActions extends StatelessWidget {
  const DuoActions({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: EgeonSpace.s2,
    runSpacing: EgeonSpace.s2,
    crossAxisAlignment: WrapCrossAlignment.center,
    // Solto, o botão toma a largura toda.
    children: [for (final child in children) IntrinsicWidth(child: child)],
  );
}

/// Pronta: o seu sim, com o que conferir antes se você quiser.
class _Approve extends StatelessWidget {
  const _Approve({required this.duo, required this.job});

  final Duo duo;
  final DuoJob job;

  @override
  Widget build(BuildContext context) {
    final notice = job.notice;
    final why = job.inPlace
        ? 'Esta bancada não tem branch própria, então não há merge.'
        : job.delivery?.review ?? 'Passou na revisão, com a lista conferida.';
    final failed = duo.showing?.job == job.id ? duo.showing?.why : null;
    return DuoAskBox(
      title: job.inPlace ? 'Fazer o commit?' : 'Juntar na ${mainName(job)}?',
      line: notice ?? (job.checks.isEmpty || job.inPlace ? why : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: EgeonSpace.s3,
        children: [
          if (job.checks.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Se quiser conferir antes:', style: duoSmall(context)),
                const SizedBox(height: EgeonSpace.s1),
                DuoChecks(duo: duo, job: job),
              ],
            ),
          if (failed != null)
            Text(
              failed,
              key: ValueKey('duo-result-failed-${job.id}'),
              style: duoSmall(context, color: context.eg.attention),
            ),
          DuoActions(
            children: [
              DuoApproveButton(duo: duo, job: job),
              if (job.result != null) DuoResultButton(duo: duo, job: job),
              DuoAdjustButton(duo: duo, job: job),
            ],
          ),
        ],
      ),
    );
  }
}

/// Os pontos a conferir, com a caixinha: marcar é só para você se achar, não
/// segura o merge.
class DuoChecks extends StatelessWidget {
  const DuoChecks({required this.duo, required this.job, super.key});

  final Duo duo;
  final DuoJob job;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, check) in job.checks.indexed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Checkbox(
            key: ValueKey('duo-check-${job.id}-$i'),
            checked: check.seen,
            label: Text(check.text),
            onChanged: (seen) => unawaited(
              context.read<DuosCubit>().check(duo.id, job.id, i, seen: seen),
            ),
          ),
        ),
    ],
  );
}

class DuoApproveButton extends StatelessWidget {
  const DuoApproveButton({required this.duo, required this.job, super.key});

  final Duo duo;
  final DuoJob job;

  @override
  Widget build(BuildContext context) => Button(
    key: ValueKey('duo-merge-${job.id}'),
    label: job.inPlace ? 'Fazer o commit' : 'Aprovar merge',
    kind: ButtonKind.primary,
    size: ButtonSize.sm,
    onPressed: () => unawaited(
      context.read<DuosCubit>().move(duo.id, job.id, DuoMove.merge),
    ),
  );
}

/// Começa a frase do ajuste no campo da conversa; o resto é com você.
class DuoAdjustButton extends StatelessWidget {
  const DuoAdjustButton({required this.duo, required this.job, super.key});

  final Duo duo;
  final DuoJob job;

  @override
  Widget build(BuildContext context) => Button(
    key: ValueKey('duo-adjust-${job.id}'),
    label: 'Pedir ajuste',
    kind: ButtonKind.ghost,
    size: ButtonSize.sm,
    onPressed: () =>
        context.read<DuoScreenCubit>().draft(duo.id, 'Em “${job.title}”, '),
  );
}

/// Abre ou fecha o que a tarefa fez, ao lado da conversa.
class DuoResultButton extends StatelessWidget {
  const DuoResultButton({required this.duo, required this.job, super.key});

  final Duo duo;
  final DuoJob job;

  @override
  Widget build(BuildContext context) {
    final duos = context.read<DuosCubit>();
    final showing = duo.showing?.job == job.id ? duo.showing : null;
    final rising = showing?.state == DuoShowState.rising;
    final open = showing?.state == DuoShowState.open;
    return Button(
      key: ValueKey('duo-result-${job.id}'),
      label: rising
          ? 'Subindo o site…'
          : open
          ? 'Fechar o resultado'
          : 'Ver o resultado',
      size: ButtonSize.sm,
      onPressed: rising
          ? null
          : () => unawaited(duos.showResult(duo.id, open ? null : job.id)),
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
