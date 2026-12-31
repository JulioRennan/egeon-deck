import 'dart:math' as math;
import 'dart:async';

import 'package:egeon_client/commons/utils/markdown.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_client/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_ds/commons/utils/code_spans.dart';
import 'package:egeon_ds/commons/utils/diff_rows.dart';
import 'package:egeon_ds/commons/widgets/eg/code_block.dart' show highlightLine;
import 'package:egeon_ds/commons/widgets/eg/diff_view.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/md_text.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/clock_text.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../domain/chat_message.dart';
import '../cubit/chat_cubit.dart';
import 'people.dart';

/// Uma fala: a sua à direita, a do agente à esquerda com o rosto, a troca entre
/// agentes numa pílula no meio.
class MessageView extends StatelessWidget {
  const MessageView(this.message, {required this.onPreview, super.key});

  final ChatMessage message;

  /// Vai ver o que um agente abriu.
  final ValueChanged<PreviewBlock> onPreview;

  @override
  Widget build(BuildContext context) => switch (message.blocks.first) {
    final PromptBlock b => _Mine(b),
    final AnswerBlock b => _MyAnswer(b),
    final ConversationBlock b => _Exchange(b),
    final PreviewBlock b => _Opened(b, onPressed: () => onPreview(b)),
    SkillsNoteBlock(:final text) => Text(
      text,
      textAlign: TextAlign.center,
      style: TouchType.small.copyWith(color: context.eg.textSecondary),
    ),
    _ => _Theirs(message),
  };
}

/// Quem trabalha agora: o rosto e o que faz, no fim da conversa.
class BusyRow extends StatelessWidget {
  const BusyRow(this.busy, {super.key});

  final Busy busy;

  @override
  Widget build(BuildContext context) {
    final agent = busy.agent;
    return Row(
      children: [
        RoundFace(Persona.of(agent), activity: agent.activity),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                People.name(context, agent.id),
                TextSpan(text: ' ${busy.doing}'),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TouchType.hint.copyWith(color: context.eg.textSecondary),
          ),
        ),
      ],
    );
  }
}

const _sharp = Radius.circular(4);
const _round = Radius.circular(EgeonRadius.xl);

/// A hora no pé de um balão.
class BubbleClock extends StatelessWidget {
  const BubbleClock(this.at, {super.key});

  final DateTime at;

  @override
  Widget build(BuildContext context) => Text(
    clockText(at),
    style: TouchType.mono(12, 22).copyWith(color: context.eg.textSecondary),
  );
}

/// O balão do que você disse.
class MyBubble extends StatelessWidget {
  const MyBubble({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 318),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.eg.steelActive,
        borderRadius: const BorderRadius.only(
          topLeft: _round,
          topRight: _sharp,
          bottomLeft: _round,
          bottomRight: _round,
        ),
      ),
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: children,
        ),
      ),
    ),
  );
}

/// O balão de quem responde a você. O recheio cuida das margens dos lados.
class TheirBubble extends StatelessWidget {
  const TheirBubble({required this.child, this.continues = false, super.key});

  final Widget child;

  /// Segue a fala de cima: sem a ponta do rosto.
  final bool continues;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(
      color: context.eg.carbon,
      borderRadius: BorderRadius.only(
        topLeft: continues ? _round : _sharp,
        topRight: _round,
        bottomLeft: _round,
        bottomRight: _round,
      ),
    ),
    child: child,
  );
}

/// "para front 20:19", no pé do seu balão.
class _To extends StatelessWidget {
  const _To(this.id, {this.at, this.state});

  final String id;
  final DateTime? at;

  /// O que falta para chegar, no lugar da hora.
  final String? state;

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
    style: TouchType.tiny.copyWith(
      height: 22 / 12,
      color: context.eg.textSecondary,
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.end,
      spacing: 6,
      children: [
        const Text('para'),
        Flexible(
          child: Text.rich(
            People.name(context, id),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (state case final state?) Text(state),
        if (at case final at?) BubbleClock(at),
      ],
    ),
  );
}

class _Mine extends StatelessWidget {
  const _Mine(this.block);

