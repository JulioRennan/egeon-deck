import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/diff_view.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';
import 'chat_file_links.dart';
import 'chat_meta.dart';
import 'chat_palette.dart';
import 'chat_people.dart';
import 'conversation_view.dart';
import 'diff_rows.dart';
import '../../../../commons/widgets/web_surface.dart';
import '../../../../core/domain/repository/web_previews.dart';
import 'md_text.dart';
import 'message_frame.dart';
import 'message_images.dart';
import 'message_quote_chips.dart';
import 'skill_chat_lines.dart';
import 'status_line.dart';
import 'step_rail.dart';

/// O tamanho das duas bolhas de pedido (a sua e a de outro agente).
const _bubbleMaxWidth = 520.0;
const _bubblePadding = EdgeInsets.symmetric(horizontal: 14, vertical: 8);

/// A mensagem que ainda não chegou ao agente.
const _pendingOpacity = 0.6;

/// O que uma linha da thread pede à tela que a hospeda.
class ChatRowActions {
  const ChatRowActions({
    required this.onToggleStep,
    required this.onCycleGroup,
    required this.onQuote,
    this.onLink,
    this.onPreview,
    this.onReply,
    this.onSendNow,
  });

  /// ⌥-clique num link local: a prévia web ao lado, com quem o escreveu.
  final void Function(String url, String? from)? onPreview;

  /// "Responder" no hover da mensagem: ela vai citada no composer.
  final ValueChanged<ChatBlock>? onReply;

  /// "Enviar agora" na mensagem que espera o agente, pela `messageKey`.
  final ValueChanged<String>? onSendNow;

  final ValueChanged<String> onToggleStep;
  final ValueChanged<String> onCycleGroup;

  /// Clicar na citação: leva até a linha citada, pela `messageKey`.
  final ValueChanged<String> onQuote;
  final ValueChanged<String>? onLink;
}

/// Uma linha da thread, pelo tipo: a mensagem do usuário numa bolha, a do
/// agente corrida (nome, "hora · custo" e as peças: texto, passos, código,
/// diff), a conversa entre agentes recolhida numa linha.
class ChatBlockView extends StatelessWidget {
  const ChatBlockView({
    required this.block,
    required this.actions,
    this.mentions = const {},
    this.groupTail = true,
    this.footer,
    this.width,
    super.key,
  });

