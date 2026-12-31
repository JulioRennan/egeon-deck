import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/editable.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/round_button.dart';
import '../../../../commons/widgets/eg/talk_button.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';
import '../../domain/entities/chat_completion.dart';
import '../../domain/entities/chat_participant.dart';
import '../../domain/entities/chat_room.dart';
import '../cubit/chat_dictation_cubit.dart';
import '../cubit/chat_send_mode_cubit.dart';
import '../cubit/chat_voice_cubit.dart';
import 'attachment_previews.dart';
import 'chat_face.dart';
import 'chat_palette.dart';
import 'chat_people.dart';
import 'chat_talk.dart';
import 'chat_block_view.dart';
import 'completion_menu.dart';
import 'dictation_button.dart';
import 'file_quote_chips.dart';
import 'permission_tray.dart';
import 'voice_button.dart';

/// A caixa de mensagem: para quem vai (os agentes da conversa), o texto e,
/// se houver, a linha que está sendo citada. Enter manda; Shift+Enter quebra
/// a linha. O estado do texto é só daqui: digitar não refaz a thread.
class ChatComposer extends StatefulWidget {
  const ChatComposer({
    required this.target,
    required this.onSend,
    this.onNextTarget,
    this.onComplete,
    this.onPeekSkill,
    this.quote,
    this.onClearQuote,
    this.focusNode,
    this.above = const [],
    this.autofocus = true,
    this.margin = const EdgeInsets.fromLTRB(20, 0, 20, 20),
    this.participants = const [],
    this.onPickTarget,
    this.traits,
    this.toAll = false,
    this.onPickAll,
    this.fixedTarget = false,
    this.mode,
    this.onQueueMode,
    this.onCancelEdit,
    this.drafts,
    this.returned,
    this.attachments = const [],
    this.onRemoveAttachment,
    this.onAttach,
    this.fileQuotes = const [],
    this.onRemoveFileQuote,
    this.onTyped,
    this.voice = const VoiceHidden(),
    this.onVoiceHold,
    this.onVoiceRelease,
    this.dictation,
    this.talk,
    this.talkStarter,
    super.key,
  });

  /// Ditar para o campo; onde há, toma o lugar do [voice].
  final ComposerDictation? dictation;

  /// O botão de falar ao lado do enviar; escondido, não há botão.
  final ComposerVoice voice;
  final ValueChanged<String>? onVoiceHold;
  final VoidCallback? onVoiceRelease;

  /// A conversa por voz aberta com um agente daqui: a caixa vira a barra de uma
  /// linha, com o mudo e o encerrar.
  final ChatTalk? talk;

  /// Entrega o gesto de abrir a conversa por voz com o destinatário, que toma o
  /// lugar do enviar com o campo vazio; vem de fora porque o estado do agente é
  /// de outra feature.
  final Widget Function(Widget Function(VoidCallback? start) builder)?
  talkStarter;

  /// Uma tecla que mudou o texto: quem digita já viu o "terminou" (decisão 70).
  final VoidCallback? onTyped;

  /// Os arquivos soltos na conversa, que vão com a mensagem: com eles, o
  /// enviar vale mesmo sem texto.
  final List<String> attachments;
  final ValueChanged<String>? onRemoveAttachment;

  /// Escolher arquivos para anexar; sem isso, o "+" não oferece.
  final VoidCallback? onAttach;

  /// Os trechos de arquivo citados pelo editor (decisão 94): chips acima do
  /// campo, que saem com a mensagem.
  final List<MessageQuote> fileQuotes;
  final ValueChanged<MessageQuote>? onRemoveFileQuote;

  /// Para todos os agentes da Geral: no lugar do agente, "todos".
  final bool toAll;

  /// "todos" no menu do destinatário; sem isso, a opção não aparece.
  final VoidCallback? onPickAll;

  /// A conversa privada de um agente: "Para agente" fixo, sem menu e sem @.
  final bool fixedTarget;

  /// O que o enviar faz (agora, fila, salvar o item); nulo é só mandar, sem o
  /// seletor Agora | Fila.
  final ChatSendMode? mode;

