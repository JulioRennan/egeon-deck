import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/checkbox.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/permission_request.dart';
import 'chat_face.dart';
import 'chat_palette.dart';
import 'chat_people.dart';

/// O verbo de uma ferramenta, para "revisor quer editar lib/a.dart": o que o
/// pedido diz em português. Ferramenta que não se conhece fica "usar X".
String toolVerb(String tool) => switch (tool) {
  'Edit' || 'MultiEdit' || 'NotebookEdit' || 'edit_file' => 'editar',
  'Write' || 'write_file' => 'escrever',
  'Read' => 'ler',
  'Bash' || 'BashOutput' || 'run_command' => 'rodar',
  'Glob' || 'Grep' || 'LS' => 'buscar em',
  'WebFetch' => 'abrir',
  'WebSearch' => 'pesquisar',
  'Task' => 'delegar',
  _ => 'usar $tool',
};

/// O que se pede, dito inteiro: o comando ou o arquivo vai na linha de baixo.
String toolAsk(String tool) => switch (tool) {
  'Edit' || 'MultiEdit' || 'NotebookEdit' || 'edit_file' => 'editar um arquivo',
  'Write' || 'write_file' => 'escrever um arquivo',
  'Read' => 'ler um arquivo',
  'Bash' || 'BashOutput' || 'run_command' => 'rodar um comando',
  'Glob' || 'Grep' || 'LS' => 'buscar em arquivos',
  'WebFetch' => 'abrir uma página',
  'WebSearch' => 'pesquisar na web',
  'Task' => 'delegar uma tarefa',
  _ => toolVerb(tool),
};

/// O pedido de permissão: o agente quer usar uma ferramenta, ou faz perguntas.
/// No topo do campo de mensagem; com [framed], numa caixa só dele.
class PermissionTray extends StatefulWidget {
  const PermissionTray({
    required this.request,
    required this.agentName,
    required this.onAnswer,
    required this.onChoose,
    required this.onAnswerAll,
    this.framed = false,
    super.key,
  });

  final bool framed;

  final PermissionRequest request;

  /// Quem pede, para o título.
  final String agentName;
  final void Function(String request, String answer) onAnswer;
  final void Function(String request, String choice) onChoose;
  final void Function(String request, Map<String, List<String>> answers)
  onAnswerAll;

  @override
  State<PermissionTray> createState() => _PermissionTrayState();
}

class _PermissionTrayState extends State<PermissionTray> {
  final _picked = <String, List<String>>{};

  PermissionRequest get _ask => widget.request;