  /// A largura do balão desta linha; nula, a maior.
  final double? width;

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
    // linha dela (e a conversa com outros agentes que ela acolhe) é uma fatia.
    if (block is PromptBlock ||
        block is AnswerBlock ||
        block is SkillsNoteBlock) {
      return row;
    }
    // A conversa entre agentes solta fica fora de balão: é um evento da
    // bancada, não a fala de um deles.
    final loose = switch (block) {
      ConversationBlock(:final ownBubble) => ownBubble,
      _ => false,
    };
    if (loose && this.footer == null) return row;
    final who = speakerOf(block);
    final c = context.eg;
    final color = who == null ? c.textMuted : ChatPalette.of(context, who);
    final slice = loose
        ? row
        : BubbleSlice(
            first: block.first,
            last: block.last && this.footer == null,
            continued: block.bubble > 0,
            who: who?.id,
            width: width,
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
          first: loose,
          last: true,
          continued: loose || block.bubble > 0,
          who: who?.id,
          width: width,
          color: color,
          child: MessageFrame(first: false, child: footer),
        ),
      ],
    );
  }

  Widget _row(BuildContext context) {
    return switch (block) {
      PromptBlock() => _prompt(context, block as PromptBlock),
      AnswerBlock() => _answer(context, block as AnswerBlock),
      HeaderBlock() => _header(context, block as HeaderBlock),
      ProseBlock(:final blocks, :final from) => _piece(
        MdColumn(
          blocks: blocks,
          onLink: (url) => switch (actions.onPreview) {
            // Sem página nativa (Windows, Linux), o navegador mesmo.
            final preview?
                when hasWebSurface &&
                    HardwareKeyboard.instance.isAltPressed &&
                    isLocalUrl(url) =>
              preview(url, from.id),
            _ => actions.onLink?.call(url),
          },
          plain: mentionPainter(context, mentions),
        ),
      ),
      CodeBlock(:final code, :final lines) => _piece(
        _boxed(
          CodeBox(
            code: code,
            spans: lines == null ? null : codeTokenSpans(lines, context.eg),
          ),
        ),
      ),
      StepBlock() => _inGroup(
        context,
        StepTile(block: block as StepBlock, onToggle: actions.onToggleStep),
      ),
      GroupBlock(:final files) => _piece(switch (files.isEmpty
          ? null
          : ChatFileLinks.maybeOf(context)?.turn(files)) {
        null => GroupCover(
          block: block as GroupBlock,
          onCycle: actions.onCycleGroup,
        ),
        final chips => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            GroupCover(
              block: block as GroupBlock,
              onCycle: actions.onCycleGroup,
            ),
            chips,
          ],
        ),
      }),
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
      DiffBlock() => _piece(_boxed(DiffBox(block: block as DiffBlock))),
      // Fora do trilho dos passos: a conversa tem o dela, quando aberta.
      ConversationBlock(:final ownBubble) => MessageFrame(
        first: block.first,
        child: Padding(
          padding: EdgeInsets.only(
            left: ownBubble ? MessageFrame.avatar + MessageFrame.avatarGap : 0,
          ),
          child: ConversationView(
            block: block as ConversationBlock,
            onToggle: actions.onToggleStep,
            mentions: mentions,
          ),
        ),
      ),
      StatusBlock(:final live) => _piece(
        StatusLine(live: live, mentions: mentions),
      ),
      TypingBlock(:final from) => _piece(
        StatusLine(live: const LiveWorking(), name: from, mentions: mentions),
      ),
      SkillUseBlock() => _piece(SkillUseLine(block: block as SkillUseBlock)),
      // Fora de qualquer balão: é um aviso da conversa, não fala de alguém.
      SkillsNoteBlock() => SkillsNoteLine(block: block as SkillsNoteBlock),
      // Não chegam aqui ([deskBlocks]).
      PreviewBlock() || UnknownBlock() => const SizedBox.shrink(),
    };
  }

  /// Quem fala na linha: é o avatar da primeira fatia do balão. `null` é
  /// você.
  static ChatWho? speakerOf(ChatBlock block) => switch (block) {
    HeaderBlock(:final from) ||
    ProseBlock(:final from) ||
    CodeBlock(:final from) ||
    StepBlock(:final from) ||
    GroupBlock(:final from) ||
    DiffBlock(:final from) ||
    ConversationBlock(:final from) ||
    StatusBlock(:final from) ||
    SkillUseBlock(:final from) ||
    TypingBlock(:final from) => from,
    PromptBlock() ||
    AnswerBlock() ||
    SkillsNoteBlock() ||
    PreviewBlock() ||
    UnknownBlock() => null,
  };

  Widget _boxed(Widget child) => Padding(
    padding: EdgeInsets.only(
      top: MessageFrame.boxGap,
      bottom: block.last ? 0 : MessageFrame.boxGap,
    ),
    child: child,
  );

  /// Uma peça da resposta; o passo de uma capa entra um degrau.
  Widget _piece(Widget child) => MessageFrame(
    first: block.first,
    child: Padding(
      padding: EdgeInsets.only(left: block.depth * 18.0),
      child: child,
    ),
  );

  /// Um passo da capa aberta, como no Claude desktop: sem caixa, num trilho
  /// fino à esquerda que desce da capa até o último passo.
  Widget _inGroup(BuildContext context, Widget child) => MessageFrame(
    first: false,
    top: 0,
    child: StepRail(bottom: groupTail ? 6 : 2, child: child),
  );

  /// O pedido de outro agente a este nó (na conversa do card): do lado dele, no
  /// `carbon`, com "mensagem de" e o nome de quem pediu no alto.
  Widget _incoming(BuildContext context, PromptBlock b, String who) {
    final c = context.eg;
    return MessageFrame(
      first: block.first,
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _bubbleMaxWidth),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.carbon,
              borderRadius: BorderRadius.circular(EgeonRadius.lg),
            ),
            child: Padding(
              padding: _bubblePadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '[ED] mensagem de ', style: metaMono(c)),
                        TextSpan(
                          text: who,
                          style: speakerStyle(ChatPalette.ofId(context, who)),
                        ),
                      ],
                    ),
                  ),
                  if (b.quotes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: EgeonSpace.s1),
                      child: MessageQuoteChips(
                        quotes: b.quotes,
                        color: c.textPrimary,
                        veil: c.steel,
                      ),
                    ),
                  if (b.text.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: EgeonSpace.s1),
                      child: Text(
                        b.text,
                        style: mdBase(c).copyWith(color: c.textPrimary),
                      ),
                    ),
                  if (block.last)
                    Padding(
                      padding: const EdgeInsets.only(top: EgeonSpace.s1),
                      child: Text(
                        '$who · ${clockOf(b.at)}',
                        textAlign: TextAlign.end,
                        style: metaMono(c),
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

  Widget _prompt(BuildContext context, PromptBlock b) {
    final from = b.fromName;
    if (from != null) return _incoming(context, b, from);
    final c = context.eg;
    final mention = b.mention ? '@${ChatPeople.nameOf(context, b.to.id)} ' : '';
    return _outgoing(
      context,
      at: b.at,
      pending: b.pending,
      hug: b.quote == null && b.quotes.isEmpty && b.imageCount == 0,
      onSendNow: switch (actions.onSendNow) {
        final send? when b.held => () => send(b.messageKey),
        _ => null,
      },
      children: [
        if (b.quote != null)
          QuoteView(
            quote: b.quote!,
            onTap: () => actions.onQuote(b.quote!.targetKey),
          ),
        if (b.quotes.isNotEmpty)
          MessageQuoteChips(
            quotes: b.quotes,
            color: c.onPrimary,
            veil: EgeonColors.overlay12,
            below: b.imageCount > 0 || mention.isNotEmpty || b.text.isNotEmpty,
          ),
        if (b.imageCount > 0)
          MessageImages(
            paths: b.imagePaths,
            count: b.imageCount,
            below: mention.isNotEmpty || b.text.isNotEmpty,
          ),
        if (mention.isNotEmpty || b.text.isNotEmpty)
          Text.rich(
            TextSpan(
              children: [
                if (mention.isNotEmpty)
                  TextSpan(
                    text: mention,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                TextSpan(text: b.text),
              ],
            ),
            style: mdBase(c).copyWith(color: c.onPrimary),
          ),
      ],
    );
  }

  /// A sua resposta a uma pergunta: cada pergunta em letra menor e, embaixo,
  /// o que você escolheu.
  Widget _answer(BuildContext context, AnswerBlock b) {
    final c = context.eg;
    final base = mdBase(c).copyWith(color: c.onPrimary);
    final muted = base.copyWith(
      fontSize: (base.fontSize ?? 14) - 1.5,
      color: c.onPrimary.withValues(alpha: 0.72),
    );
    return _outgoing(
      context,
      at: b.at,
      children: [
        for (final (index, item) in b.items.indexed)
          Padding(
            key: ValueKey('answer-item-$index'),
            padding: EdgeInsets.only(top: index == 0 ? 0 : 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.header == null
                      ? item.question
                      : '${item.header} · ${item.question}',
                  style: muted,
                ),
                const SizedBox(height: 2),
                Text(
                  item.answer ??
                      (b.refused ? 'Recusei responder' : 'Sem resposta'),
                  style: item.answer == null
                      ? base.copyWith(fontStyle: FontStyle.italic)
                      : base.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// O balão seu, à direita: o azul do Telegram ([EgeonColors.outgoing]); o dos
  /// agentes fica no `carbon`, e de relance se sabe de quem é cada um.
  Widget _outgoing(
    BuildContext context, {
    required DateTime at,
    required List<Widget> children,
    bool pending = false,
    bool hug = false,
    VoidCallback? onSendNow,
  }) {
    final c = context.eg;
    const blue = EgeonColors.outgoing;
    final clock = block.last
        ? Text(
            clockOf(at),
            textAlign: TextAlign.end,
            style: clockStyle(c, color: c.onPrimary.withValues(alpha: 0.72)),
          )
        : null;
    return MessageFrame(
      first: block.first,
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _bubbleMaxWidth),
          child: Opacity(
            // Com o botão, só o texto apaga: ele é o que se clica ali.
            opacity: pending && onSendNow == null ? _pendingOpacity : 1,
            child: BubbleTail(
              show: true,
              right: true,
              color: blue,
              child: BubbleCorner.wrap(
                context,
                blue,
                true,
                DecoratedBox(
                  decoration: const BoxDecoration(
                    color: blue,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(MessageFrame.corner),
                      bottomLeft: Radius.circular(MessageFrame.corner),
                      bottomRight: Radius.circular(MessageFrame.corner),
                    ),
                  ),
                  child: Padding(
                    padding: _bubblePadding,
                    child: onSendNow != null
                        ? _held(children, clock, onSendNow, hug: hug)
                        : hug
                        // A hora na linha do texto quando cabe; senão, embaixo
                        // dele, à direita.
                        ? Wrap(
                            alignment: WrapAlignment.end,
                            crossAxisAlignment: WrapCrossAlignment.end,
                            spacing: EgeonSpace.s3,
                            children: [...children, ?clock],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [...children, ?clock],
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

  /// A mensagem que espera o agente: o texto apagado e, embaixo dele, o botão.
  /// Só com texto ([hug]) o balão é do tamanho dele; citação e imagem não se
  /// medem assim, e ficam na largura toda.
  Widget _held(
    List<Widget> children,
    Widget? clock,
    VoidCallback onSendNow, {
    required bool hug,
  }) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final child in children)
          Opacity(opacity: _pendingOpacity, child: child),
        const SizedBox(height: EgeonSpace.s2),
        Row(
          spacing: EgeonSpace.s3,
          children: [
            _SendNowButton(onPressed: onSendNow),
            Expanded(child: clock ?? const SizedBox.shrink()),
          ],
        ),
      ],
    );
    return hug ? IntrinsicWidth(child: body) : body;
  }

  Widget _header(BuildContext context, HeaderBlock b) {
    final c = context.eg;
    // A função dele ou, na entrega a outro agente, para quem é. A hora fecha o
    // balão embaixo ([MessageClose]).
    final meta = b.to != null
        ? 'para ${ChatPeople.nameOf(context, b.to!)}'
        : ChatPeople.of(context, b.from.id)?.description ?? '';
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
                ChatPeople.nameOf(context, b.from.id),
                style: speakerStyle(ChatPalette.of(context, b.from)),
              ),
              const SizedBox(width: EgeonSpace.s2),
              Flexible(
                child: Text(
                  meta,
                  key: const ValueKey('message-meta'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.caption.copyWith(
                    letterSpacing: 0,
                    fontWeight: FontWeight.w400,
                    color: c.textSecondary,
                    decoration: TextDecoration.none,
                  ),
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

/// O pé do balão de um agente: como ele parou (quando espera você), à
/// esquerda, e a hora, à direita; o custo fica na dica da hora.
class MessageClose extends StatelessWidget {
  const MessageClose({this.mark, this.at, this.cost, super.key});

  final Widget? mark;
  final DateTime? at;
  final String? cost;

  @override
  Widget build(BuildContext context) {
    final at = this.at;
    final cost = this.cost;
    final clock = at == null
        ? null
        : Text(
            clockOf(at),
            key: const ValueKey('message-time'),
            style: clockStyle(context.eg),
          );
    return Row(
      spacing: EgeonSpace.s5,
      children: [
        Expanded(child: mark ?? const SizedBox.shrink()),
        if (clock != null)
          cost == null ? clock : Tooltip(message: cost, child: clock),
      ],
    );
  }
}

/// O botão da sua mensagem que espera o agente acabar o turno.
class _SendNowButton extends StatelessWidget {
  const _SendNowButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = context.eg.onPrimary;
    return Tooltip(
      message: 'O agente lê sem esperar o turno acabar',
      child: Pressable(
        key: const ValueKey('message-send-now'),
        semanticLabel: 'Enviar agora',
        onPressed: onPressed,
        builder: (context, state) => Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
          decoration: BoxDecoration(
            color: state.hovered || state.pressed
                ? EgeonColors.overlay18
                : EgeonColors.overlay12,
            borderRadius: BorderRadius.circular(EgeonRadius.sm),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              EgIcon(EgIcons.sendPlane, size: EgIconSize.xs, color: color),
              Text(
                'Enviar agora',
                style: EgeonType.caption.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
    final tone = author == null
        ? c.textSecondary
        : ChatPalette.ofId(context, author);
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
                    author == null
                        ? 'você'
                        : ChatPeople.nameOf(context, author),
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
                size: EgIconSize.xs,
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
    // Dentro de uma capa, os arquivos vêm somados embaixo dela.
    final chip = switch (block.depth == 0 ? step.path : null) {
      final path? => ChatFileLinks.maybeOf(context)?.chip(
        block.from.id,
        path,
        counts: step.glyph == '±'
            ? step.diffCounts ?? (added: 0, removed: 0)
            : null,
      ),
      null => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepTitle(
          text: _stepTitle(step),
          open: open,
          error: step.isError,
          onTap: step.isExpandable ? () => onToggle(block.id) : null,
        ),
        ?chip,
        if (open && step.sendTo != null)
          Padding(
            key: const ValueKey('step-body'),
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: SentMessage(from: block.from.id, step: step),
          )
        else if (open && step.isThinking && step.output != null)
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
                        style: metaMono(c, color: c.textSecondary),
                      ),
                    if (step.output != null)
                      Padding(
                        padding: EdgeInsets.only(
                          top: step.detail != null ? 8 : 0,
                        ),
                        child: Text(step.output!, style: metaMono(c)),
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
          padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s1),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  text,
                  key: const ValueKey('group-summary'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.small.copyWith(
                    height: 18 / 13,
                    color: color,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const SizedBox(width: EgeonSpace.s2),
              AnimatedRotation(
                turns: open ? 0.25 : 0,
                duration: const Duration(milliseconds: 140),
                child: EgIcon(
                  EgIcons.chevronRight,
                  size: EgIconSize.xs,
                  color: color,
                ),
              ),
            ],
          ),
        );
      },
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

/// O `egeon send` aberto: a mensagem como ela chegou ao outro agente, numa
/// bolha mínima com quem para quem e o texto corrido. Só o envio que falhou
/// mostra a saída, que diz por quê.
class SentMessage extends StatelessWidget {
  const SentMessage({required this.from, required this.step, super.key});

  final String from;
  final ChatStep step;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final to = step.sendTo!.split('/').last;
    final text = step.detail?.trim() ?? '';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.graphite,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: EgeonSpace.s3,
          vertical: EgeonSpace.s2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AgentPair(from: from, to: to),
            if (text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: EgeonSpace.s05),
                child: Text(
                  text,
                  style: EgeonType.small.copyWith(
                    color: c.textSecondary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            if (step.isError && step.output != null)
              Padding(
                padding: const EdgeInsets.only(top: EgeonSpace.s1),
                child: Text(
                  step.output!,
                  style: EgeonType.small.copyWith(
                    color: c.danger,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
