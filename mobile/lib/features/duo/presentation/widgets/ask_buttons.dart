import 'package:egeon_client/features/duo/domain/duo_words.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/touch_button.dart';
import '../duo_actions.dart';

/// O que ele pergunta, numa linha.
String askTitle(DuoJob job) => switch (job.state) {
  DuoJobState.asking => job.question ?? 'Ele precisa de uma resposta sua',
  DuoJobState.blocked => 'Travou',
  _ when job.inPlace => 'Fazer o commit?',
  _ => 'Juntar na ${mainName(job)}?',
};

/// Por que ele pergunta; nulo, o título basta.
String? askWhy(DuoJob job) => switch (job.state) {
  DuoJobState.asking => null,
  DuoJobState.blocked => job.notice ?? 'Ele não conseguiu seguir.',
  _ => job.notice,
};

/// As respostas a uma tarefa que espera você, iguais no Início, na conversa e
/// na lista. Respondido, um segundo toque não manda de novo.
class AskButtons extends StatefulWidget {
  const AskButtons({
    required this.duo,
    required this.job,
    required this.onResult,
    this.onReply,
    this.onAdjust,
    super.key,
  });

  final Duo duo;
  final DuoJob job;

  /// Ver o que a tarefa fez.
  final VoidCallback onResult;

  /// Ir escrever a resposta; nulo onde o campo já está à mão.
  final VoidCallback? onReply;
  final VoidCallback? onAdjust;

  @override
  State<AskButtons> createState() => _AskButtonsState();
}

class _AskButtonsState extends State<AskButtons> {
  var _sent = false;

  @override
  void didUpdateWidget(AskButtons old) {
    super.didUpdateWidget(old);
    // Voltou a esperar você: o merge que não saiu pode ser tentado de novo.
    if (old.job.id != widget.job.id ||
        old.job.state != widget.job.state ||
        old.job.notice != widget.job.notice) {
      _sent = false;
    }
  }

  Future<void> _move(DuoMove move) async {
    setState(() => _sent = true);
    final went = await moveJob(context, widget.duo, widget.job, move);
    if (mounted && !went) setState(() => _sent = false);
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    return switch (job.state) {
      DuoJobState.asking => switch (widget.onReply) {
        null => const SizedBox.shrink(),
        final reply => TouchButton(
          key: ValueKey('duo-reply-${job.id}'),
          label: 'Responder',
          kind: TouchKind.primary,
          onPressed: reply,
        ),
      },
      DuoJobState.blocked => ButtonRow([
        TouchButton(
          key: ValueKey('duo-retry-${job.id}'),
          label: 'Tentar de novo',
          kind: TouchKind.primary,
          padding: 8,
          onPressed: _sent ? null : () => _move(DuoMove.retry),
        ),
        TouchButton(
          label: 'Encerrar',
          padding: 8,
          onPressed: _sent ? null : () => dropJob(context, widget.duo, job),
        ),
      ]),
      _ => _ready(job),
    };
  }

  Widget _ready(DuoJob job) {
    final result = job.result != null && job.workbench != null;
    return ButtonRow([
      if (result)
        TouchButton(
          key: ValueKey('duo-result-${job.id}'),
          label: 'Ver o resultado',
          kind: TouchKind.primary,
          padding: 8,
          onPressed: widget.onResult,
        ),
      TouchButton(
        key: ValueKey('duo-merge-${job.id}'),
        label: job.inPlace ? 'Fazer o commit' : 'Aprovar merge',
        kind: result ? TouchKind.secondary : TouchKind.primary,
        padding: 8,
        onPressed: _sent ? null : () => _move(DuoMove.merge),
      ),
      if (!result)
        if (widget.onAdjust case final adjust?)
          TouchButton(label: 'Pedir ajuste', padding: 8, onPressed: adjust),
    ]);
  }
}
