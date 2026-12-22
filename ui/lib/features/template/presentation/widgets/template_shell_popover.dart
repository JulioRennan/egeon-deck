import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/template_board.dart';

/// O que se digitou nos campos de um terminal do template.
typedef ShellFields = ({String name, String command, String folder});

/// Os campos de um terminal comum do template, sob o card dele. Não tem botão:
/// fechar (Enter, Esc ou clique fora) entrega o que mudou em [onDone].
Layer showTemplateShell(
  BuildContext context, {
  required Rect anchor,
  required TemplateNode node,
  required ValueChanged<ShellFields> onDone,
  required VoidCallback onClosed,
}) {
  // Sem nome dado, o campo abre vazio: o nome sai do comando.
  final unnamed =
      node.command == null && RegExp(r'^sh(-\d+)?$').hasMatch(node.id);
  final ShellFields before = (
    name: unnamed ? '' : node.id,
    command: node.command ?? '',
    folder: node.folder ?? '',
  );
  var now = before;
  return showPopover(
    context,
    anchor: anchor,
    gap: 10,
    width: 236,
    padding: const EdgeInsets.all(EgeonSpace.s3),
    onClosed: () {
      if (now != before) onDone(now);
      onClosed();
    },
    builder: (context, close) => _Fields(
      initial: before,
      onChanged: (fields) => now = fields,
      onSubmitted: close,
    ),
  );
}

class _Fields extends StatefulWidget {
  const _Fields({
    required this.initial,
    required this.onChanged,
    required this.onSubmitted,
  });

  final ShellFields initial;
  final ValueChanged<ShellFields> onChanged;
  final VoidCallback onSubmitted;

  @override
  State<_Fields> createState() => _FieldsState();
}

class _FieldsState extends State<_Fields> {
  late var _now = widget.initial;

  void _set(ShellFields fields) {
    _now = fields;
    widget.onChanged(fields);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Text(
        'Terminal',
        style: EgeonType.small.copyWith(
          fontWeight: FontWeight.w600,
          color: context.eg.textPrimary,
          decoration: TextDecoration.none,
        ),
      ),
      TextField(
        key: const ValueKey('template-shell-name'),
        label: 'Nome',
        initialValue: widget.initial.name,
        placeholder: 'sai do comando',
        mono: true,
        onChanged: (text) =>
            _set((name: text, command: _now.command, folder: _now.folder)),
        onSubmitted: (_) => widget.onSubmitted(),
      ),
      TextField(
        key: const ValueKey('template-shell-command'),
        label: 'Comando',
        initialValue: widget.initial.command,
        placeholder: 'vazio, só o shell',
        mono: true,
        autofocus: true,
        onChanged: (text) =>
            _set((name: _now.name, command: text, folder: _now.folder)),
        onSubmitted: (_) => widget.onSubmitted(),
      ),
      TextField(
        key: const ValueKey('template-shell-folder'),
        label: 'Pasta',
        initialValue: widget.initial.folder,
        placeholder: 'a da bancada',
        mono: true,
        onChanged: (text) =>
            _set((name: _now.name, command: _now.command, folder: text)),
        onSubmitted: (_) => widget.onSubmitted(),
      ),
    ],
  );
}
