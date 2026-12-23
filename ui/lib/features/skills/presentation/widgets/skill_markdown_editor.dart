import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/editable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';

/// O editor do arquivo da skill: markdown em mono.
class SkillMarkdownEditor extends StatefulWidget {
  const SkillMarkdownEditor({
    required this.controller,
    this.readOnly = false,
    super.key,
  });

  final TextEditingController controller;
  final bool readOnly;

  @override
  State<SkillMarkdownEditor> createState() => _SkillMarkdownEditorState();
}

class _SkillMarkdownEditorState extends State<SkillMarkdownEditor> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.code.copyWith(
      color: EgeonColors.soft,
      height: 20 / 13,
      decoration: TextDecoration.none,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.obsidian,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: EgeonColors.overlay8),
      ),
      // O clique no vazio abaixo do texto também põe o cursor no editor.
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _focus.requestFocus(),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(15),
          child: Editable(
            key: const ValueKey('skill-editor-body'),
            controller: widget.controller,
            focusNode: _focus,
            style: style,
            readOnly: widget.readOnly,
            maxLines: null,
            minLines: 20,
            cursorColor: c.accent,
            selectionColor: c.accentSoft,
          ),
        ),
      ),
    );
  }
}

/// O texto do arquivo com as cores do editor: as linhas `---` e as chaves do
/// cabeçalho (`name:`) do SKILL.md e o `código` em linha.
class SkillMarkdownController extends TextEditingController {
  SkillMarkdownController({super.text});

  static final _code = RegExp('`[^`\n]*`');
  static final _key = RegExp(r'^[a-z_-]+:');

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    required bool withComposing,
    TextStyle? style,
  }) {
    // Compondo (acento, IME), o sublinhado da composição vale mais que a cor.
    if (withComposing && value.isComposingRangeValid) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final c = context.eg;
    final spans = <InlineSpan>[];
    var front = false;
    final lines = text.split('\n');
    for (final (i, line) in lines.indexed) {
      if (i > 0) spans.add(const TextSpan(text: '\n'));
      if (line.trim() == '---') {
        // O cabeçalho abre na primeira linha e fecha no `---` seguinte.
        front = i == 0;
        spans.add(
          TextSpan(
            text: line,
            style: TextStyle(color: c.textMuted),
          ),
        );
        continue;
      }
      if (front) {
        final key = _key.firstMatch(line);
        if (key != null) {
          spans
            ..add(
              TextSpan(
                text: key.group(0),
                style: TextStyle(color: c.accent),
              ),
            )
            ..add(TextSpan(text: line.substring(key.end)));
          continue;
        }
      }
      var at = 0;
      for (final m in _code.allMatches(line)) {
        if (m.start > at) {
          spans.add(TextSpan(text: line.substring(at, m.start)));
        }
        spans.add(
          TextSpan(
            text: m.group(0),
            style: TextStyle(color: c.idJade),
          ),
        );
        at = m.end;
      }
      if (at < line.length) spans.add(TextSpan(text: line.substring(at)));
    }
    return TextSpan(style: style, children: spans);
  }
}
