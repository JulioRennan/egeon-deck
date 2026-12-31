import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';
import '../../domain/entities/chat_participant.dart';
import '../../domain/entities/chat_room.dart';
import 'chat_activity_bubble.dart';
import 'bubble_width.dart';
import 'chat_block_view.dart';
import 'chat_face.dart';
import 'chat_scroll.dart';
import 'message_frame.dart';

/// A lista de linhas da thread, só o que está na tela. Fica no fim enquanto
/// você está no fim; ao subir para ler, não mexe; [ChatThreadViewState.jumpToEnd]
/// (cada mensagem sua) leva ao fim de onde quer que esteja; chegar ao começo
/// pede mais histórico. Subiu para ler, a setinha no canto leva de volta ao fim; clicar
/// numa linha leva à mensagem que ela cita, acesa um instante.
class ChatThreadView extends StatefulWidget {
  const ChatThreadView({
    required this.blocks,
    required this.actions,
    required this.onTop,
    this.bottomInset = 0,
    this.mentions = const {},
    this.busy = const [],
    super.key,
  });

  final List<ChatBlock> blocks;

  /// Os agentes ocupados: cada um ganha o indicador no fim, depois da última
  /// linha, onde viria a resposta.
  final List<ChatParticipantInfo> busy;

  /// Os ids dos agentes da conversa, para pintar a menção no texto.
  final Set<String> mentions;
  final ChatRowActions actions;

  /// O espaço embaixo da última mensagem, para o composer flutuante não a cobrir.
  final double bottomInset;

  /// O começo da lista foi alcançado: a janela de histórico pode crescer. Se
  /// o pedido falhar, a lista pode pedir de novo.
  final Future<void> Function() onTop;

  @override
  State<ChatThreadView> createState() => ChatThreadViewState();
}

class ChatThreadViewState extends State<ChatThreadView> {
  final scroll = ChatScroll();
  final _keys = <String, GlobalKey>{};
  var _builds = 0;

  /// Quantas vezes a lista foi montada: o composer crescer não a remonta.
  int get builds => _builds;

  GlobalKey _key(String id) => _keys.putIfAbsent(id, GlobalKey.new);

  /// A setinha "ir ao fim": aparece quando você subiu para ler. Fora do
  /// estado da lista, para rolar não a remontar.
  final _away = ValueNotifier(false);

  /// A mensagem sob o ponteiro: a hora e o custo aparecem só nela.

  /// A mensagem acesa depois de chegar nela por uma citação.
  final _flash = ValueNotifier<String?>(null);
  Timer? _flashTimer;

  void _updateArrow() =>
      _away.value = widget.blocks.isNotEmpty && !scroll.isAtBottom;

  @override
  void initState() {
    super.initState();
    scroll.controller.addListener(_onScroll);
    scroll.controller.addListener(_updateArrow);
  }

