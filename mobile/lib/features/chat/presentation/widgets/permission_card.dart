import 'package:egeon_client/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_ds/commons/widgets/eg/live_dot.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/tool_words.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/entry.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/ticking.dart';
import '../../../../commons/widgets/touch_button.dart';
import 'people.dart';

/// Devolve falso se a resposta não foi.
typedef OnAnswer = Future<bool> Function({
  String? answer,
  String? choice,
  Map<String, List<String>>? answers,
  String? other,
});

/// As três respostas a um pedido de ferramenta. Respondido, um segundo toque não
/// manda de novo.
class AskButtons extends StatefulWidget {
  const AskButtons({required this.request, required this.onAnswer, super.key});

  final PermissionRequest request;
  final OnAnswer onAnswer;

  @override
  State<AskButtons> createState() => _AskButtonsState();
}

class _AskButtonsState extends State<AskButtons> {
  var _sent = false;

  @override
  void didUpdateWidget(AskButtons old) {
    super.didUpdateWidget(old);
    if (old.request.id != widget.request.id) _sent = false;
  }

  Future<void> _answer(String answer) async {
    setState(() => _sent = true);
    final went = await widget.onAnswer(answer: answer);
    if (mounted && !went) setState(() => _sent = false);
  }

  @override
  Widget build(BuildContext context) => ButtonRow([
    TouchButton(
      key: const ValueKey('allow'),
      label: 'Permitir',
      kind: TouchKind.primary,
      padding: 8,
      onPressed: _sent ? null : () => _answer('allow'),
    ),
    if (widget.request.canAlwaysAllow)
      TouchButton(
        key: const ValueKey('always'),
        label: 'Sempre',
        padding: 8,
        onPressed: _sent ? null : () => _answer('always'),
      ),
    TouchButton(
      key: const ValueKey('deny'),
      label: 'Negar',
      padding: 8,
      onPressed: _sent ? null : () => _answer('deny'),
    ),
  ]);
}

/// O pedido em aberto, em cima do campo de escrever e na mesma caixa: o que o
/// agente quer fazer, inteiro, e as respostas.
class ToolAsk extends StatelessWidget {
  const ToolAsk({
    required this.request,
    required this.waiting,
    required this.onAnswer,
    super.key,
  });

  final PermissionRequest request;

  /// Quantos outros pedidos vêm depois deste.
  final int waiting;
  final OnAnswer onAnswer;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final who = request.who;
    return Container(
      key: const ValueKey('permission-card'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          Row(
            children: [
              if (who != null) ...[
                RoundFace(People.persona(context, who), size: 36),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (who == null)
                        const TextSpan(text: 'Um agente')
                      else
                        People.name(context, who),
                      TextSpan(text: ' quer ${toolAction(request.tool)}'),
                    ],
                  ),
                  style: TouchType.body,
                ),
              ),
              if (waiting > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    '+$waiting',
                    semanticsLabel: 'mais $waiting pedidos',
                    style: TouchType.mono(13).copyWith(color: c.textSecondary),
                  ),
                ),
              if (request.openedAt case final since?)
                TickingClock(since, color: c.attention),
            ],
          ),
          if (request.summary.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.3,
              ),
              child: SingleChildScrollView(child: CommandBox(request.summary)),
            ),
          if (request.detail case final detail? when detail.isNotEmpty)
            Text(
              detail,
              style: TouchType.small.copyWith(color: c.textSecondary),
            ),
          AskButtons(request: request, onAnswer: onAnswer),
        ],
      ),
    );
  }
}

/// Uma pergunta do agente, no lugar do campo: as opções com o que ele explicou
/// de cada uma, e outra resposta por escrito.
class QuestionAsk extends StatefulWidget {
  const QuestionAsk({required this.request, required this.onAnswer, super.key});

  final PermissionRequest request;
  final OnAnswer onAnswer;

  @override
  State<QuestionAsk> createState() => _QuestionAskState();
}

class _QuestionAskState extends State<QuestionAsk> {
  final _picked = <String, Set<String>>{};
  final _other = TextEditingController();
  var _sent = false;

