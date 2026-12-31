import 'package:egeon_client/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/tool_words.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/ticking.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../domain/home_board.dart';

/// Devolve falso se a resposta não foi.
typedef Answer = Future<bool> Function({String? answer, String? choice});

/// Alguém esperando você: responde-se daqui mesmo; tocar no personagem abre a
/// conversa.
class AskCard extends StatefulWidget {
  const AskCard({
    required this.who,
    required this.large,
    required this.onOpen,
    required this.onAnswer,
    super.key,
  });

  final HomeAgent who;

  /// O primeiro da fila ganha o palco grande.
  final bool large;
  final VoidCallback onOpen;
  final Answer onAnswer;

  @override
  State<AskCard> createState() => _AskCardState();
}

class _AskCardState extends State<AskCard> {
  /// Respondido: até o pedido sair, um segundo toque não manda de novo.
  var _sent = false;

  @override
  void didUpdateWidget(AskCard old) {
    super.didUpdateWidget(old);
    if (old.who.key != widget.who.key) _sent = false;
  }

  Future<void> _answer({String? answer, String? choice}) async {
    setState(() => _sent = true);
    final went = await widget.onAnswer(answer: answer, choice: choice);
    if (mounted && !went) setState(() => _sent = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final request = widget.who.request;
    // A pergunta cabe num cartão baixo: quem manda ali é o texto dela.
    final tall = widget.large && !(request?.isQuestion ?? false);
    return Panel(
      edge: c.attention.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Pressable(
            semanticLabel: '${widget.who.agent.title}. ${_line()}',
            onPressed: widget.onOpen,
            builder: (context, s) => tall ? _big(c) : _small(c),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              tall ? 12 : 10,
              14,
              tall ? 14 : 12,
            ),
            child: _body(request),
          ),
        ],
      ),
    );
  }

  String _line() => switch (widget.who.request) {
    null => widget.who.agent.status,
    PermissionRequest(isQuestion: true, :final questions) =>
      questions.first.question,
    final ask => wants(ask.tool),
  };

  Widget _big(EgeonColors c) {
    final agent = widget.who.agent;
    final persona = Persona.of(agent);
    final color = persona.tint(c);
    return Stage(
      glow: color,
      at: const Offset(0.22, 0.8),
      strength: 0.3,
      child: SizedBox(
        height: 136,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Figure(persona, size: 128, activity: agent.activity),
              const SizedBox(width: 14),
              Expanded(
                child: SizedBox(
                  height: 136,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        agent.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TouchType.title.copyWith(color: color),
                      ),
                      if (_role(widget.who) case final role?) ...[
                        const SizedBox(height: 2),
                        Text(
                          role,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TouchType.hint.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              _line(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TouchType.hint.copyWith(
                                color: c.attention,
                              ),
                            ),
                          ),
                          if (widget.who.since case final since?) ...[
                            const SizedBox(width: 8),
                            TickingClock(since, line: 20, color: c.attention),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _small(EgeonColors c) {
    final agent = widget.who.agent;
    final persona = Persona.of(agent);
    final color = persona.tint(c);
    return Stage(
      glow: color,
      at: const Offset(0.12, 0.9),
      strength: 0.26,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 14, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Figure(persona, size: 64, activity: agent.activity),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 64),
                padding: const EdgeInsets.only(bottom: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            agent.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TouchType.body.copyWith(
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          ),
                        ),
                        if (widget.who.since case final since?)
                          TickingClock(since, color: c.attention),
                      ],
                    ),
                    Text(
                      _line(),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TouchType.button.copyWith(
                        fontWeight: FontWeight.w400,
                        color: c.textPrimary,
                      ),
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

  Widget _body(PermissionRequest? request) {
    if (request == null) {
      return TouchButton(label: 'Abrir a conversa', onPressed: widget.onOpen);
    }
    if (request.isQuestion) return _question(request);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (request.summary.isNotEmpty) ...[
          CommandBox(request.summary),
          const SizedBox(height: 10),
        ],
        ButtonRow([
          TouchButton(
            key: ValueKey('allow-${request.id}'),
            label: 'Permitir',
            kind: TouchKind.primary,
            padding: 8,
            onPressed: _sent ? null : () => _answer(answer: 'allow'),
          ),
          if (request.canAlwaysAllow)
            TouchButton(
              label: 'Sempre',
              padding: 8,
              onPressed: _sent ? null : () => _answer(answer: 'always'),
            ),
          TouchButton(
            label: 'Negar',
            padding: 8,
            onPressed: _sent ? null : () => _answer(answer: 'deny'),
          ),
        ]),
      ],
    );
  }

  /// Uma pergunta de uma escolha curta responde-se daqui; as outras, na
  /// conversa, onde cabem as explicações.
  Widget _question(PermissionRequest request) {
    final question = request.questions.first;
    final short =
        request.questions.length == 1 &&
        !question.multiSelect &&
        question.options.length <= 2 &&
        question.options.every((o) => o.length <= 14);
    if (!short) {
      return TouchButton(
        label: 'Responder',
        kind: TouchKind.primary,
        onPressed: widget.onOpen,
      );
    }
    return Row(
      children: [
        for (final option in question.options) ...[
          Expanded(
            child: TouchButton(
              label: option,
              padding: 8,
              onPressed: _sent ? null : () => _answer(choice: option),
            ),
          ),
          const SizedBox(width: 8),
        ],
        TouchButton(
          label: 'Outra…',
          kind: TouchKind.ghost,
          padding: 8,
          onPressed: widget.onOpen,
        ),
      ],
    );
  }
}

String? _role(HomeAgent who) {
  final text = who.agent.description ?? who.agent.role ?? '';
  return text.isEmpty ? null : text;
}
