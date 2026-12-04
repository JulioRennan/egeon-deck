import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/diff_view.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/info_pill.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';
import 'chat_palette.dart';
import 'diff_rows.dart';
import 'md_text.dart';
import 'message_frame.dart';

/// O que uma linha da thread pede à tela que a hospeda.
class ChatRowActions {
  const ChatRowActions({
    required this.onToggleStep,
    required this.onCycleGroup,
    required this.onQuote,
    this.onLink,
    this.onReply,
  });

  /// "Responder" no hover da mensagem: ela vai citada no composer.
  final ValueChanged<ChatBlock>? onReply;

  final ValueChanged<String> onToggleStep;
  final ValueChanged<String> onCycleGroup;

  /// Clicar na citação: leva até a linha citada, pela `messageKey`.
  final ValueChanged<String> onQuote;
  final ValueChanged<String>? onLink;
}

TextStyle _mono(EgeonColors c, {double size = 12, Color? color}) =>
    EgeonType.monoMeta.copyWith(
      fontSize: size,
      height: size >= 13 ? 20 / 13 : 18 / 12,
      // Dentro do balão `carbon` o `textMuted` some: a meta sobe um degrau.
      color: color ?? c.textSecondary,
      decoration: TextDecoration.none,
    );

String _clock(DateTime at) {
  final local = at.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

/// Uma linha da thread, pelo tipo: a mensagem do usuário numa bolha, a do
/// agente corrida (nome, "hora · custo" e as peças: texto, passos, código,
/// diff), a citação entre agentes numa linha.
class ChatBlockView extends StatelessWidget {
  const ChatBlockView({
    required this.block,
    required this.actions,
    this.mentions = const {},
    this.groupTail = true,
    this.footer,
    super.key,
  });

  /// Fecha o balão embaixo desta linha, ainda dentro dele: o "esperando você"
  /// na última fala do agente.
  final Widget? footer;

  final ChatBlock block;
  final ChatRowActions actions;

  /// Os ids dos agentes da conversa: ficam na cor deles no texto.
  final Set<String> mentions;

  /// Passo de capa aberta: é o último, o que fecha a caixa cinza do grupo.
  final bool groupTail;

  @override
  Widget build(BuildContext context) {
    final row = _row(context);
    // A resposta de um agente é um balão, como num grupo de mensageiro: toda
    // linha dela (e a troca com outro agente que ela acolhe) é uma fatia.
    final inBubble = switch (block) {
      PromptBlock(:final depth) || ExchangeBlock(:final depth) => depth > 0,
      _ => true,
    };
    if (!inBubble) return row;
    final who = speakerOf(block);
    final c = context.eg;
    final color = who == null ? c.textMuted : ChatPalette.of(c, who);
    final slice = BubbleSlice(
      first: block.first,
      last: block.last && this.footer == null,
      continued: block.bubble > 0,
      who: who?.id,
      color: color,
      child: row,
    );
    final footer = this.footer;
    if (footer == null) return slice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        slice,
        BubbleSlice(
          first: false,
          last: true,
          continued: block.bubble > 0,
          who: who?.id,
          color: color,
          child: MessageFrame(first: false, child: footer),
        ),
      ],
    );
  }

  Widget _row(BuildContext context) {
    return switch (block) {
      PromptBlock() => _prompt(context, block as PromptBlock),
      HeaderBlock() => _header(context, block as HeaderBlock),
      ProseBlock(:final blocks) => _piece(
        MdColumn(blocks: blocks, onLink: actions.onLink, mentions: mentions),
      ),
      CodeBlock(:final code, :final lines) => _piece(
        CodeBox(code: code, lines: lines),
      ),
      StepBlock() => _inGroup(
        context,
        StepTile(block: block as StepBlock, onToggle: actions.onToggleStep),
      ),
      GroupBlock() => _piece(
        GroupCover(block: block as GroupBlock, onCycle: actions.onCycleGroup),
      ),
      // A edição aberta dentro da capa: o título fecha, o diff vem embaixo.
      DiffBlock(depth: > 0) => _inGroup(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StepTitle(
              text: (block as DiffBlock).file,
              open: true,
              onTap: () => actions.onToggleStep(block.id),
            ),
            const SizedBox(height: 4),
            DiffBox(block: block as DiffBlock),
            const SizedBox(height: 4),
          ],
        ),
      ),
      DiffBlock() => _piece(DiffBox(block: block as DiffBlock)),
      // Dentro da bolha de quem acionou, a troca anda no trilho dos passos.
      ExchangeBlock(depth: > 0) => _inGroup(
        context,
        ExchangeLine(
          block: block as ExchangeBlock,
          onToggle: actions.onToggleStep,
        ),
      ),
      ExchangeBlock() => _piece(
        ExchangeLine(
          block: block as ExchangeBlock,
          onToggle: actions.onToggleStep,
        ),
      ),
      StatusBlock(:final live) => _piece(StatusLine(live: live)),
      TypingBlock(:final from) => _piece(
        StatusLine(live: const LiveWorking(), name: from),
      ),
    };
  }

  /// Quem fala na linha: é o avatar da primeira fatia do balão.
  /// Quem fala na linha; `null` é você.
  static ChatWho? speakerOf(ChatBlock block) => switch (block) {
    HeaderBlock(:final from) ||
    ProseBlock(:final from) ||
    CodeBlock(:final from) ||
    StepBlock(:final from) ||
    GroupBlock(:final from) ||
    DiffBlock(:final from) ||
    ExchangeBlock(:final from) ||
    StatusBlock(:final from) ||
    TypingBlock(:final from) => from,
    PromptBlock() => null,
  };

  /// Uma peça da resposta, colada ao cabeçalho com 8 e às outras com 10; o
  /// passo de uma capa entra um degrau.
  Widget _piece(Widget child) => MessageFrame(
    first: block.first,
    top: _afterHeader ? 8 : null,
    child: Padding(
      padding: EdgeInsets.only(left: block.depth * 18.0),
      child: child,
    ),
  );

  bool get _afterHeader => false;

  /// Um passo da capa aberta, como no Claude desktop: sem caixa, num trilho
  /// fino à esquerda que desce da capa até o último passo.
  Widget _inGroup(BuildContext context, Widget child) => MessageFrame(
    first: false,
    top: 0,
    child: Padding(
      padding: const EdgeInsets.only(left: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: context.eg.line)),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 2, 0, groupTail ? 6 : 2),
          child: child,
        ),
      ),
    ),
  );

  Widget _prompt(BuildContext context, PromptBlock b) {
    final c = context.eg;
    if (b.fromText != null) return _relay(context, b);
    final mention = b.mention ? '@${b.to.id} ' : '';
    // A sua mensagem no azul do Telegram ([EgeonColors.outgoing]); a dos
    // agentes fica no `carbon`: de relance se sabe de quem é cada balão.
    const blue = EgeonColors.outgoing;
    return MessageFrame(
      first: block.first,
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Opacity(
            opacity: b.pending ? 0.6 : 1,
            child: BubbleTail(
              show: true,
              right: true,
              color: blue,
              child: BubbleCorner.wrap(
                context,
                blue,
                true,
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: blue,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(12),
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(12),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (b.quote != null)
                          QuoteView(
                            quote: b.quote!,
                            onTap: () => actions.onQuote(b.quote!.targetKey),
                          ),
                        if (b.imagesLabel case final label?)
                          _ImagesChip(
                            label,
                            below: mention.isNotEmpty || b.text.isNotEmpty,
                          ),
                        if (mention.isNotEmpty || b.text.isNotEmpty)
                          Text.rich(
                            TextSpan(
                              children: [
                                if (mention.isNotEmpty)
                                  TextSpan(
                                    text: mention,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                TextSpan(text: b.text),
                              ],
                            ),
                            style: mdBase(c).copyWith(color: c.onPrimary),
                          ),
                        if (block.last)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'você · ${_clock(b.at)}',
                              textAlign: TextAlign.end,
                              style: _mono(
                                c,
                                color: c.onPrimary.withValues(alpha: 0.72),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// O prompt de um agente para outro: "maestro → revisor  texto  hora".
  /// A mensagem de um agente para outro: uma linha — quem, para quem, o começo
  /// do texto e a hora. O clique abre o texto inteiro embaixo.
  Widget _relay(BuildContext context, PromptBlock b) {
    final c = context.eg;
    final line = Pressable(
      onPressed: () => actions.onToggleStep(b.id),
      semanticLabel: 'Mensagem de ${b.fromText} para ${b.to.id}',
      builder: (context, s) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AgentPair(
                from: b.fromText!,
                fromColor: ChatPalette.ofId(c, b.fromText!),
                to: b.to.id,
                toColor: ChatPalette.of(c, b.to),
              ),
              _gap,
              Flexible(
                child: Text(
                  b.summary.split('\n').first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.small.copyWith(
                    color: s.hovered ? c.textPrimary : c.textSecondary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              _gap,
              _Chevron(open: b.open, hovered: s.hovered),
              _gap,
              Text(_clock(b.at), style: _mono(c)),
            ],
          ),
          if (b.open)
            Padding(
              key: const ValueKey('relay-body'),
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (b.imagesLabel case final label?)
                    _ImagesChip(label, below: b.text.isNotEmpty),
                  if (b.text.isNotEmpty)
                    Text(
                      b.text,
                      style: EgeonType.small.copyWith(
                        color: c.textSecondary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    // Dentro da bolha de quem acionou, no trilho dos passos.
    if (b.depth > 0) return _inGroup(context, line);
    return MessageFrame(first: block.first, child: line);
  }

  Widget _header(BuildContext context, HeaderBlock b) {
    final c = context.eg;
    final time = b.at == null ? 'agora' : _clock(b.at!);
    final meta = b.cost == null ? time : '$time · ${b.cost!.text}';
    return MessageFrame(
      first: block.first,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                b.from.id,
                style: EgeonType.label.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ChatPalette.of(c, b.from),
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(width: 10),
              // A v3 põe a hora e o custo colados ao nome, sempre à vista; o
              // modelo da resposta entra aqui quando o bloco o trouxer.
              Flexible(
                child: Text(
                  meta,
                  key: const ValueKey('message-meta'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _mono(c),
                ),
              ),
            ],
          ),
          if (b.quote != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: QuoteView(
                quote: b.quote!,
                onTap: () => actions.onQuote(b.quote!.targetKey),
              ),
            ),
        ],
      ),
    );
  }
}

/// As imagens anexadas a uma mensagem, numa pastilha: o chat não as mostra.
class _ImagesChip extends StatelessWidget {
  const _ImagesChip(this.label, {required this.below});

  final String label;

  /// Há texto embaixo dela.
  final bool below;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: below ? EgeonSpace.s2 : 0),
    child: Align(
      alignment: Alignment.centerLeft,
      child: InfoPill(label, icon: EgIcons.paperclip),
    ),
  );
}

/// A mensagem que uma resposta cita, como no mensageiro: um tom abaixo do
/// balão (`graphite`, hover `obsidian`), o fio à esquerda na cor de quem é
/// citado, raio 8, 8 × 12, na largura toda do balão; o autor em 12 e o texto
/// em uma linha.
/// Clicar leva até ela.
class QuoteView extends StatelessWidget {
  const QuoteView({required this.quote, required this.onTap, super.key});

  final ChatQuote quote;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final author = quote.authorId;
    final tone = author == null ? c.textSecondary : ChatPalette.ofId(c, author);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Pressable(
        onPressed: onTap,
        semanticLabel: 'Ir à mensagem citada',
        builder: (context, s) => ClipRRect(
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          child: DecoratedBox(
            key: const ValueKey('quote-box'),
            decoration: BoxDecoration(
              color: s.hovered || s.pressed ? c.obsidian : c.graphite,
              border: Border(left: BorderSide(color: tone, width: 3)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: EgeonSpace.s3,
                vertical: EgeonSpace.s2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    author ?? 'você',
                    style: EgeonType.label.copyWith(
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w600,
                      color: tone,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  Text(
                    quote.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EgeonType.small.copyWith(
                      height: 18 / 13,
                      color: c.textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// O título de um passo: o que ele fez, em cinza, e a seta quando há o que
/// abrir. O comando sem descrição aparece cru, com o `$` na frente.
String _stepTitle(ChatStep step) =>
    step.glyph == r'$' && step.detail == null ? '\$ ${step.text}' : step.text;

/// A linha clicável de um passo, no tom apagado do Claude desktop: acende ao
/// passar o mouse, e a seta gira quando ele está aberto.
class StepTitle extends StatelessWidget {
  const StepTitle({
    required this.text,
    required this.open,
    this.onTap,
    this.error = false,
    super.key,
  });

  final String text;
  final bool open;
  final bool error;

  /// Sem nada para abrir, é só texto.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    Widget line(bool hovered) => Padding(
      key: const ValueKey('step-title'),
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.small.copyWith(
                color: error
                    ? c.danger
                    : hovered
                    ? c.textPrimary
                    : c.textSecondary,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            AnimatedRotation(
              turns: open ? 0.25 : 0,
              duration: const Duration(milliseconds: 140),
              child: EgIcon(
                EgIcons.chevronRight,
                size: 12,
                color: hovered ? c.textPrimary : c.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return line(false);
    return Pressable(
      onPressed: onTap,
      semanticLabel: text,
      builder: (context, s) => line(s.hovered),
    );
  }
}

/// Um passo da capa aberta: o título e, aberto, o comando e a saída numa caixa
/// discreta; o pensamento abre como texto corrido. Só o título responde ao
/// clique — o resto é para ler e copiar.
class StepTile extends StatelessWidget {
  const StepTile({required this.block, required this.onToggle, super.key});

  final StepBlock block;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final step = block.step;
    final open = block.expanded && step.isExpandable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepTitle(
          text: _stepTitle(step),
          open: open,
          error: step.isError,
          onTap: step.isExpandable ? () => onToggle(block.id) : null,
        ),
        if (open && step.isThinking && step.output != null)
          Padding(
            key: const ValueKey('step-body'),
            padding: const EdgeInsets.only(top: 2, bottom: 6),
            child: Text(
              step.output!,
              style: EgeonType.small.copyWith(
                color: c.textSecondary,
                decoration: TextDecoration.none,
              ),
            ),
          )
        else if (open)
          Padding(
            key: const ValueKey('step-body'),
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                // Um tom abaixo do balão, como tudo que mora dentro dele.
                color: c.graphite,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (step.detail != null)
                      Text(
                        step.detail!,
                        style: _mono(c, color: c.textSecondary),
                      ),
                    if (step.output != null)
                      Padding(
                        padding: EdgeInsets.only(
                          top: step.detail != null ? 8 : 0,
                        ),
                        child: Text(step.output!, style: _mono(c)),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A capa de um trecho de passos, como no Claude desktop: uma linha cinza que
/// resume o que o agente fez ("Pensou e executou 3 comandos ›"). Clicar avança
/// o nível.
class GroupCover extends StatelessWidget {
  const GroupCover({required this.block, required this.onCycle, super.key});

  final GroupBlock block;
  final ValueChanged<String> onCycle;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final open = block.level != GroupLevel.summary;
    final text = block.summary.isNotEmpty
        ? block.summary
        : '${block.count} ${block.count == 1 ? 'passo' : 'passos'}';
    return Pressable(
      onPressed: () => onCycle(block.id),
      semanticLabel: text,
      builder: (context, s) {
        final color = s.hovered ? c.textPrimary : c.textSecondary;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  text,
                  key: const ValueKey('group-summary'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.body.copyWith(
                    color: color,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: open ? 0.25 : 0,
                duration: const Duration(milliseconds: 140),
                child: EgIcon(EgIcons.chevronRight, size: 14, color: color),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// "front para back": os dois nomes na cor de cada um, ligados por uma
/// palavra em vez de seta.
class AgentPair extends StatelessWidget {
  const AgentPair({
    required this.from,
    required this.fromColor,
    required this.to,
    required this.toColor,
    super.key,
  });

  final String from;
  final Color fromColor;
  final String to;
  final Color toColor;

  @override
  Widget build(BuildContext context) {
    TextStyle name(Color color) =>
        TextStyle(color: color, fontWeight: FontWeight.w600);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: from, style: name(fromColor)),
          TextSpan(
            text: ' para ',
            style: TextStyle(color: context.eg.textSecondary),
          ),
          TextSpan(text: to, style: name(toColor)),
        ],
      ),
      style: EgeonType.small.copyWith(decoration: TextDecoration.none),
    );
  }
}

/// O vão entre as peças de uma linha entre agentes: nomes, texto, seta e hora.
const _gap = SizedBox(width: 8);

class _Chevron extends StatelessWidget {
  const _Chevron({required this.open, required this.hovered});

  final bool open;
  final bool hovered;

  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: open ? 0.25 : 0,
    duration: const Duration(milliseconds: 140),
    child: EgIcon(
      EgIcons.chevronRight,
      size: 12,
      color: hovered ? context.eg.textPrimary : context.eg.textSecondary,
    ),
  );
}

/// O turno de um agente que trabalhava para outro, numa linha: "rev → claude-2
/// · Achei dois problemas ›". Ao vivo, o spinner e o que ele faz agora; o
/// clique abre a resposta inteira embaixo.
class ExchangeLine extends StatelessWidget {
  const ExchangeLine({required this.block, required this.onToggle, super.key});

  final ExchangeBlock block;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final live = block.live;
    return Pressable(
      onPressed: () => onToggle(block.id),
      semanticLabel: '${block.from.id} trabalhando para ${block.to}',
      builder: (context, s) => Row(
        key: const ValueKey('exchange-line'),
        children: [
          if (live != null) ...[const Spinner(size: 12), _gap],
          AgentPair(
            from: block.from.id,
            fromColor: ChatPalette.of(c, block.from),
            to: block.to,
            toColor: ChatPalette.ofId(c, block.to),
          ),
          _gap,
          Flexible(
            child: Text(
              live?.label ?? block.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.small.copyWith(
                color: s.hovered ? c.textPrimary : c.textSecondary,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          _gap,
          _Chevron(open: block.open, hovered: s.hovered),
        ],
      ),
    );
  }
}

/// Um diff (`DiffView` do DS): o arquivo com `+n −n`, lado a lado, com número
/// de linha e o fundo `diff-*`.
class DiffBox extends StatelessWidget {
  const DiffBox({required this.block, super.key});

  final DiffBlock block;

  @override
  Widget build(BuildContext context) {
    final parsed = diffRowsOf(block.lines);
    return DiffView(
      filename: block.file,
      rows: parsed.rows,
      added: parsed.added,
      removed: parsed.removed,
    );
  }
}

/// A linha de status da resposta ao vivo: o spinner e o que o agente faz agora;
/// o ponto laranja que pulsa, e sem spinner, quando é ele quem espera por você.
class StatusLine extends StatelessWidget {
  const StatusLine({required this.live, this.name, super.key});

  final ChatLive live;

  /// Na resposta de "digitando" o agente ainda não tem cabeçalho.
  final ChatWho? name;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final asking = live is LiveAsking;
    final line = Row(
      children: [
        if (asking)
          const StatusDot(Status.attention, animated: true)
        else
          const Spinner(size: 12),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            live.label,
            key: const ValueKey('chat-status'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.small.copyWith(
              color: asking ? c.attention : c.textSecondary,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ],
    );
    if (name == null) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          name!.id,
          style: EgeonType.label.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: ChatPalette.of(c, name!),
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 6),
        line,
      ],
    );
  }
}
