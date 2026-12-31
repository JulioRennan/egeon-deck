import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/editable.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/round_button.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import 'duo_parts.dart';
import 'duo_voice.dart';

/// Onde se fala com o Duo: Enter manda, Shift+Enter quebra a linha.
class DuoComposer extends StatefulWidget {
  const DuoComposer({
    required this.name,
    required this.onSend,
    this.voice = const DuoVoice(),
    super.key,
  });

  final String name;

  /// Falso, o core não recebeu: o texto volta.
  final Future<bool> Function(String text) onSend;
  final DuoVoice voice;

  @override
  State<DuoComposer> createState() => _DuoComposerState();
}

class _DuoComposerState extends State<DuoComposer> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  StreamSubscription<String>? _pieces;

  /// Mandou ditando: sai quando o fim da fala chegar ao campo.
  var _sendWhenHeard = false;

  @override
  void initState() {
    super.initState();
    _listenPieces();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void didUpdateWidget(DuoComposer old) {
    super.didUpdateWidget(old);
    final dictation = widget.voice.dictation;
    if (old.voice.dictation?.pieces != dictation?.pieces) _listenPieces();
    if (_sendWhenHeard && dictation?.running != true) {
      _sendWhenHeard = false;
      // Falhou: o texto pela metade fica no campo.
      if (dictation?.phase == DuoDictationPhase.ready) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_send());
        });
      }
    }
  }

  void _listenPieces() {
    unawaited(_pieces?.cancel());
    _pieces = widget.voice.dictation?.pieces.listen(_write);
  }

  /// Põe o que se ditou onde está o cursor, separado do que já havia.
  void _write(String piece) {
    final TextEditingValue(:text, :selection) = _text.value;
    final from = selection.isValid ? selection.start : text.length;
    final to = selection.isValid ? selection.end : text.length;
    final glued = from > 0 && text[from - 1].trim().isNotEmpty;
    final added = glued ? ' $piece' : piece;
    _text.value = TextEditingValue(
      text: text.replaceRange(from, to, added),
      selection: TextSelection.collapsed(offset: from + added.length),
    );
  }

  @override
  void dispose() {
    unawaited(_pieces?.cancel());
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (widget.voice.dictation case final dictation? when dictation.running) {
      if (_sendWhenHeard) return;
      _sendWhenHeard = true;
      if (dictation.phase != DuoDictationPhase.finishing) dictation.onToggle();
      return;
    }
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _text.clear();
    final sent = await widget.onSend(text);
    if (!sent && mounted && _text.text.isEmpty) _text.text = text;
  }

  KeyEventResult _onKey(KeyEvent event) {
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!enter ||
        event is! KeyDownEvent ||
        HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    unawaited(_send());
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final DuoVoice(:talk, :dictation) = widget.voice;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?talk?.stage,
        DuoBox(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (dictation?.status case final status?)
                Padding(
                  padding: const EdgeInsets.only(bottom: EgeonSpace.s2),
                  child: status,
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: EgeonSpace.s2,
                children: [
                  Expanded(child: _field(context)),
                  if (talk != null)
                    Builder(
                      builder: (context) => eg.IconButton(
                        key: const ValueKey('duo-voice-menu'),
                        icon: EgIcons.more,
                        tooltip: 'Opções da voz',
                        onPressed: () => showMenu(
                          context,
                          anchor: globalRectOf(context),
                          placement: PopoverPlacement.bottomEnd,
                          width: 200,
                          look: MenuLook.card,
                          items: talk.menu(),
                        ),
                      ),
                    )
                  else if (dictation != null)
                    // O botão dele é menor que o redondo: os dois no mesmo eixo.
                    SizedBox(
                      height: EgeonSize.controlMd,
                      child: Center(
                        widthFactor: 1,
                        child: dictation.button(() {
                          dictation.onToggle();
                          // Enter manda o que se ditou.
                          _focus.requestFocus();
                        }),
                      ),
                    ),
                  ListenableBuilder(
                    listenable: _text,
                    builder: (context, _) => _sendOrTalk(context),
                  ),
                  ...?talk?.controls,
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// O enviar; com o campo vazio e a voz instalada, a entrada da conversa por
  /// voz. Já conversando, o enviar só aparece com o que mandar.
  Widget _sendOrTalk(BuildContext context) {
    final DuoVoice(:talk, :onTalk, :dictation) = widget.voice;
    final dictating = dictation?.running ?? false;
    final empty = _text.text.trim().isEmpty && !dictating;
    if (empty && talk != null) return const SizedBox.shrink();
    if (empty && onTalk != null) {
      return RoundButton(
        key: const ValueKey('duo-talk'),
        icon: EgIcons.wave,
        tooltip: 'Conversar por voz',
        filled: true,
        onPressed: onTalk,
      );
    }
    final c = context.eg;
    return Tooltip(
      message: 'Enviar',
      child: Pressable(
        key: const ValueKey('duo-send'),
        onPressed: empty ? null : () => unawaited(_send()),
        semanticLabel: 'Enviar',
        builder: (context, s) => Container(
          width: EgeonSize.controlMd,
          height: EgeonSize.controlMd,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: empty
                ? c.steel
                : s.hovered
                ? c.primaryHover
                : c.primary,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
          ),
          child: EgIcon(EgIcons.send, color: empty ? c.textMuted : c.onPrimary),
        ),
      ),
    );
  }

  Widget _field(BuildContext context) {
    final c = context.eg;
    final style = duoText(context);
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _focus.requestFocus,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s2),
          child: Stack(
            children: [
              ListenableBuilder(
                listenable: _text,
                builder: (context, _) => _text.text.isEmpty
                    ? IgnorePointer(
                        child: Text(
                          'Peça algo para ${widget.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style.copyWith(color: EgeonColors.placeholder),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: (_, event) => _onKey(event),
                child: Editable(
                  key: const ValueKey('duo-composer'),
                  controller: _text,
                  focusNode: _focus,
                  style: style,
                  cursorColor: c.accent,
                  selectionColor: c.termSelection,
                  minLines: 1,
                  maxLines: 8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
