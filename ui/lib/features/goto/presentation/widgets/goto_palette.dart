import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../theme/egeon_glass.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/goto_section.dart';
import '../cubit/goto_cubit.dart';
import 'goto_footer.dart';
import 'goto_list.dart';
import 'goto_search_field.dart';

/// A paleta "Ir para…": a busca, os grupos e o rodapé com os atalhos, numa peça
/// de vidro. O foco fica sempre na busca; as setas e o Enter agem na linha
/// escolhida.
class GotoPalette extends StatefulWidget {
  const GotoPalette({required this.onClose, this.onPicked, super.key});

  final VoidCallback onClose;

  /// Escolheu para onde ir.
  final VoidCallback? onPicked;

  static const width = 600.0;

  /// A distância do topo da janela.
  static const top = 96.0;

  /// A altura máxima da lista; em janela baixa ela encolhe.
  static const listHeight = 560.0;

  @override
  State<GotoPalette> createState() => _GotoPaletteState();
}

class _GotoPaletteState extends State<GotoPalette> {
  final _query = TextEditingController();
  final _focus = FocusNode(debugLabel: 'busca do Ir para');

  @override
  void initState() {
    super.initState();
    // Depois do quadro em que a camada toma o foco para o escopo dela.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _open(GotoEntry entry) {
    context.read<GotoCubit>().open(entry);
    widget.onClose();
    widget.onPicked?.call();
  }

  static final _digits = {
    LogicalKeyboardKey.digit1: 1,
    LogicalKeyboardKey.digit2: 2,
    LogicalKeyboardKey.digit3: 3,
    LogicalKeyboardKey.digit4: 4,
    LogicalKeyboardKey.digit5: 5,
    LogicalKeyboardKey.digit6: 6,
    LogicalKeyboardKey.digit7: 7,
    LogicalKeyboardKey.digit8: 8,
    LogicalKeyboardKey.digit9: 9,
  };

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // Composição em andamento (tecla morta): a tecla é do método de entrada.
    final composing = _query.value.composing;
    if (event is KeyUpEvent || (composing.isValid && !composing.isCollapsed)) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final cubit = context.read<GotoCubit>();
    if (isGotoShortcutPressed(keys, key)) {
      if (event is KeyDownEvent) widget.onClose();
      return KeyEventResult.handled;
    }
    if (isAppModifierPressed(keys)) {
      final number = _digits[key];
      if (number == null) return KeyEventResult.ignored;
      final entry = cubit.entryAtKey(number);
      if (entry != null) _open(entry);
      return KeyEventResult.handled;
    }
    // Com ⌘, Ctrl ou Shift a seta é do texto (início, fim, seleção).
    if (keys.isMetaPressed || keys.isControlPressed || keys.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final by = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      keys.isAltPressed ? cubit.moveConversation(by) : cubit.move(by);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (cubit.state case GotoListing(
        :final chosen,
      ) when event is KeyDownEvent) {
        _open(chosen);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// O ⌘ que a paleta não atendeu para aqui, como numa janela: não sobe ao
  /// menu para fechar ou trocar a bancada que está por baixo.
  static KeyEventResult _swallow(FocusNode node, KeyEvent event) =>
      isAppModifierPressed(HardwareKeyboard.instance) &&
          !isAppModifierKey(event.logicalKey)
      ? KeyEventResult.handled
      : KeyEventResult.ignored;

  @override
  Widget build(BuildContext context) {
    const divider = SizedBox(
      height: EgeonBorder.hairline,
      child: ColoredBox(color: EgeonGlass.border),
    );
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: 'Ir para bancada ou conversa',
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _swallow,
        // Os atalhos de texto moram na raiz do app, acima deste bloqueio: sem
        // a cópia aqui o ⌘V morreria antes da busca. E a navegação fica por
        // baixo dela, senão as setas e o Enter seriam do campo.
        child: DefaultTextEditingShortcuts(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _onKey,
            // Clique dentro da paleta não tira o foco da busca.
            child: TextFieldTapRegion(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: GotoPalette.width),
                child: SizedBox(
                  width: GotoPalette.width,
                  child: GlassSurface(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GotoSearchField(
                          controller: _query,
                          focusNode: _focus,
                          onChanged: context.read<GotoCubit>().search,
                        ),
                        divider,
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxHeight: GotoPalette.listHeight,
                            ),
                            child: BlocBuilder<GotoCubit, GotoState>(
                              builder: (context, state) =>
                                  GotoList(state: state, onOpen: _open),
                            ),
                          ),
                        ),
                        divider,
                        const GotoFooter(),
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
}
