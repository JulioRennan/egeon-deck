import '../../../../commons/widgets/file_type_icon.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/editable.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/file_queries.dart';
import '../../domain/entities/files_board.dart';
import '../cubit/files_cubit.dart';
import '../cubit/files_palette_cubit.dart';
import 'file_time.dart';
import 'files_actions.dart';
import 'files_rows.dart';

/// O ⌘P: vidro de 560 no alto, a busca com a dica "Arquivos · # símbolos ·
/// > comandos", as linhas com o casamento em negrito na cor de destaque e o
/// rodapé com as teclas. ↵ abre; ⌘↵ abre ao lado; ⌥↵ cita o símbolo.
class FilesPalette extends StatefulWidget {
  const FilesPalette({
    required this.onClose,
    required this.onCommand,
    super.key,
  });

  final VoidCallback onClose;
  final void Function(PaletteCommand command) onCommand;

  static const width = EgeonEditorSize.palette;
  static const top = EgeonEditorSize.paletteTop;

  @override
  State<FilesPalette> createState() => _FilesPaletteState();
}

class _FilesPaletteState extends State<FilesPalette> {
  final _query = TextEditingController();
  final _focus = FocusNode(debugLabel: 'busca do ⌘P');
  int _selected = 0;

  @override
  void initState() {
    super.initState();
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

  void _changed(String text) {
    setState(() => _selected = 0);
    unawaited(context.read<FilesPaletteCubit>().search(text));
  }

  void _pick(int index, {bool beside = false, bool quote = false}) {
    final state = context.read<FilesPaletteCubit>().state;
    final files = context.read<FilesCubit>();
    if (index < 0 || index >= state.length) return;
    switch (state) {
      case PaletteFiles(:final items):
        widget.onClose();
        files.openFile(items[index].path, beside: beside, text: textPressed);
      case PaletteSymbols(:final symbols):
        final path = files.layout.activeFile;
        if (path == null) return;
        final symbol = symbols[index];
        widget.onClose();
        if (quote) {
          FilesActions.maybeOf(context)?.onQuote?.call(
            MessageQuote(path: path, from: symbol.line, to: symbol.line),
          );
          return;
        }
        files.reveal(path, symbol.line);
      case PaletteCommands(:final commands):
        widget.onCommand(commands[index]);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final composing = _query.value.composing;
    if (event is KeyUpEvent || (composing.isValid && !composing.isCollapsed)) {
      return KeyEventResult.ignored;
    }
    final length = context.read<FilesPaletteCubit>().state.length;
    final keys = HardwareKeyboard.instance;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        if (length > 0) setState(() => _selected = (_selected + 1) % length);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp:
        if (length > 0) {
          setState(() => _selected = (_selected - 1 + length) % length);
        }
        return KeyEventResult.handled;
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        _pick(
          _selected,
          beside: isPrimaryModifierPressed(keys),
          quote: keys.isAltPressed,
        );
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final board = context.select((FilesCubit f) => f.state.board);
    return SizedBox(
      width: FilesPalette.width,
      child: GlassSurface(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: EgeonEditorSize.paletteInput,
              padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s4),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: EgeonColors.overlay6)),
              ),
              child: Row(
                spacing: 10,
                children: [
                  EgIcon(EgIcons.search, color: c.textSecondary),
                  Expanded(
                    child: Focus(
                      onKeyEvent: _onKey,
                      child: Editable(
                        key: const ValueKey('files-palette-field'),
                        controller: _query,
                        focusNode: _focus,
                        style: EgeonType.heading.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w400,
                        ),
                        cursorColor: c.accent,
                        selectionColor: c.editorSelection,
                        onChanged: _changed,
                      ),
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Arquivos · '),
                        TextSpan(
                          text: '#',
                          style: EgeonEditorType.tag.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                        const TextSpan(text: ' símbolos · '),
                        TextSpan(
                          text: '>',
                          style: EgeonEditorType.tag.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                        const TextSpan(text: ' comandos'),
                      ],
                    ),
                    style: EgeonType.caption.copyWith(
                      color: c.textMuted,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(
                maxHeight: EgeonEditorSize.paletteList,
              ),
              child: BlocBuilder<FilesPaletteCubit, FilesPaletteState>(
                builder: (context, state) {
                  if (state.length == 0) {
                    return Padding(
                      padding: const EdgeInsets.all(EgeonSpace.s4),
                      child: Text(
                        state.query.isEmpty ? '' : 'Nada encontrado.',
                        style: EgeonType.small.copyWith(color: c.textMuted),
                      ),
                    );
                  }
                  return ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(6),
                    itemCount: state.length,
                    itemBuilder: (context, i) => _Item(
                      key: ValueKey('palette-item-$i'),
                      selected: i == _selected,
                      onPressed: () => _pick(i, beside: besidePressed),
                      onHover: () => setState(() => _selected = i),
                      child: switch (state) {
                        PaletteFiles(:final items) => _FileLine(
                          item: items[i],
                          board: board,
                        ),
                        PaletteSymbols(:final symbols) => _SymbolLine(
                          symbols[i],
                        ),
                        PaletteCommands(:final commands) => _CommandLine(
                          commands[i],
                        ),
                      },
                    ),
                  );
                },
              ),
            ),
            Container(
              height: EgeonEditorSize.field,
              padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s4),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: EgeonColors.overlay6)),
              ),
              child: BlocBuilder<FilesPaletteCubit, FilesPaletteState>(
                builder: (context, state) => Row(
                  spacing: 14,
                  children: [
                    const _Hint('↵', 'abrir'),
                    if (state is PaletteFiles)
                      _Hint(usesCommandKey ? '⌘↵' : 'Ctrl+↵', 'abrir ao lado'),
                    if (state is PaletteSymbols &&
                        FilesActions.maybeOf(context)?.onQuote != null)
                      _Hint(
                        usesCommandKey ? '⌥↵' : 'Alt+↵',
                        'citar no composer',
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.keys, this.label);

  final String keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: keys,
            style: EgeonEditorType.tag.copyWith(color: c.textSecondary),
          ),
          TextSpan(text: ' $label'),
        ],
      ),
      style: EgeonType.caption.copyWith(
        color: c.textMuted,
        fontWeight: FontWeight.w400,
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.selected,
    required this.onPressed,
    required this.onHover,
    required this.child,
    super.key,
  });

  final bool selected;
  final VoidCallback onPressed;
  final VoidCallback onHover;
  final Widget child;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => onHover(),
    child: Pressable(
      onPressed: onPressed,
      canRequestFocus: false,
      builder: (context, s) => Container(
        height: EgeonEditorSize.paletteRow,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? EgeonColors.overlay6 : EgeonColors.clear,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: child,
      ),
    ),
  );
}