  @override
  void didUpdateWidget(PermissionTray oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request.id != widget.request.id) _picked.clear();
  }

  bool get _complete =>
      _ask.questions.every((q) => (_picked[q.question] ?? const []).isNotEmpty);

  void _toggle(PermissionQuestion question, String option) => setState(() {
    final list = _picked.putIfAbsent(question.question, () => []);
    if (question.multiSelect) {
      if (!list.remove(option)) list.add(option);
    } else {
      list
        ..clear()
        ..add(option);
    }
  });

  /// Uma pergunta de uma escolha vai como `choice`, o caminho do CLI para ela;
  /// o resto, junto, em `answers`.
  void _submit() {
    final only = _ask.questions.length == 1 ? _ask.questions.single : null;
    if (only != null && !only.multiSelect) {
      return widget.onChoose(_ask.id, _picked[only.question]!.single);
    }
    widget.onAnswerAll(_ask.id, {
      for (final e in _picked.entries) e.key: [...e.value],
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final verb = _ask.isQuestion ? ' pergunta' : ' quer ${toolAsk(_ask.tool)}';
    final who = ChatPalette.ofId(context, widget.agentName);
    return DecoratedBox(
      key: const ValueKey('permission-tray'),
      decoration: widget.framed
          ? BoxDecoration(
              color: c.carbon,
              borderRadius: BorderRadius.circular(EgeonRadius.lg),
              border: Border.all(color: c.lineStrong),
            )
          : const BoxDecoration(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                // Estreito, os botões descem: o comando não pode sumir.
                final beside = box.maxWidth >= _besideFrom;
                final row = Row(
                  children: [
                    ChatFace(
                      widget.agentName,
                      size: 36,
                      activity: 'asking',
                      surface: c.carbon,
                    ),
                    const SizedBox(width: EgeonSpace.s3),
                    Expanded(
                      child: Tooltip(
                        key: const ValueKey('permission-summary-tip'),
                        message: _ask.summary,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          spacing: EgeonSpace.s05,
                          children: [
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: ChatPeople.nameOf(
                                      context,
                                      widget.agentName,
                                    ),
                                    style: TextStyle(
                                      color: who,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  TextSpan(text: verb),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: EgeonType.small.copyWith(
                                color: c.textPrimary,
                                decoration: TextDecoration.none,
                              ),
                            ),
                            // O que se aprova (arquivo, comando, URL). Longo, quebra
                            // em até 3 linhas antes de cortar, e a dica traz o texto
                            // inteiro: não se aprova o que não se lê.
                            if (!_ask.isQuestion && _ask.summary.isNotEmpty)
                              Text(
                                _ask.summary.replaceAll('\n', ' ⏎ '),
                                key: const ValueKey('permission-summary'),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: EgeonType.monoMeta.copyWith(
                                  fontSize: 12,
                                  color: c.textSecondary,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (!_ask.isQuestion && beside) ..._tool(),
                  ],
                );
                if (_ask.isQuestion || beside) return row;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: EgeonSpace.s3,
                  children: [
                    row,
                    Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        runSpacing: EgeonSpace.s1,
                        // O Button ocupa a largura que lhe dão, e no Wrap ela é
                        // a linha inteira.
                        children: [
                          for (final piece in _tool())
                            IntrinsicWidth(child: piece),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            if (!_ask.isQuestion && _ask.detail != null)
              Padding(
                padding: const EdgeInsets.only(left: 48, top: 4),
                child: Text(
                  _ask.detail!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.caption.copyWith(
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            if (_ask.isQuestion)
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _questions(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static const _besideFrom = 520.0;

  /// Permitir · Sempre · Negar: o texto fixo do DS.
  List<Widget> _tool() => [
    const SizedBox(width: 10),
    Button(
      key: const ValueKey('permission-allow'),
      label: 'Permitir',
      size: ButtonSize.sm,
      kind: ButtonKind.primary,
      onPressed: () => widget.onAnswer(_ask.id, 'allow'),
    ),
    if (_ask.canAlwaysAllow) ...[
      const SizedBox(width: 6),
      Button(
        key: const ValueKey('permission-always'),
        label: 'Sempre',
        size: ButtonSize.sm,
        kind: ButtonKind.secondary,
        onPressed: () => widget.onAnswer(_ask.id, 'always'),
      ),
    ],
    const SizedBox(width: 6),
    Button(
      key: const ValueKey('permission-deny'),
      label: 'Negar',
      size: ButtonSize.sm,
      kind: ButtonKind.secondary,
      onPressed: () => widget.onAnswer(_ask.id, 'deny'),
    ),
  ];

  /// Recusa a pergunta: o agente segue sem a resposta. Vai junto do
  /// "Responder" ou, sem ele, ao fim das opções da última pergunta.
  Widget get _refuse => Button(
    key: const ValueKey('permission-refuse'),
    label: 'Recusar',
    size: ButtonSize.sm,
    kind: ButtonKind.secondary,
    onPressed: () => widget.onAnswer(_ask.id, 'deny'),
  );

  List<Widget> _questions() {
    final c = context.eg;
    final many = _ask.questions.length > 1;
    return [
      for (final (index, q) in _ask.questions.indexed)
        // Um card por pergunta: com duas ou mais, cada uma é um bloco
        // separado, com o tipo de escolha escrito no topo.
        Container(
          key: ValueKey('question-$index'),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
          decoration: BoxDecoration(
            color: c.graphite,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: c.lineSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Text(
                      '${q.header == null ? '' : '${q.header} · '}${q.question}',
                      style: EgeonType.small.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      [
                        if (many) '${index + 1} de ${_ask.questions.length}',
                        q.multiSelect ? 'escolha uma ou mais' : 'escolha uma',
                      ].join(' · '),
                      key: ValueKey('question-kind-$index'),
                      style: EgeonType.caption.copyWith(
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              for (final option in q.options)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: OptionTile(
                    key: ValueKey('option-$index-$option'),
                    label: option,
                    multi: q.multiSelect,
                    checked: (_picked[q.question] ?? const []).contains(option),
                    onPressed: () => _toggle(q, option),
                  ),
                ),
            ],
          ),
        ),
      // Numa Row, e não num Wrap: o botão do DS centraliza o rótulo e, com
      // largura sobrando, se esticaria até a borda.
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Button(
            key: const ValueKey('permission-submit'),
            label: 'Responder',
            size: ButtonSize.sm,
            onPressed: _complete ? _submit : null,
          ),
          const SizedBox(width: 6),
          _refuse,
        ],
      ),
    ];
  }
}

/// A opção de uma pergunta: uma linha da largura do card, com o círculo
/// (uma escolha) ou o quadrado (várias) à esquerda. Marcada, o tom de seleção.
class OptionTile extends StatelessWidget {
  const OptionTile({
    required this.label,
    required this.multi,
    required this.checked,
    required this.onPressed,
    super.key,
  });

  final String label;
  final bool multi;
  final bool checked;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      checked: checked,
      inMutuallyExclusiveGroup: !multi,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: label,
        builder: (context, s) => Container(
          constraints: const BoxConstraints(minHeight: 30),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: checked
                ? c.accentSoft
                : s.hovered || s.pressed
                ? c.steel
                : null,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              ControlBox(
                on: checked,
                state: s,
                shape: multi ? BoxShape.rectangle : BoxShape.circle,
                child: multi && checked
                    ? EgIcon(
                        EgIcons.check,
                        size: EgIconSize.xs,
                        bold: true,
                        color: c.onAccent,
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: EgeonType.small.copyWith(
                    color: checked ? c.textPrimary : c.textSecondary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
