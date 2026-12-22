import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/icon_button.dart';
import '../../../../../commons/widgets/eg/kbd.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/form_kit.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';

/// Quantas regras o texto tem: uma por linha escrita.
int ruleCount(String? rules) =>
    (rules ?? '').split('\n').where((line) => line.trim().isNotEmpty).length;

/// [rules] com [added] no fim.
String withRules(String rules, String added) {
  final more = added.trim();
  if (more.isEmpty) return rules;
  return rules.trim().isEmpty ? more : '${rules.trimRight()}\n$more';
}

/// As regras do agente em lista, uma por linha do texto que o core guarda. As
/// linhas em branco do texto ficam nele, só não aparecem. Clicar numa regra a
/// edita; o campo de baixo acrescenta, e o que se cola nele com várias linhas
/// vira várias regras.
class RulesField extends StatefulWidget {
  const RulesField({
    required this.rules,
    required this.draft,
    required this.onChanged,
    super.key,
  });

  final String rules;

  /// A regra sendo escrita. É de quem monta o formulário, para confirmar sem
  /// o Enter não a perder.
  final TextEditingController draft;
  final ValueChanged<String> onChanged;

  @override
  State<RulesField> createState() => _RulesFieldState();
}

class _RulesFieldState extends State<RulesField> {
  final _edit = TextEditingController();
  final _focus = FocusNode();

  /// As linhas do texto. O id não muda quando outra sai: apertar o mouse numa
  /// regra tira o foco da que está em edição, que some se ficou vazia, e o
  /// soltar tem de valer para a regra apertada, não para a que subiu no lugar.
  late List<({int id, String text})> _rows = _split(widget.rules);
  var _nextId = 0;

  /// A regra em edição, e o texto dela antes.
  int? _editing;
  var _before = '';

  /// O último texto que saiu daqui: outro qualquer veio de fora (trocar de
  /// CLI), e a edição aberta não vale mais.
  late String _sent = widget.rules;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _finish();
    });
  }

  @override
  void didUpdateWidget(RulesField old) {
    super.didUpdateWidget(old);
    if (widget.rules == _sent) return;
    _sent = widget.rules;
    _rows = _split(widget.rules);
    _editing = null;
  }

  @override
  void dispose() {
    _edit.dispose();
    _focus.dispose();
    super.dispose();
  }

  List<({int id, String text})> _split(String rules) => [
    for (final text in rules.split('\n')) (id: _nextId++, text: text),
  ];

  void _change(List<({int id, String text})> rows) {
    setState(() => _rows = rows);
    _sent = [for (final row in rows) row.text].join('\n');
    widget.onChanged(_sent);
  }

  void _write(int id, String text) => _change([
    for (final row in _rows) row.id == id ? (id: id, text: text) : row,
  ]);

  void _open(({int id, String text}) row) {
    _edit.text = _before = row.text;
    setState(() => _editing = row.id);
  }

  void _finish() {
    final id = _editing;
    if (id == null || !mounted) return;
    setState(() => _editing = null);
    if (_edit.text.trim().isEmpty) _drop(id);
  }

  void _cancel() {
    _write(_editing!, _before);
    setState(() => _editing = null);
  }

  void _drop(int id) => _change([
    for (final row in _rows)
      if (row.id != id) row,
  ]);

  void _add() {
    final added = widget.draft.text.trim();
    if (added.isEmpty) return;
    final last = _rows.lastIndexWhere((row) => row.text.trim().isNotEmpty);
    _change([..._rows.take(last + 1), ..._split(added)]);
    widget.draft.clear();
  }

  /// O Enter fecha a regra em vez de quebrar a linha; no meio de uma
  /// composição (acento, IME) ele é do teclado.
  KeyEventResult Function(KeyEvent) _onEnter(
    TextEditingController field,
    VoidCallback run,
  ) => (event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.enter ||
        field.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    run();
    return KeyEventResult.handled;
  };

  /// Esc desfaz só a regra em edição; a tecla não sobe, senão fechava o
  /// formulário inteiro.
  KeyEventResult _onEditKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        !_edit.value.composing.isValid) {
      _cancel();
      return KeyEventResult.handled;
    }
    return _onEnter(_edit, _finish)(event);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in _rows)
          if (row.id == _editing)
            Padding(
              key: ValueKey('rule-${row.id}'),
              padding: const EdgeInsets.only(bottom: 6),
              child: FormTextField(
                key: const ValueKey('rule-edit'),
                controller: _edit,
                focusNode: _focus,
                autofocus: true,
                minLines: 1,
                maxLines: 8,
                onChanged: (text) => _write(row.id, text.replaceAll('\n', ' ')),
                onKeyEvent: _onEditKey,
              ),
            )
          else if (row.text.trim().isNotEmpty)
            Padding(
              key: ValueKey('rule-${row.id}'),
              padding: const EdgeInsets.only(bottom: 6),
              child: _Rule(
                text: row.text,
                onEdit: () => _open(row),
                onDrop: () => _drop(row.id),
              ),
            ),
        Stack(
          alignment: Alignment.centerRight,
          children: [
            FormTextField(
              key: const ValueKey('rule-new'),
              controller: widget.draft,
              placeholder: 'Escreva uma regra nova e aperte Enter',
              minLines: 1,
              maxLines: 8,
              onKeyEvent: _onEnter(widget.draft, _add),
            ),
            ListenableBuilder(
              listenable: widget.draft,
              builder: (context, _) => widget.draft.text.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.only(right: EgeonSpace.s2),
                      child: IgnorePointer(child: Kbd('↵ Enter')),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.text, required this.onEdit, required this.onDrop});

  final String text;
  final VoidCallback onEdit;
  final VoidCallback onDrop;

  /// O marcador que o texto já traz (`- `): a lista desenha o dela.
  static final _bullet = RegExp(r'^\s*[-*•]\s+');

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.small.copyWith(
      height: 20 / 13,
      color: c.textPrimary,
      decoration: TextDecoration.none,
    );
    return Pressable(
      onPressed: onEdit,
      semanticLabel: 'Editar regra: $text',
      builder: (context, state) => Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
        decoration: BoxDecoration(
          color: c.obsidian,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          border: Border.all(color: state.hovered ? c.lineHover : c.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('•', style: style.copyWith(color: c.accent)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(text.replaceFirst(_bullet, ''), style: style),
              ),
            ),
            const SizedBox(width: EgeonSpace.s2),
            IconButton(
              icon: EgIcons.x,
              tooltip: 'Tirar regra',
              compact: true,
              onPressed: onDrop,
            ),
          ],
        ),
      ),
    );
  }
}