  PermissionRequest get _ask => widget.request;

  @override
  void didUpdateWidget(QuestionAsk old) {
    super.didUpdateWidget(old);
    if (old.request.id == _ask.id) return;
    _picked.clear();
    _other.clear();
    _sent = false;
  }

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  void _pick(PermissionQuestion question, String option) => setState(() {
    _other.clear();
    final chosen = _picked.putIfAbsent(question.question, () => {});
    if (!question.multiSelect) {
      chosen
        ..clear()
        ..add(option);
    } else if (!chosen.remove(option)) {
      chosen.add(option);
    }
  });

  Future<void> _send(Future<bool> Function() answer) async {
    setState(() => _sent = true);
    final went = await answer();
    if (mounted && !went) setState(() => _sent = false);
  }

  /// Uma pergunta de uma escolha só vai como `choice`, o caminho do CLI para
  /// ela.
  Future<bool> _submit() {
    final other = _other.text.trim();
    if (other.isNotEmpty) return widget.onAnswer(other: other);
    final only = _ask.questions.length == 1 ? _ask.questions.single : null;
    if (only != null && !only.multiSelect) {
      return widget.onAnswer(choice: _picked[only.question]!.single);
    }
    return widget.onAnswer(
      answers: {
        for (final e in _picked.entries) e.key: [...e.value],
      },
    );
  }

  bool get _ready =>
      _other.text.trim().isNotEmpty ||
      _ask.questions.every((q) => _picked[q.question]?.isNotEmpty ?? false);

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final who = _ask.who;
    return Container(
      key: const ValueKey('question-card'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.66,
      ),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.attention.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(EgeonRadius.lg),
        border: Border.all(color: c.attention.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          Row(
            children: [
              const SizedBox(width: 4),
              LiveDot(color: c.attention),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (who == null)
                        const TextSpan(text: 'Um agente')
                      else
                        People.name(context, who),
                      const TextSpan(text: ' pergunta'),
                    ],
                  ),
                  style: TouchType.body,
                ),
              ),
              if (_ask.openedAt case final since?)
                TickingClock(since, color: c.textSecondary),
            ],
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  for (final question in _ask.questions) ...[
                    Text(
                      question.question,
                      style: TouchType.input.copyWith(
                        height: 24 / 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    for (final (i, option) in question.options.indexed)
                      _Option(
                        label: option,
                        detail: question.detailOf(i),
                        many: question.multiSelect,
                        on:
                            _picked[question.question]?.contains(option) ??
                            false,
                        onPressed: _sent ? null : () => _pick(question, option),
                      ),
                  ],
                  Entry(
                    key: const ValueKey('other-answer'),
                    controller: _other,
                    placeholder: 'Outra resposta…',
                    inset: 14,
                    capitalize: true,
                    onChanged: (_) => setState(_picked.clear),
                  ),
                ],
              ),
            ),
          ),
          ButtonRow([
            TouchButton(
              key: const ValueKey('refuse'),
              label: 'Recusar',
              onPressed: _sent
                  ? null
                  : () => _send(() => widget.onAnswer(answer: 'deny')),
            ),
            TouchButton(
              key: const ValueKey('answer'),
              label: 'Responder',
              kind: TouchKind.primary,
              onPressed: _ready && !_sent ? () => _send(_submit) : null,
            ),
          ]),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.detail,
    required this.many,
    required this.on,
    required this.onPressed,
  });

  final String label;
  final String? detail;
  final bool many;
  final bool on;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      checked: on,
      child: Pressable(
        semanticLabel: label,
        onPressed: onPressed,
        builder: (context, s) => Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: on
                ? c.accent.withValues(alpha: 0.1)
                : s.pressed
                ? c.steel
                : c.carbon,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
            border: Border.all(color: on ? c.accent : c.lineStrong),
          ),
          child: Row(
            children: [
              if (many) CheckSquare(on: on) else RadioDot(on: on),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TouchType.body.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (detail case final detail?)
                      Text(
                        detail,
                        style: TouchType.small.copyWith(color: c.textSecondary),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