  final PromptBlock block;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final extras = [
      for (final quote in block.quotes) quote.chip,
      ?block.imagesLabel,
    ];
    final chat = context.read<ChatCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        MyBubble(
          children: [
            if (extras.isNotEmpty)
              Text(
                extras.join(', '),
                style: TouchType.small.copyWith(color: c.accent),
              ),
            if (block.text.isNotEmpty) Text(block.text, style: TouchType.body),
            _To(
              block.to.id,
              at: block.pending || block.held ? null : block.at,
              state: block.pending
                  ? 'enviando…'
                  : block.held
                  ? 'espera o turno acabar'
                  : null,
            ),
          ],
        ),
        if (block.held)
          TouchButton(
            label: 'Enviar agora',
            kind: TouchKind.ghost,
            padding: 8,
            onPressed: () => unawaited(
              attempt(context, () => chat.sendNow(block.messageKey)),
            ),
          ),
      ],
    );
  }
}

class _MyAnswer extends StatelessWidget {
  const _MyAnswer(this.block);

  final AnswerBlock block;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return MyBubble(
      children: [
        for (final item in block.items) ...[
          Text(
            item.question,
            style: TouchType.small.copyWith(color: c.textSecondary),
          ),
          Text(
            item.answer ?? (block.refused ? 'Não respondi' : 'Sem resposta'),
            style: TouchType.body,
          ),
        ],
        _To(block.to.id, at: block.at),
      ],
    );
  }
}

/// A fala de um agente: o rosto e o balão, com os passos dobrados dentro.
class _Theirs extends StatelessWidget {
  const _Theirs(this.message);

  static const _side = 14.0;

