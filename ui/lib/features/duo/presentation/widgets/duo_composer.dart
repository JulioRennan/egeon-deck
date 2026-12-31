import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/editable.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import 'duo_parts.dart';

/// Onde se fala com o Duo: Enter manda, Shift+Enter quebra a linha.
class DuoComposer extends StatefulWidget {
  const DuoComposer({required this.name, required this.onSend, super.key});

  final String name;

  /// Falso, o core não recebeu: o texto volta.
  final Future<bool> Function(String text) onSend;

  @override
  State<DuoComposer> createState() => _DuoComposerState();
}

class _DuoComposerState extends State<DuoComposer> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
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
    final c = context.eg;
    final style = duoText(context);
    return DuoBox(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: ListenableBuilder(
        listenable: _text,
        builder: (context, _) {
          final empty = _text.text.trim().isEmpty;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: EgeonSpace.s2,
            children: [
              Expanded(
                child: MouseRegion(
                  cursor: SystemMouseCursors.text,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _focus.requestFocus,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: EgeonSpace.s2,
                      ),
                      child: Stack(
                        children: [
                          if (_text.text.isEmpty)
                            IgnorePointer(
                              child: Text(
                                'Peça algo para ${widget.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: style.copyWith(
                                  color: EgeonColors.placeholder,
                                ),
                              ),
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
                ),
              ),
              Tooltip(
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
                    child: EgIcon(
                      EgIcons.send,
                      color: empty ? c.textMuted : c.onPrimary,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