  /// O seletor Agora | Fila: `true` é a fila.
  final ValueChanged<bool>? onQueueMode;

  /// Esc com um item da fila em edição desiste dele.
  final VoidCallback? onCancelEdit;

  /// Texto que passa a ser o do campo, vindo de fora (o item da fila em
  /// edição; vazio ao cancelar).
  final Stream<String>? drafts;

  /// O texto de uma mensagem que o core recusou: volta ao campo, na frente
  /// do que já se digitou depois.
  final Stream<String>? returned;

  /// "modelo · esforço" do destinatário, ao lado do enviar; vem de fora porque
  /// o estado do agente é de outra feature.
  final Widget? traits;

  /// Para quem vai a mensagem: o participante em foco. Sem ninguém, não manda.
  final ChatParticipantInfo? target;

  /// Manda o texto ao destino.
  final ValueChanged<String> onSend;

  /// Tab alterna o destino entre os agentes.
  final VoidCallback? onNextTarget;

  /// Pergunta ao core as sugestões para o texto e o cursor.
  final Future<ChatCompletion> Function(String text, int caret)? onComplete;

  /// Tab numa skill do menu /: abre o SKILL.md dela em vez de completar.
  final ValueChanged<String>? onPeekSkill;
  final ChatBlock? quote;
  final VoidCallback? onClearQuote;

  /// O teclado do campo: entrar no chat e escolher um participante o trazem
  /// para cá.
  final FocusNode? focusNode;

  /// O teclado vai ao campo ao montar: no chat sim; no canvas não, para não
  /// tirar o foco do terminal.
  final bool autofocus;

  /// O respiro em volta do cartão.
  final EdgeInsets margin;

  /// O que mora dentro do composer, acima do campo: os pedidos de permissão.
  final List<Widget> above;

  /// Quem pode receber, para o menu do destinatário; escolher um é focá-lo.
  final List<ChatParticipantInfo> participants;
  final ValueChanged<String>? onPickTarget;

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  final _text = TextEditingController();
  var _lastText = '';

  /// As sugestões de agora, a escolhida e a pergunta mais nova: resposta de
  /// pergunta velha, que chega depois, não vale.
  ChatCompletion _completion = const ChatCompletion();
  var _picked = 0;
  var _asked = 0;
  String _lastAsked = '';

  StreamSubscription<String>? _drafts;
  StreamSubscription<String>? _returned;
  StreamSubscription<String>? _pieces;

  /// Mandou ditando: sai quando o fim da fala chegar ao campo.
  var _sendWhenHeard = false;

  ComposerDictation? get _dictation => switch (widget.dictation) {
    final dictation? when dictation.state is! DictationHidden => dictation,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    _text.addListener(_onEdit);
    _listenDrafts();
    _listenReturned();
    _listenPieces();
  }