  @override
  void didUpdateWidget(ChatThreadView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = !identical(widget.blocks, oldWidget.blocks);
    if (widget.blocks.length != oldWidget.blocks.length) _loadingMore = false;
    // No fim a lista invertida já fica no fim sozinha. No meio, lendo: o que
    // cresce embaixo empurraria a leitura para cima, e a primeira linha visível
    // volta para onde estava.
    if (changed && !scroll.isAtBottom) _holdAnchor(oldWidget.blocks);
    // Linhas que saíram não precisam mais de chave.
    final ids = {for (final b in widget.blocks) b.id};
    _keys.removeWhere((id, _) => !ids.contains(id));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateArrow();
    });
  }

  /// Uma mensagem sua: a lista desce até o fim, de onde quer que esteja.
  void jumpToEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) scroll.scrollToBottom();
  });

  /// O topo de uma linha, em relação ao topo da área visível; `null` se ela não
  /// está montada.
  double? _topOf(String id) {
    final box = _keys[id]?.currentContext?.findRenderObject() as RenderBox?;
    final viewport = scroll.controller.hasClients
        ? scroll.controller.position.context.storageContext.findRenderObject()
              as RenderBox?
        : null;
    if (box == null || !box.attached || viewport == null) return null;
    return box.localToGlobal(Offset.zero, ancestor: viewport).dy;
  }

  /// Guarda a primeira linha visível (id e deslocamento) e a devolve ao mesmo
  /// ponto depois da atualização: carregar histórico por cima não pode tirar
  /// do lugar quem está lendo.
  void _holdAnchor(List<ChatBlock> before) {
    String? anchor;
    double? offset;
    for (final block in before) {
      final top = _topOf(block.id);
      // O tamanho vem do render object do quadro anterior: o `size` do elemento
      // não pode ser lido enquanto se constrói.
      final box = _keys[block.id]?.currentContext?.findRenderObject();
      final height = box is RenderBox && box.hasSize ? box.size.height : 0.0;
      if (top != null && top + height > 0) {
        anchor = block.id;
        offset = top;
        break;
      }
    }
    if (anchor == null || offset == null) return;
    final id = anchor;
    final wanted = offset;
    var rounds = 0;
    void restore() {
      if (!mounted || !scroll.controller.hasClients) return;
      final position = scroll.controller.position;
      final top = _topOf(id);
      // A linha saiu ou não está montada: não há medida, fica onde está.
      if (top == null) return;
      // Invertida, rolar para trás (mais deslocamento) desce o conteúdo.
      final target = (position.pixels + (wanted - top)).clamp(
        0.0,
        position.maxScrollExtent,
      );
      final moved = (target - position.pixels).abs() > 0.5;
      if (moved) scroll.controller.jumpTo(target);
      if (moved && ++rounds < 3) {
        WidgetsBinding.instance.addPostFrameCallback((_) => restore());
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => restore());
  }

  /// Já pediu mais histórico e a lista ainda não cresceu.
  var _loadingMore = false;

  /// Perto do topo (a menos de 300 pt), sem descida animada e sem carga em
  /// curso: pede mais histórico uma vez só.
  void _onScroll() {
    if (!scroll.nearTop(300) || scroll.scrollingToBottom || _loadingMore) {
      return;
    }
    if (widget.blocks.isEmpty) return;
    _loadingMore = true;
    // Falhou: libera o próximo pedido em vez de esperar a lista mudar.
    widget.onTop().catchError((Object _) {
      if (mounted) _loadingMore = false;
    });
  }

  /// Leva até a linha de [messageKey] (o alvo de uma citação) e a acende um
  /// instante. A linha pode não estar montada (longe, fora da tela): salta
  /// pela altura média e afina nos quadros seguintes, até ela aparecer.
  void revealMessage(String messageKey) {
    var at = widget.blocks.indexWhere((b) => b.messageKey == messageKey);
    // Dentro de uma conversa entre agentes: acende só a linha dela, não o
    // balão inteiro que a acolhe.
    final inside = at < 0;
    if (inside) {
      at = widget.blocks.indexWhere(
        (b) => b is ConversationBlock && b.keys.contains(messageKey),
      );
    }
    if (at < 0) return;
    final id = widget.blocks[at].id;
    _flashTimer?.cancel();
    _flash.value = inside ? id : messageKey;
    _flashTimer = Timer(const Duration(milliseconds: 900), () {
      _flash.value = null;
    });
    var rounds = 0;
    void seek() {
      if (!mounted || !scroll.controller.hasClients) return;
      final context = _keys[id]?.currentContext;
      if (context != null) {
        unawaited(
          Scrollable.ensureVisible(
            context,
            duration: const Duration(milliseconds: 250),
            alignment: 0.1,
          ),
        );
        return;
      }
      final position = scroll.controller.position;
      final average =
          (position.maxScrollExtent + position.viewportDimension) /
          widget.blocks.length.clamp(1, 1 << 30);
      // Invertida: a distância conta do fim.
      scroll.controller.jumpTo(
        ((widget.blocks.length - 1 - at) * average).clamp(
          0.0,
          position.maxScrollExtent,
        ),
      );
      if (++rounds < 5) {
        WidgetsBinding.instance.addPostFrameCallback((_) => seek());
      }
    }

    seek();
  }

  /// O clique numa linha: o prompt leva ao que ele cita; a resposta, ao
  /// prompt que ela responde, como no WhatsApp.
  /// O balão sob o mouse: a setinha ⌄ fica na primeira linha dele, por mais
  /// que o mouse esteja numa linha de baixo.
  final _hoveredBubble = ValueNotifier<String?>(null);

  static String _bubbleOf(ChatBlock b) => '${b.messageKey}#${b.bubble}';

  bool _startsBubble(int index) =>
      index == 0 ||
      _bubbleOf(widget.blocks[index - 1]) != _bubbleOf(widget.blocks[index]);

  double? _widthAt(BuildContext context, int index) {
    final blocks = widget.blocks;
    final id = _bubbleOf(blocks[index]);
    var from = index;
    while (from > 0 && _bubbleOf(blocks[from - 1]) == id) {
      from--;
    }
    return bubbleWidth(
      context,
      blocks.skip(from).takeWhile((b) => _bubbleOf(b) == id),
    );
  }

  /// O pé do balão que fecha em [index]: a hora vem do cabeçalho da mesma
  /// mensagem, e só no último balão dela.
  Widget? _closeOf(int index, ChatParticipantInfo? waiting) {
    final blocks = widget.blocks;
    final block = blocks[index];
    HeaderBlock? header;
    final ends =
        index + 1 >= blocks.length ||
        blocks[index + 1].messageKey != block.messageKey;
    if (ends && block.last) {
      for (var i = index; i >= 0; i--) {
        if (blocks[i].messageKey != block.messageKey) break;
        if (blocks[i] case final HeaderBlock h) {
          header = h;
          break;
        }
      }
    }
    if (waiting == null && header?.at == null) return null;
    return MessageClose(
      at: header?.at,
      cost: header?.cost?.text,
      mark: waiting == null
          ? null
          : ChatWaitingMark(
              key: ValueKey('waiting-${waiting.id}'),
              participant: waiting,
            ),
    );
  }

  /// O que o "Responder" do balão que começa em [index] cita: a primeira linha
  /// dele com texto.
  ChatBlock? _quotableIn(int index) {
    final id = _bubbleOf(widget.blocks[index]);
    for (var i = index; i < widget.blocks.length; i++) {
      final b = widget.blocks[i];
      if (_bubbleOf(b) != id) break;
      if (quotableText(b) != null) return b;
    }
    return null;
  }

  @override
  void dispose() {
    _hoveredBubble.dispose();
    _flashTimer?.cancel();
    _flash.dispose();
    _away.dispose();
    scroll.controller.removeListener(_updateArrow);
    scroll.controller.removeListener(_onScroll);
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _builds++;
    if (widget.blocks.isEmpty && widget.busy.isEmpty) {
      return _EmptyThread(
        only: widget.mentions.length == 1 ? widget.mentions.single : null,
      );
    }
    // O indicador é o item 0 da lista invertida: fica embaixo da última linha
    // e rola com ela.
    // Quem terminou ou pergunta fecha o balão da última fala dele; só sem fala
    // nenhuma na janela ele cai no indicador do fim.
    final marks = <int, ChatParticipantInfo>{};
    for (final p in widget.busy.where(ChatWaitingMark.applies)) {
      final at = widget.blocks.lastIndexWhere(
        (b) => b.last && ChatBlockView.speakerOf(b)?.id == p.id,
      );
      // Um prompt seu para ele depois da última fala: o turno novo ainda não
      // tem resposta, e a marca (ex.: pedindo permissão) vai ao fim da
      // conversa, não para dentro da bolha antiga.
      final answered = !widget.blocks
          .skip(at + 1)
          .any((b) => b is PromptBlock && b.to.id == p.id);
      if (at >= 0 && answered) marks[at] = p;
    }
    final busy = [
      for (final p in widget.busy)
        if (!marks.containsValue(p)) p,
    ];
    final footer = busy.isEmpty ? 0 : 1;
    return Stack(
      children: [
        NotificationListener<ScrollStartNotification>(
          // Pegar a thread na mão cancela a descida animada.
          onNotification: (n) {
            if (n.dragDetails != null) scroll.stopScrolling();
            return false;
          },
          child: ListView.builder(
            controller: scroll.controller,
            reverse: true,
            padding: EdgeInsets.only(bottom: 24 + widget.bottomInset),
            itemCount: widget.blocks.length + footer,
            findChildIndexCallback: (key) {
              final id = (key as ValueKey<String>).value;
              if (id == _busyKey) return footer == 1 ? 0 : null;
              final at = widget.blocks.indexWhere((b) => b.id == id);
              return at < 0 ? null : widget.blocks.length - 1 - at + footer;
            },
            itemBuilder: (context, reversed) {
              if (reversed < footer) {
                return Column(
                  key: const ValueKey(_busyKey),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final p in busy)
                      ChatActivityBubble(
                        key: ValueKey('busy-${p.id}'),
                        participant: p,
                        mentions: widget.mentions,
                      ),
                  ],
                );
              }
              // A lista é invertida: o item 0 é a última linha.
              final index = widget.blocks.length - 1 - (reversed - footer);
              final block = widget.blocks[index];
              final day = dayStartingAt(widget.blocks, index);
              final row = KeyedSubtree(
                key: ValueKey(block.id),
                // Só o cartão da citação leva à mensagem citada; clicar na
                // linha não pula para lugar nenhum.
                child: ValueListenableBuilder<String?>(
                  valueListenable: _flash,
                  builder: (context, flash, child) => AnimatedContainer(
                    key: _key(block.id),
                    duration: const Duration(milliseconds: 200),
                    color: flash == block.messageKey || flash == block.id
                        ? context.eg.accentSoft
                        : EgeonColors.clear,
                    child: child,
                  ),
                  child: _ReplyHover(
                    bubble: _bubbleOf(block),
                    hovered: _hoveredBubble,
                    onReply: switch ((
                      _startsBubble(index),
                      widget.actions.onReply,
                      _quotableIn(index),
                    )) {
                      (true, final reply?, final target?) => () => reply(
                        target,
                      ),
                      _ => null,
                    },
                    child: ChatBlockView(
                      block: block,
                      actions: widget.actions,
                      mentions: widget.mentions,
                      // O último passo de uma capa aberta fecha a caixa.
                      groupTail: !_continuesGroup(widget.blocks, index),
                      width: _widthAt(context, index),
                      footer: _closeOf(index, marks[index]),
                    ),
                  ),
                ),
              );
              if (day == null) return row;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DaySeparator(day: day),
                  row,
                ],
              );
            },
          ),
        ),
        Positioned(
          right: 18,
          bottom: 12 + widget.bottomInset,
          child: ValueListenableBuilder<bool>(
            valueListenable: _away,
            builder: (context, away, _) => away
                ? _ToBottom(onTap: () => scroll.scrollToBottom(animated: true))
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

const _busyKey = '__busy';

/// O bloco seguinte ainda está no trilho dos passos (o recuo diz). A conversa
/// entre agentes mora no balão, mas fora do trilho.
bool _continuesGroup(List<ChatBlock> blocks, int index) {
  if (index + 1 >= blocks.length) return false;
  final next = blocks[index + 1];
  return next is! ConversationBlock && next.depth > 0;
}

/// O instante do bloco no relógio da máquina: o core manda UTC, e o dia que
/// o usuário vê é o dele.
DateTime? _stamp(ChatBlock b) => switch (b) {
  PromptBlock(:final at) || AnswerBlock(:final at) => at.toLocal(),
  HeaderBlock(:final at) => at?.toLocal(),
  _ => null,
};

/// O dia que abre aqui, se o bloco [index] é datado e o dia dele não é o do
/// último bloco datado antes dele (ou não há nenhum): é onde o separador entra.

DateTime? dayStartingAt(List<ChatBlock> blocks, int index) {
  final at = _stamp(blocks[index]);
  if (at == null) return null;
  for (var i = index - 1; i >= 0; i--) {
    final before = _stamp(blocks[i]);
    if (before == null) continue;
    final same =
        before.year == at.year &&
        before.month == at.month &&
        before.day == at.day;
    return same ? null : at;
  }
  return at;
}

/// "Hoje" (ou "Ontem", ou a data) centrado no topo da conversa, em `caption`
/// muted, como na v3.
class DaySeparator extends StatelessWidget {
  const DaySeparator({required this.day, this.now, super.key});

  final DateTime day;

  /// O instante de referência; só o teste o passa.
  final DateTime? now;

  String get label {
    final today = (now ?? DateTime.now()).toLocal();
    final local = day.toLocal();
    final days = DateTime(
      today.year,
      today.month,
      today.day,
    ).difference(DateTime(local.year, local.month, local.day)).inDays;
    if (days == 0) return 'Hoje';
    if (days == 1) return 'Ontem';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year}';
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 12),
    child: Center(
      child: Text(
        label,
        key: const ValueKey('chat-day'),
        style: EgeonType.caption.copyWith(
          color: context.eg.textMuted,
          decoration: TextDecoration.none,
        ),
      ),
    ),
  );
}

