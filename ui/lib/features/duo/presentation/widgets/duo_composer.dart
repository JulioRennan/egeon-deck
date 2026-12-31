import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/editable.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/talk_button.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../cubit/duo_screen_cubit.dart';
import 'duo_parts.dart';
import 'duo_photos.dart';
import 'duo_voice.dart';

/// Onde se fala com o Duo: Enter manda, Shift+Enter quebra a linha.
class DuoComposer extends StatefulWidget {
  const DuoComposer({
    required this.duo,
    required this.placeholder,
    required this.photos,
    required this.onPickPhoto,
    required this.onPastePhotos,
    required this.onTyping,
    required this.onSend,
    this.voice = const DuoVoice(),
    super.key,
  });

  final String duo;
  final String placeholder;

  /// As fotos que vão junto, em caminho absoluto.
  final ValueNotifier<List<String>> photos;
  final VoidCallback onPickPhoto;

  /// Falso, não havia foto para colar: o ⌘V cola o texto.
  final Future<bool> Function() onPastePhotos;
  final void Function({required bool empty}) onTyping;

  /// Falso, o core não recebeu: o texto e as fotos voltam.
  final Future<bool> Function(String text, List<String> images) onSend;
  final DuoVoice voice;

  @override
  State<DuoComposer> createState() => _DuoComposerState();
}

class _DuoComposerState extends State<DuoComposer> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _editable = GlobalKey<EditableTextState>();
  StreamSubscription<String>? _drafts;
  var _written = '';

  StreamSubscription<String>? _pieces;

  /// Mandou ditando: sai quando o fim da fala chegar ao campo.
  var _sendWhenHeard = false;

  @override
  void initState() {
    super.initState();
    _listenPieces();
    final screen = context.read<DuoScreenCubit>();
    _begin(screen.takeDraft(widget.duo));
    _drafts = screen.drafts.listen((_) {
      _begin(screen.takeDraft(widget.duo));
      _focus.requestFocus();
    });
    _text.addListener(_typed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  /// O controlador também avisa quando só o cursor anda.
  void _typed() {
    if (_text.text == _written) return;
    _written = _text.text;
    widget.onTyping(empty: _written.trim().isEmpty);
  }

  /// O começo de uma frase, antes do que já se escrevia.
  void _begin(String? draft) {
    if (draft == null) return;
    _text.value = TextEditingValue(
      text: '$draft${_text.text}',
      selection: TextSelection.collapsed(offset: draft.length),
    );
  }

  /// A área de transferência só se lê assíncrona: o ⌘V é tomado na hora e, sem
  /// foto, devolvido ao campo como colar texto.
  Future<void> _paste() async {
    if (await widget.onPastePhotos() || !mounted) return;
    _editable.currentState?.pasteText(SelectionChangedCause.keyboard);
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
    unawaited(_drafts?.cancel());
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
    final images = widget.photos.value;
    if (text.isEmpty && images.isEmpty) return;
    _text.clear();
    widget.photos.value = const [];
    final sent = await widget.onSend(text, images);
    if (sent || !mounted) return;
    if (_text.text.isEmpty) _text.text = text;
    if (widget.photos.value.isEmpty) widget.photos.value = images;
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyV &&
        isPrimaryModifierPressed(HardwareKeyboard.instance)) {
      unawaited(_paste());
      return KeyEventResult.handled;
    }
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
              ValueListenableBuilder(
                valueListenable: widget.photos,
                builder: (context, photos, _) => photos.isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(
                          top: EgeonSpace.s1,
                          bottom: EgeonSpace.s2,
                        ),
                        child: DuoPhotoDrafts(
                          paths: photos,
                          onRemove: (path) => widget.photos.value = [
                            for (final p in photos)
                              if (p != path) p,
                          ],
                        ),
                      ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: EgeonSpace.s2,
                children: [
                  Expanded(child: _field(context)),
                  _inLine(
                    eg.IconButton(
                      key: const ValueKey('duo-photo-add'),
                      icon: EgIcons.paperclip,
                      tooltip: 'Pôr uma foto',
                      onPressed: widget.onPickPhoto,
                    ),
                  ),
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
                    _inLine(
                      dictation.button(() {
                        dictation.onToggle();
                        // Enter manda o que se ditou.
                        _focus.requestFocus();
                      }),
                    ),
                  ListenableBuilder(
                    listenable: Listenable.merge([_text, widget.photos]),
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

  /// Os botões têm alturas diferentes: todos no eixo do enviar.
  static Widget _inLine(Widget button) => SizedBox(
    height: EgeonSize.controlMd,
    child: Center(widthFactor: 1, child: button),
  );

  /// O enviar; com o campo vazio e a voz instalada, a entrada da conversa por
  /// voz. Já conversando, o enviar só aparece com o que mandar.
  Widget _sendOrTalk(BuildContext context) {
    final DuoVoice(:talk, :onTalk, :dictation) = widget.voice;
    final dictating = dictation?.running ?? false;
    final empty =
        _text.text.trim().isEmpty && widget.photos.value.isEmpty && !dictating;
    if (empty && talk != null) return const SizedBox.shrink();
    if (empty && onTalk != null) {
      return _inLine(
        TalkButton(key: const ValueKey('duo-talk'), onPressed: onTalk),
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
                          widget.placeholder,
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
                  editableKey: _editable,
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