  @override
  void didUpdateWidget(ChatComposer old) {
    super.didUpdateWidget(old);
    if (old.drafts != widget.drafts) _listenDrafts();
    if (old.returned != widget.returned) _listenReturned();
    if (old.dictation?.pieces != widget.dictation?.pieces) _listenPieces();
    if (_sendWhenHeard && widget.dictation?.running != true) {
      _sendWhenHeard = false;
      // Falhou: o texto pela metade fica no campo.
      if (widget.dictation?.state is DictationReady) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _send();
        });
      }
    }
  }

  void _listenPieces() {
    unawaited(_pieces?.cancel());
    _pieces = widget.dictation?.pieces.listen((piece) {
      final value = _text.value;
      final at = value.selection.isValid
          ? value.selection.start
          : value.text.length;
      final glued = at > 0 && value.text[at - 1].trim().isNotEmpty;
      _insertAtCaret(glued ? ' $piece' : piece);
    });
  }

  void _toggleDictation() {
    widget.dictation?.onToggle();
    // Enter manda o que se ditou.
    (widget.focusNode ?? _ownFocus)?.requestFocus();
  }

  void _listenReturned() {
    unawaited(_returned?.cancel());
    _returned = widget.returned?.listen((text) {
      final now = _text.text;
      final back = now.trim().isEmpty ? text : '$text\n\n$now';
      _text.value = TextEditingValue(
        text: back,
        selection: TextSelection.collapsed(offset: back.length),
      );
    });
  }

  void _listenDrafts() {
    unawaited(_drafts?.cancel());
    _drafts = widget.drafts?.listen((text) {
      _text.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      widget.focusNode?.requestFocus();
    });
  }

  /// Fila e edição não pedem destinatário: o item vai para o destino da fila.
  bool get _canSend =>
      widget.target != null ||
      widget.toAll ||
      (widget.mode != null && widget.mode is! SendNow);

  bool get _editing => widget.mode is SendEditing;

  /// Texto ou cursor mudaram: pergunta ao core se há o que sugerir.
  void _onEdit() {
    if (_text.text != _lastText) {
      _lastText = _text.text;
      widget.onTyped?.call();
    }
    final complete = widget.onComplete;
    if (complete == null) return;
    final text = _text.text;
    final caret = _text.selection.baseOffset;
    if (caret < 0) return;
    final signature = '$caret|$text';
    if (signature == _lastAsked) return;
    _lastAsked = signature;
    final question = ++_asked;
    complete(text, caret).then((result) {
      if (!mounted || question != _asked) return;
      setState(() {
        _completion = result;
        _picked = 0;
      });
    });
  }

  bool get _menuOpen => !_completion.isEmpty;

  void _close() => setState(() => _completion = const ChatCompletion());

  /// Troca o trecho digitado pela sugestão e põe o cursor depois dela.
  void _insert(CompletionItem item) {
    final applied = _completion.apply(_text.text, item);
    _completion = const ChatCompletion();
    _text.value = TextEditingValue(
      text: applied.text,
      selection: TextSelection.collapsed(offset: applied.caret),
    );
  }

  bool get _hasContent =>
      _text.text.trim().isNotEmpty || widget.attachments.isNotEmpty;

  void _send() {
    if (widget.dictation case final dictation? when dictation.running) {
      if (!_canSend || _sendWhenHeard) return;
      _sendWhenHeard = true;
      if (dictation.state is! DictationFinishing) dictation.onToggle();
      return;
    }
    final typed = _text.text.trim();
    if (!_hasContent || !_canSend) return;
    widget.onSend(typed);
    _text.clear();
  }

  /// ⌘↵: esta vai para a fila, e o modo escolhido continua o mesmo.
  void _sendToQueue(ValueChanged<bool> onMode) {
    // O modo só vale enquanto a tecla dura, e o fim da fala vem depois.
    if (widget.dictation?.running ?? false) return;
    if (!_hasContent || !_canSend) return;
    final now = widget.mode is SendNow;
    onMode(true);
    _send();
    if (now) onMode(false);
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (isPrimaryModifierPressed(HardwareKeyboard.instance)) {
      if (event.logicalKey == LogicalKeyboardKey.keyU) {
        if (widget.onAttach case final attach?) {
          attach();
          return KeyEventResult.handled;
        }
      }
      if (event.logicalKey == LogicalKeyboardKey.enter && !_editing) {
        if (widget.onQueueMode case final onMode?) {
          _sendToQueue(onMode);
          return KeyEventResult.handled;
        }
      }
    }
    if (_menuOpen) {
      final key = event.logicalKey;
      final count = _completion.items.length;
      if (key == LogicalKeyboardKey.arrowDown) {
        setState(() => _picked = (_picked + 1) % count);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        setState(() => _picked = (_picked - 1 + count) % count);
        return KeyEventResult.handled;
      }
      final peek = widget.onPeekSkill;
      final item = _completion.items[_picked];
      if (key == LogicalKeyboardKey.tab && peek != null && item.isSkill) {
        _close();
        peek(item.label);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter ||
          key == LogicalKeyboardKey.tab) {
        _insert(_completion.items[_picked]);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape) {
        _close();
        return KeyEventResult.handled;
      }
    }
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        _editing &&
        widget.onCancelEdit != null) {
      widget.onCancelEdit!();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.tab &&
        widget.onNextTarget != null) {
      widget.onNextTarget!();
      return KeyEventResult.handled;
    }
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!enter) return KeyEventResult.ignored;
    // Shift+Enter quebra a linha; Enter sozinho manda. Em composição (IME) o
    // Enter confirma o texto, e esse evento nem chega aqui como Enter.
    if (HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    _send();
    return KeyEventResult.handled;
  }

  final _recipientKey = GlobalKey();

  /// Insere [char] onde está o cursor: o botão de "/" e de "@" só digitam, e o
  /// core responde com as sugestões como em qualquer digitação.
  void _type(String char) {
    _insertAtCaret(char);
    widget.focusNode?.requestFocus();
  }

  void _insertAtCaret(String char) {
    final value = _text.value;
    final sel = value.selection;
    final at = sel.isValid ? sel.start : value.text.length;
    final end = sel.isValid ? sel.end : value.text.length;
    _text.value = TextEditingValue(
      text: value.text.replaceRange(at, end, char),
      selection: TextSelection.collapsed(offset: at + char.length),
    );
  }

  static const _menuFace = 32.0;

  void _pickRecipient() {
    final onPick = widget.onPickTarget;
    if (onPick == null) return;
    final box = _recipientKey.currentContext!.findRenderObject()! as RenderBox;
    final alive = [
      for (final p in widget.participants)
        if (p.isAgent && !p.isDead) p,
    ];
    showMenu(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      width: 264,
      look: MenuLook.card,
      items: [
        for (final p in alive)
          MenuItem(
            p.title,
            identity: ChatPalette.identityOfId(context, p.id),
            selected: !widget.toAll && p.id == widget.target?.id,
            onSelected: () => onPick(p.id),
            // A camada nasce fora da conversa: o rosto precisa de quem está
            // nela.
            leading: ChatPeople(
              participants: [p],
              child: ChatFace(
                p.id,
                size: _menuFace,
                activity: p.activity,
                badged: false,
              ),
            ),
            about: p.description,
          ),
        if (widget.onPickAll case final onAll?)
          MenuItem(
            'Todos',
            selected: widget.toAll,
            onSelected: onAll,
            leading: const SizedBox(width: _menuFace),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final target = widget.target;
    final canSend = _canSend;
    final style = EgeonType.body.copyWith(
      fontSize: 14,
      height: 22 / 14,
      color: c.textPrimary,
      decoration: TextDecoration.none,
    );
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720 + 40),
        child: Padding(
          padding: widget.margin,
          child: ListenableBuilder(
            listenable: _text,
            builder: (context, child) => DecoratedBox(
              key: const ValueKey('composer-card'),
              decoration: BoxDecoration(
                color: c.carbon,
                borderRadius: BorderRadius.circular(
                  widget.talk == null ? _radius : _talkRadius,
                ),
                border: Border.all(
                  color: _hasContent ? c.controlBorder : c.lineStrong,
                ),
                boxShadow: EgeonShadow.drag,
              ),
              child: child,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final tray in widget.above)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: c.line)),
                    ),
                    // O pedido traz o respiro dele; o resto é uma linha solta.
                    child: tray is PermissionTray
                        ? tray
                        : Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: EgeonSpace.s2,
                            ),
                            child: tray,
                          ),
                  ),
                Padding(
                  padding: widget.talk == null
                      ? const EdgeInsets.fromLTRB(14, 12, 10, 10)
                      : const EdgeInsets.all(EgeonSpace.s2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_menuOpen)
                        CompletionMenu(
                          items: _completion.items,
                          selected: _picked,
                          targetName: target?.title,
                          canPeek: widget.onPeekSkill != null,
                          onPick: (item) => setState(() => _insert(item)),
                        ),
                      if (_dictation?.state case final state?
                          when DictationStatusLine.shows(state))
                        Padding(
                          padding: const EdgeInsets.only(bottom: EgeonSpace.s2),
                          child: DictationStatusLine(state: state),
                        ),
                      if (_dictation == null &&
                          VoiceStatusLine.shows(widget.voice))
                        Padding(
                          padding: const EdgeInsets.only(bottom: EgeonSpace.s2),
                          child: VoiceStatusLine(state: widget.voice),
                        ),
                      if (widget.quote != null) _quote(widget.quote!),
                      if (widget.fileQuotes.isNotEmpty)
                        FileQuoteChips(
                          quotes: widget.fileQuotes,
                          onRemove: widget.onRemoveFileQuote ?? (_) {},
                        ),
                      if (widget.attachments.isNotEmpty)
                        AttachmentPreviews(
                          paths: widget.attachments,
                          onRemove: widget.onRemoveAttachment ?? (_) {},
                        ),
                      if (widget.talk case final talk?)
                        _talkBar(style, talk, canSend)
                      else
                        LayoutBuilder(
                          builder: (context, box) {
                            final roomy = box.maxWidth >= 460;
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: EgeonSpace.s3,
                              children: [
                                if (box.maxWidth >= _faceFrom) _face(target),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          0,
                                          7,
                                          4,
                                          7,
                                        ),
                                        child: _field(style, canSend),
                                      ),
                                      const SizedBox(height: EgeonSpace.s1),
                                      // Estreito (o chat dividido com o canvas
                                      // ou os arquivos), ganham a linha deles:
                                      // esconder deixava cada bancada com um
                                      // chat diferente.
                                      if (!roomy && !widget.toAll)
                                        if (widget.traits case final traits?)
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: Transform.translate(
                                              offset: const Offset(
                                                _recipientInset,
                                                0,
                                              ),
                                              child: traits,
                                            ),
                                          ),
                                      _tools(c, target, roomy: roomy),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _radius = 16.0;

  /// Metade da altura da barra de uma linha: as pontas ficam redondas, e com
  /// anexo ou pedido em cima ela segue um cartão.
  static const _talkRadius = 27.0;

  /// Na conversa por voz: o "+", o campo, e à direita o mudo e o encerrar. O
  /// enviar só aparece com o que mandar.
  Widget _talkBar(TextStyle style, ChatTalk talk, bool canSend) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: EgeonSpace.s2,
    children: [
      eg.IconButton(
        key: _addKey,
        icon: EgIcons.plus,
        tooltip: 'Anexar, comandos e voz',
        onPressed: canSend ? _add : null,
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: _field(style, canSend),
        ),
      ),
      ListenableBuilder(
        listenable: _text,
        builder: (context, _) => _hasContent
            ? RoundButton(
                key: const ValueKey('composer-send'),
                icon: EgIcons.sendPlane,
                tooltip: 'Enviar',
                onPressed: canSend ? _send : null,
              )
            : const SizedBox.shrink(),
      ),
      ...talk.controls,
    ],
  );

  /// O enviar; com o campo vazio e a voz instalada, a entrada do modo voz.
  Widget _sendOrTalk(ChatSendMode? mode, bool canSend, VoidCallback? start) =>
      ListenableBuilder(
        listenable: _text,
        builder: (context, _) =>
            start != null &&
                !_hasContent &&
                !(widget.dictation?.running ?? false) &&
                (mode == null || mode is SendNow)
            ? Padding(
                padding: const EdgeInsets.only(left: EgeonSpace.s1),
                child: TalkButton(
                  key: const ValueKey('composer-talk'),
                  onPressed: start,
                ),
              )
            : _SendButton(
                enabled:
                    (_hasContent || (widget.dictation?.running ?? false)) &&
                    canSend,
                mode: mode,
                onTap: _send,
                onQueueMode: mode is SendEditing ? null : widget.onQueueMode,
              ),
      );

  /// Abaixo disto o campo precisa da largura toda.
  static const _faceFrom = 400.0;
  static const _faceSize = 36.0;

  /// Quem recebe, ao lado do que se escreve.
  Widget _face(ChatParticipantInfo? target) {
    final c = context.eg;
    if (!widget.toAll && target == null) return const SizedBox.shrink();
    final face = widget.toAll
        ? ChatFacePair([
            for (final p in widget.participants)
              if (p.isAgent && !p.isDead) (p.id, p.activity),
          ], surface: c.carbon)
        : ChatFace(
            target!.id,
            size: _faceSize,
            surface: c.carbon,
            activity: target.activity,
            badged: false,
          );
    if (!_picksTarget) return face;
    return Tooltip(
      message: 'Trocar destinatário (Tab)',
      child: Pressable(
        key: const ValueKey('composer-face'),
        onPressed: _pickRecipient,
        semanticLabel: 'Trocar destinatário',
        builder: (context, _) => face,
      ),
    );
  }

  /// Há a quem trocar: sozinho na bancada, o agente é sempre o destino.
  bool get _picksTarget =>
      widget.onPickTarget != null &&
      !widget.fixedTarget &&
      widget.participants.where((p) => p.isAgent).length > 1;

  Widget _tools(
    EgeonColors c,
    ChatParticipantInfo? target, {
    required bool roomy,
  }) {
    final mode = widget.mode;
    final canSend = _canSend;
    return Row(
      spacing: 4,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, room) => Row(
              children: [
                // O destinatário toma até 60% do vão; o resto é do
                // "modelo · esforço".
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: room.maxWidth * (roomy ? 0.6 : 1),
                  ),
                  child: !_picksTarget && !widget.fixedTarget
                      ? const SizedBox.shrink()
                      : widget.toAll || target != null
                      // O texto alinha com o do campo; o respiro do botão
                      // fica para fora.
                      ? Transform.translate(
                          offset: const Offset(_recipientInset, 0),
                          child: _recipient(
                            c,
                            target,
                            // O "para" sai antes de o nome sumir.
                            label: room.maxWidth >= 160,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                if (roomy)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: widget.toAll
                          ? null
                          : Transform.translate(
                              offset: Offset(
                                _picksTarget || widget.fixedTarget
                                    ? 0
                                    : _recipientInset,
                                0,
                              ),
                              child: widget.traits,
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        eg.IconButton(
          key: _addKey,
          icon: EgIcons.plus,
          tooltip: 'Anexar, comandos e menções',
          compact: true,
          onPressed: canSend ? _add : null,
        ),
        if (_dictation case final dictation?)
          DictationButton(state: dictation.state, onPressed: _toggleDictation)
        // Sem a nossa transcrição, falar é o ditado do próprio CLI, para quem o
        // tem.
        else if (widget.voice is! VoiceHidden)
          VoiceButton(
            state: widget.voice,
            // O que se fala vai direto ao agente: não há como enfileirar nem
            // salvar num item.
            blocked: mode == null || mode is SendNow
                ? null
                : 'A voz vai direto ao agente: volte para Agora',
            onHold: (agent) => widget.onVoiceHold?.call(agent),
            onRelease: () => widget.onVoiceRelease?.call(),
          ),
        widget.talkStarter?.call(
              (start) => _sendOrTalk(mode, canSend, start),
            ) ??
            _sendOrTalk(mode, canSend, null),
      ],
    );
  }

  final _addKey = GlobalKey(debugLabel: 'composer-add');

  /// O "+": o que entra na mensagem além do que se digita.
  void _add() => showMenu(
    context,
    anchor: globalRectOf(_addKey.currentContext!),
    placement: PopoverPlacement.bottomEnd,
    width: 232,
    look: MenuLook.card,
    items: [
      if (widget.onAttach case final attach?)
        MenuItem(
          'Anexar arquivo',
          shortcut: usesCommandKey ? '⌘U' : 'Ctrl+U',
          onSelected: attach,
        ),
      MenuItem('Comando ou skill', shortcut: '/', onSelected: () => _type('/')),
      if (!widget.fixedTarget)
        MenuItem(
          'Mencionar agente',
          shortcut: '@',
          onSelected: () => _type('@'),
        ),
      if (widget.talk case final talk?) ...[
        const MenuSeparator(),
        ...talk.menu(),
      ],
    ],
  );

  /// O campo, sem borda nem fundo: o cartão do composer é o fundo dele.
  Widget _field(TextStyle style, bool canSend) {
    final c = context.eg;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) => _onKey(event),
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: _text,
            builder: (context, _) => _text.text.isEmpty
                ? IgnorePointer(
                    child: Text(
                      _placeholder(canSend),
                      style: style.copyWith(color: EgeonColors.label),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          KeyedSubtree(
            key: const ValueKey('composer-field'),
            child: Editable(
              controller: _text,
              focusNode: widget.focusNode ?? (_ownFocus ??= FocusNode()),
              autofocus: widget.autofocus,
              style: style,
              cursorColor: c.accent,
              selectionColor: c.termSelection,
              maxLines: 8,
              minLines: 1,
              keyboardType: TextInputType.multiline,
            ),
          ),
        ],
      ),
    );
  }

  String _placeholder(bool canSend) {
    return switch (widget.mode) {
      _ when !canSend => 'Nenhum agente na conversa ainda',
      _ when widget.talk != null && widget.talk!.agent == widget.target?.id =>
        'Digite',
      SendEditing() => 'O texto do item da fila…',
      SendToQueue() => 'Escreva o próximo item da fila…',
      _ when widget.toAll => 'Mensagem para todos…',
      _ => 'Mensagem para ${widget.target?.title}…',
    };
  }

  FocusNode? _ownFocus;

  @override
  void dispose() {
    unawaited(_returned?.cancel());
    unawaited(_pieces?.cancel());
    unawaited(_drafts?.cancel());
    _ownFocus?.dispose();
    _text.dispose();
    super.dispose();
  }

  Widget _quote(ChatBlock block) {
    final c = context.eg;
    final text = quotableText(block) ?? '';
    final who = ChatBlockView.speakerOf(block)?.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
      decoration: BoxDecoration(
        color: c.graphite,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        spacing: 10,
        children: [
          if (who != null) ChatFace(who, size: 24),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: who == null
                        ? 'você'
                        : ChatPeople.nameOf(context, who),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: who == null
                          ? c.textPrimary
                          : ChatPalette.ofId(context, who),
                    ),
                  ),
                  const TextSpan(text: ' '),
                  TextSpan(text: text.replaceAll('\n', ' ')),
                ],
              ),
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
          eg.IconButton(
            key: const ValueKey('quote-clear'),
            icon: EgIcons.x,
            tooltip: 'Tirar a citação',
            compact: true,
            onPressed: widget.onClearQuote,
          ),
        ],
      ),
    );
  }

  /// O respiro da esquerda do botão, que fica para fora: o "para" alinha com
  /// o texto do campo.
  static const _recipientInset = -4.0;

  /// "para agente ▾": quem recebe; Tab troca, o clique abre a lista. Na
  /// conversa privada é fixo: só "Para agente". Sem agente, "todos".
  Widget _recipient(
    EgeonColors c,
    ChatParticipantInfo? target, {
    bool label = true,
  }) {
    final name = target == null || widget.toAll ? 'todos' : target.title;
    final color = target != null && !widget.toAll && target.isAgent
        ? ChatPalette.of(
            context,
            ChatWho(id: target.id, address: target.address, isAgent: true),
          )
        : c.textPrimary;
    final fixed = widget.fixedTarget;
    return Pressable(
      key: _recipientKey,
      onPressed: widget.onPickTarget == null || fixed ? null : _pickRecipient,
      semanticLabel: 'Destinatário: $name',
      builder: (context, s) => DecoratedBox(
        decoration: BoxDecoration(
          color: s.hovered ? c.steel : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: SizedBox(
          height: 32,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 8, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (label) ...[
                  Text(
                    'para',
                    style: EgeonType.small.copyWith(
                      fontWeight: FontWeight.w500,
                      color: s.hovered ? c.textPrimary : c.textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    key: const ValueKey('composer-target'),
                    style: EgeonType.label.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: color,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                if (!fixed) ...[
                  const SizedBox(width: 6),
                  EgIcon(
                    EgIcons.chevronDown,
                    size: EgIconSize.xs,
                    color: c.textSecondary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Enviar (↵) e, na mesma pílula, a seta que escolhe quando: agora ou na fila.
/// Sem nada a mandar, a pílula fica cinza. O ícone diz o que ela faz: mandar,
/// pôr na fila ou salvar o item em edição.
class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.enabled,
    required this.onTap,
    required this.mode,
    this.onQueueMode,
  });

  final bool enabled;

  /// Agora ou na fila, na seta; nulo, sem seta.
  final ValueChanged<bool>? onQueueMode;
  final VoidCallback onTap;
  final ChatSendMode? mode;

  static const _height = TalkButton.size;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final onMode = onQueueMode;
    return Padding(
      padding: const EdgeInsets.only(left: EgeonSpace.s1),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(EgeonRadius.full),
        child: ColoredBox(
          key: const ValueKey('composer-send-pill'),
          color: enabled ? c.primary : c.steel,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _send(c, alone: onMode == null),
              if (onMode != null) _arrow(c, onMode),
            ],
          ),
        ),
      ),
    );
  }

  Color _fill(EgeonColors c, PressState s, {required bool on}) => !on
      ? (s.hovered || s.pressed ? c.steelActive : EgeonColors.clear)
      : s.pressed
      ? c.primaryPressed
      : s.hovered
      ? c.primaryHover
      : EgeonColors.clear;

  /// Agora ou na fila: a escolha fica, e o ícone do enviar a mostra.
  Widget _arrow(EgeonColors c, ValueChanged<bool> onMode) => Builder(
    builder: (context) => Tooltip(
      message: 'Escolher quando enviar',
      child: Pressable(
        key: const ValueKey('composer-mode'),
        semanticLabel: 'Escolher quando enviar',
        onPressed: () => showMenu(
          context,
          anchor: globalRectOf(context),
          placement: PopoverPlacement.bottomEnd,
          width: 232,
          look: MenuLook.card,
          items: [
            MenuItem(
              'Enviar agora',
              selected: mode is! SendToQueue,
              shortcut: '↵',
              onSelected: () => onMode(false),
            ),
            MenuItem(
              'Pôr na fila',
              selected: mode is SendToQueue,
              shortcut: usesCommandKey ? '⌘↵' : 'Ctrl+↵',
              onSelected: () => onMode(true),
            ),
          ],
        ),
        builder: (context, s) => Container(
          width: 26,
          height: _height,
          alignment: Alignment.center,
          color: _fill(c, s, on: enabled),
          child: EgIcon(
            EgIcons.chevronDown,
            size: EgIconSize.xs,
            color: enabled ? c.onPrimary : c.textSecondary,
          ),
        ),
      ),
    ),
  );

  Widget _send(EgeonColors c, {required bool alone}) {
    final color = enabled ? c.onPrimary : c.textSecondary;
    return Pressable(
      key: const ValueKey('composer-send'),
      onPressed: enabled ? onTap : null,
      semanticLabel: switch (mode) {
        SendEditing() => 'Salvar item da fila (↵)',
        SendToQueue() => 'Pôr na fila (↵)',
        _ => 'Enviar',
      },
      builder: (context, s) => Container(
        height: _height,
        padding: EdgeInsets.only(left: 12, right: alone ? 12 : 6),
        color: enabled ? _fill(c, s, on: true) : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            EgIcon(
              switch (mode) {
                SendEditing() => EgIcons.check,
                SendToQueue() => EgIcons.queue,
                _ => EgIcons.sendPlane,
              },
              key: ValueKey('composer-send-${mode.runtimeType}'),
              size: EgIconSize.md,
              color: color,
            ),
            if (mode is SendToQueue)
              Text(
                'Pôr na fila',
                style: EgeonType.small.copyWith(
                  fontWeight: FontWeight.w500,
                  color: color,
                  decoration: TextDecoration.none,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