  /// O que já se vê em outro lugar da tela: o pedido e o "terminou".
  static const _quiet = {'waiting', 'asking'};

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final id = message.from?.id ?? '';
    final agent = People.of(context, id);
    final about = agent?.description ?? agent?.role ?? message.from?.role;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (message.continues)
          const SizedBox(width: 40)
        else
          RoundFace(
            People.persona(context, id),
            activity: _quiet.contains(agent?.activity) ? null : agent?.activity,
            crown: agent?.maestro ?? false,
          ),
        const SizedBox(width: 10),
        Flexible(
          child: TheirBubble(
            continues: message.continues,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                if (!message.continues)
                  _inset(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      spacing: 8,
                      children: [
                        Text.rich(
                          People.name(context, id),
                          style: TouchType.body,
                        ),
                        if (about != null && about.isNotEmpty)
                          Flexible(
                            child: Text(
                              about.split('\n').first,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TouchType.small.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                for (final (i, block) in message.blocks.indexed)
                  ..._block(
                    context,
                    block,
                    after: i == 0 ? null : message.blocks[i - 1],
                    before: message.blocks.elementAtOrNull(i + 1),
                  ),
                if (message.at case final at?)
                  Align(
                    alignment: Alignment.centerRight,
                    child: _inset(
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: BubbleClock(at),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: _side),
    child: child,
  );

  Iterable<Widget> _block(
    BuildContext context,
    ChatBlock block, {
    ChatBlock? after,
    ChatBlock? before,
  }) {
    final c = context.eg;
    final chat = context.read<ChatCubit>();
    return switch (block) {
      ProseBlock(:final blocks) => [_inset(Prose(blocks))],
      CodeBlock(:final code, :final lines) => [
        _inset(
          CodeBox(
            code: code,
            spans: lines == null ? null : codeTokenSpans(lines, c),
          ),
        ),
      ],
      final GroupBlock b => [
        _inset(
          _Fold(
            text: b.summary,
            open: b.level != GroupLevel.summary,
            onPressed: () => chat.cycle(b.id),
          ),
        ),
      ],
      final StepBlock b => [
        _inset(
          _StepLine(
            b,
            ruled: after is StepBlock,
            joined: before is StepBlock && !b.expanded,
            onPressed: () => chat.toggle(b.id),
          ),
        ),
        if (b.expanded) ..._detail(b.step),
      ],
      DiffBlock(:final lines) => [_Diff(lines)],
      SkillUseBlock(:final name) => [
        _inset(
          Text(
            'Usou a skill $name',
            style: TouchType.hint.copyWith(color: c.textSecondary),
          ),
        ),
      ],
      _ => const [],
    };
  }

  static List<Widget> _detail(ChatStep step) => [
    if (step.detail case final detail? when detail.isNotEmpty)
      _inset(CodeBox(code: detail)),
    if (step.output case final output? when output.isNotEmpty)
      _inset(CodeBox(code: output)),
    if (step.hasDiff) _Diff(step.diff!),
  ];
}

/// O texto de um balão, com o nome de cada agente na cor dele.
class Prose extends StatelessWidget {
  const Prose(this.blocks, {super.key});

  final List<MdBlock> blocks;

  @override
  Widget build(BuildContext context) {
    final base = TouchType.body.copyWith(color: context.eg.textPrimary);
    TextStyle heading(double size) =>
        base.copyWith(fontSize: size, fontWeight: FontWeight.w600);
    return MdColumn(
      blocks: blocks,
      plain: (text, style) => People.paint(context, text, style),
      style: MdStyle(
        base: base,
        headings: [heading(18), heading(17), heading(16)],
      ),
    );
  }
}

/// "Leu 2 arquivos e editou 1": abre e fecha os passos.
class _Fold extends StatelessWidget {
  const _Fold({
    required this.text,
    required this.open,
    required this.onPressed,
  });

  final String text;
  final bool open;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      semanticLabel: open ? 'Fechar: $text' : 'Abrir: $text',
      onPressed: onPressed,
      builder: (context, s) {
        final color = s.pressed ? c.textPrimary : c.textSecondary;
        return Container(
          // O alvo é de 44; o vão do balão entra nele.
          constraints: const BoxConstraints(minHeight: 32),
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(text, style: TouchType.hint.copyWith(color: color)),
              ),
              const SizedBox(width: 6),
              EgIcon(
                open ? EgIcons.chevronDown : EgIcons.chevronRight,
                size: EgIconSize.sm,
                color: color,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StepLine extends StatelessWidget {
  const _StepLine(
    this.block, {
    required this.ruled,
    required this.joined,
    required this.onPressed,
  });

  final StepBlock block;

  /// Um fio a separa do passo de cima.
  final bool ruled;

  /// Outro passo vem logo embaixo.
  final bool joined;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final step = block.step;
    final color = step.isError ? c.danger : c.textPrimary;
    final icon = switch (step.glyph) {
      ChatStep.thinking => EgIcons.sparkle,
      r'$' => EgIcons.terminal,
      '±' => EgIcons.edit,
      '⇄' => EgIcons.sendPlane,
      _ => EgIcons.file,
    };
    return Pressable(
      onPressed: step.isExpandable ? onPressed : null,
      builder: (context, s) => Container(
        // 44 por linha; o vão de 6 entre os blocos do balão entra na conta.
        padding: EdgeInsets.only(top: ruled ? 6 : 2, bottom: joined ? 0 : 6),
        decoration: BoxDecoration(
          border: ruled ? Border(top: BorderSide(color: c.line)) : null,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(
            children: [
              EgIcon(icon, color: c.textSecondary),
              const SizedBox(width: 10),
              Expanded(child: _text(step, color, c.steel)),
              if (step.diffCounts case (:final added, :final removed)?) ...[
                const SizedBox(width: 10),
                Text(
                  '+$added',
                  style: TouchType.code.copyWith(color: c.diffAddFg),
                ),
                const SizedBox(width: 10),
                Text(
                  '−$removed',
                  style: TouchType.code.copyWith(color: c.diffDelFg),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// "Leu produtos.ts": o arquivo vai numa caixinha de código; um comando, todo
  /// em mono.
  Widget _text(ChatStep step, Color color, Color chip) {
    final lines = block.expanded ? null : 2;
    final overflow = block.expanded ? null : TextOverflow.ellipsis;
    final file = step.path?.split('/').last ?? step.text.split(' ').last;
    final names =
        file.contains('.') && step.text.endsWith(' $file') && !step.isThinking;
    if (!names || step.glyph == r'$') {
      return Text(
        step.text,
        maxLines: lines,
        overflow: overflow,
        style: (step.isThinking ? TouchType.hint : TouchType.code).copyWith(
          color: color,
        ),
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: step.text.substring(0, step.text.length - file.length),
          ),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: chip,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                file,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TouchType.mono(13, 17.5).copyWith(color: color),
              ),
            ),
          ),
        ],
      ),
      maxLines: lines,
      overflow: overflow,
      style: TouchType.hint.copyWith(color: color),
    );
  }
}

/// O diff numa coluna só, de borda a borda do balão.
class _Diff extends StatelessWidget {
  const _Diff(this.lines);

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = TouchType.mono(12, 20).copyWith(color: c.synText);
    final rows = diffRowsOf(lines).rows;
    final indent = _indentOf(rows);
    return Container(
      width: double.infinity,
      color: c.obsidian,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          for (final (i, row) in rows.indexed)
            if (row.fold == null)
              for (final cell in _cells(row)) _line(c, style, cell, indent)
            else if (i > 0)
              SizedBox(
                height: 20,
                child: Text('…', style: style.copyWith(color: c.textMuted)),
              ),
        ],
      ),
    );
  }

  /// O recuo que todas as linhas têm: no celular a largura vale mais.
  static int _indentOf(List<DiffRow> rows) {
    int? least;
    for (final row in rows) {
      for (final cell in _cells(row)) {
        final text = cell.text;
        if (text.trim().isEmpty) continue;
        final own = text.length - text.trimLeft().length;
        least = math.min(least ?? own, own);
      }
    }
    return least ?? 0;
  }

  static Iterable<DiffCell> _cells(DiffRow row) => [
    if (row.left case final left?)
      if (left.sign == null) row.right ?? left else left,
    if (row.right case final right? when right.sign != null) right,
  ];

  Widget _line(EgeonColors c, TextStyle style, DiffCell cell, int indent) {
    final (ground, ink, mark) = switch (cell.sign) {
      DiffSign.added => (c.diffAddBg, c.diffAddFg, '+'),
      DiffSign.removed => (c.diffDelBg, c.diffDelFg, '−'),
      null => (EgeonColors.clear, c.textMuted, ''),
    };
    return ColoredBox(
      color: ground,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: cell.n > 999 ? 44 : 36,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                '${cell.n}',
                maxLines: 1,
                textAlign: TextAlign.right,
                style: style.copyWith(color: ink),
              ),
            ),
          ),
          SizedBox(
            width: 14,
            child: Text(mark, style: style.copyWith(color: ink)),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: highlightLine(
                  cell.text.substring(math.min(indent, cell.text.length)),
                  c,
                  quiet: true,
                ),
              ),
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

/// "front abriu pedidos.md", no fim da fala dele: tocar leva à prévia.
class _Opened extends StatelessWidget {
  const _Opened(this.block, {required this.onPressed});

  final PreviewBlock block;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final title = EditorTab.of(block.tab).title;
    return Center(
      child: Pressable(
        key: ValueKey('opened-${block.id}'),
        onPressed: onPressed,
        builder: (context, s) => Container(
          constraints: const BoxConstraints(minHeight: touchTarget),
          padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
          decoration: BoxDecoration(
            color: s.pressed ? c.steel : c.carbon,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              RoundFace(
                People.persona(context, block.node),
                size: 28,
                surface: c.carbon,
              ),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      People.name(context, block.node),
                      TextSpan(text: ' abriu $title'),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.hint.copyWith(color: c.textSecondary),
                ),
              ),
              EgIcon(
                EgIcons.chevronRight,
                size: EgIconSize.sm,
                color: c.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A troca entre agentes: os rostos e o resumo numa pílula; aberta, as falas.
class _Exchange extends StatelessWidget {
  const _Exchange(this.block);

  final ConversationBlock block;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final who = {block.from.id, ...block.peers};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Pressable(
            key: ValueKey('exchange-${block.id}'),
            semanticLabel: block.open
                ? 'Fechar: ${block.summary}'
                : 'Abrir: ${block.summary}',
            onPressed: () => context.read<ChatCubit>().toggle(block.id),
            builder: (context, s) => Container(
              constraints: const BoxConstraints(minHeight: touchTarget),
              padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
              decoration: BoxDecoration(
                color: s.pressed ? c.steel : c.carbon,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FaceStack([
                    for (final id in who) People.persona(context, id),
                  ], surface: c.carbon),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      block.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TouchType.hint.copyWith(color: c.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 10),
                  EgIcon(
                    block.open ? EgIcons.chevronDown : EgIcons.chevronRight,
                    size: EgIconSize.sm,
                    color: c.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (block.open)
          for (final message in block.messages)
            if (message.text.isNotEmpty) _said(context, message),
      ],
    );
  }

  Widget _said(BuildContext context, ConversationMessage message) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RoundFace(People.persona(context, message.from), size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            People.name(context, message.from),
                            const TextSpan(text: ' para '),
                            People.name(context, message.to),
                          ],
                        ),
                        style: TouchType.small.copyWith(color: c.textSecondary),
                      ),
                    ),
                    BubbleClock(message.at),
                  ],
                ),
                Text(message.text, style: TouchType.hint),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