/// A conversa sem nenhuma mensagem: o convite em `display`, que o DS reserva
/// aos estados vazios.
class _EmptyThread extends StatelessWidget {
  const _EmptyThread({this.only});

  /// O único agente da bancada: o convite é dele.
  final String? only;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (only case final only?) ...[
              ChatFace(only, size: 112),
              const SizedBox(height: 14),
            ],
            Text(
              only == null ? 'Peça algo ao time' : '$only está pronto',
              key: const ValueKey('chat-empty'),
              textAlign: TextAlign.center,
              style: EgeonType.display.copyWith(
                fontSize: only == null ? null : 20,
                height: only == null ? null : 28 / 20,
                letterSpacing: only == null ? null : 0,
                color: c.textPrimary,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: EgeonSpace.s1),
            Text(
              only == null
                  ? 'Escreva embaixo. Use / para comandos e @ para mencionar.'
                  : 'Escreva abaixo para começar a conversa.',
              textAlign: TextAlign.center,
              style: EgeonType.body.copyWith(
                color: only == null ? c.textMuted : c.textSecondary,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A setinha redonda do canto: leva ao fim, com movimento.
class _ToBottom extends StatelessWidget {
  const _ToBottom({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      key: const ValueKey('chat-to-bottom'),
      onPressed: onTap,
      semanticLabel: 'Ir ao fim da conversa',
      builder: (context, s) => DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: s.hovered ? c.steel : c.carbon,
          border: Border.all(color: c.line),
          boxShadow: EgeonShadow.float,
        ),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Center(
            child: EgIcon(
              EgIcons.chevronDown,
              size: EgIconSize.md,
              color: c.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// "Responder", como no mensageiro: no hover do balão, a setinha ⌄ no canto
/// de cima dele; o clique abre o menu da mensagem. Toda linha avisa o balão
/// sob o mouse; só a primeira dele ([onReply] não nulo) desenha a setinha.
class _ReplyHover extends StatefulWidget {
  const _ReplyHover({
    required this.bubble,
    required this.hovered,
    required this.onReply,
    required this.child,
  });

  final String bubble;
  final ValueNotifier<String?> hovered;
  final VoidCallback? onReply;
  final Widget child;

  @override
  State<_ReplyHover> createState() => _ReplyHoverState();
}

class _ReplyHoverState extends State<_ReplyHover> {
  var _open = false;
  final _arrow = GlobalKey();

  void _menu(VoidCallback reply) {
    final box = _arrow.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _open = true);
    showMenu(
      context,
      anchor: anchor,
      placement: PopoverPlacement.bottomEnd,
      width: 200,
      items: [MenuItem('Responder', icon: EgIcons.reply, onSelected: reply)],
      onClosed: () {
        if (mounted) setState(() => _open = false);
      },
    );
  }

  Widget _arrowButton(EgeonColors c, Color fill, VoidCallback reply) =>
      Pressable(
        key: const ValueKey('chat-reply'),
        onPressed: () => _menu(reply),
        semanticLabel: 'Mais opções da mensagem',
        builder: (context, s) => Container(
          key: _arrow,
          width: 24,
          height: 20,
          alignment: Alignment.center,
          // O fundo na cor do balão esconde o fim da linha embaixo, como no
          // mensageiro; o hover clareia um tom.
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              s.hovered || _open ? EgeonColors.overlay8 : EgeonColors.clear,
              fill,
            ),
            borderRadius: BorderRadius.circular(EgeonRadius.sm),
            boxShadow: [BoxShadow(color: fill, blurRadius: 8, spreadRadius: 4)],
          ),
          child: EgIcon(
            EgIcons.chevronDown,
            size: EgIconSize.sm,
            color: c.textSecondary,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final reply = widget.onReply;
    final c = context.eg;
    final hovered = widget.hovered;
    return MouseRegion(
      onEnter: (_) => hovered.value = widget.bubble,
      onExit: (_) {
        if (hovered.value == widget.bubble) hovered.value = null;
      },
      child: reply == null
          ? widget.child
          : ValueListenableBuilder<String?>(
              valueListenable: hovered,
              child: widget.child,
              builder: (context, over, child) => BubbleCorner(
                builder: over == widget.bubble || _open
                    ? (fill) => _arrowButton(c, fill, reply)
                    : null,
                child: child!,
              ),
            ),
    );
  }
}