class _FileLine extends StatelessWidget {
  const _FileLine({required this.item, required this.board});

  final FoundFile item;
  final FilesBoard? board;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final path = item.path;
    final cut = path.lastIndexOf('/');
    final name = path.substring(cut + 1);
    final dir = cut < 0 ? '' : path.substring(0, cut);
    final hits = item.hits.toSet();
    final change = board?.changeOf(path);
    final mark = board?.markOf(path);
    List<TextSpan> marked(String text, int offset, TextStyle hit) => [
      for (var i = 0; i < text.length; i++)
        TextSpan(text: text[i], style: hits.contains(offset + i) ? hit : null),
    ];
    final hit = TextStyle(color: c.accent, fontWeight: FontWeight.w600);
    return Row(
      spacing: 10,
      children: [
        FileTypeIcon(path),
        Flexible(
          child: Text.rich(
            TextSpan(children: marked(name, cut + 1, hit)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.body.copyWith(color: c.textPrimary),
          ),
        ),
        if (dir.isNotEmpty)
          Flexible(
            child: Text.rich(
              TextSpan(children: marked(dir, 0, hit)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.monoMeta.copyWith(
                color: c.textMuted,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        const Spacer(),
        if (change != null)
          Text(
            '${change.node} · ${shortAgo(change.file.at)}',
            style: EgeonType.caption.copyWith(
              color: agentColor(c, change.node),
              fontWeight: FontWeight.w400,
            ),
          ),
        GitLetter(mark),
      ],
    );
  }
}

class _SymbolLine extends StatelessWidget {
  const _SymbolLine(this.symbol);

  final FileSymbol symbol;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Row(
      spacing: 10,
      children: [
        SizedBox(
          width: EgeonEditorSize.counter,
          child: Text(switch (symbol.kind) {
            SymbolKind.function || SymbolKind.method => 'ƒ',
            SymbolKind.class_ => 'C',
            SymbolKind.type => 'T',
            SymbolKind.const_ => 'K',
          }, style: EgeonEditorType.tag.copyWith(color: c.synType)),
        ),
        Expanded(
          child: Text(
            symbol.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.body.copyWith(color: c.textPrimary),
          ),
        ),
        Text(
          'L ${symbol.line}',
          style: EgeonType.monoMeta.copyWith(
            color: c.textMuted,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

class _CommandLine extends StatelessWidget {
  const _CommandLine(this.command);

  final PaletteCommand command;

  /// O atalho de cada comando, na plataforma.
  static String? _keys(PaletteCommand command) => switch (command) {
    PaletteCommand.save => editorShortcutLabel('S'),
    PaletteCommand.split => appShortcutLabel(r'\'),
    PaletteCommand.toggleSide => appShortcutLabel('E', shift: true),
    PaletteCommand.search => appShortcutLabel('F', shift: true),
    PaletteCommand.preview => appShortcutLabel('V', shift: true),
    PaletteCommand.closeTab ||
    PaletteCommand.history ||
    PaletteCommand.web => null,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Row(
      children: [
        Expanded(
          child: Text(
            command.label,
            style: EgeonType.body.copyWith(color: c.textPrimary),
          ),
        ),
        if (_keys(command) case final keys?)
          Text(
            keys,
            style: EgeonType.monoMeta.copyWith(
              color: c.textMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
      ],
    );
  }
}
