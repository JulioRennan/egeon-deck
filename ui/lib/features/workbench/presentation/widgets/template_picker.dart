import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/form_dialog.dart';
import '../../domain/entities/bench_template.dart';
import 'template_pick_list.dart';

const _listHeight = 180.0;

/// De qual template a bancada nova nasce; o primeiro vem marcado e o Enter
/// cria. `null` se cancelou. [templates] não pode vir vazio.
Future<String?> showTemplatePicker(
  BuildContext context, {
  required List<BenchTemplate> templates,
}) => showFormDialog<String>(
  context,
  builder: (_, close) => _Body(templates: templates, close: close),
);

class _Body extends StatefulWidget {
  const _Body({required this.templates, required this.close});

  final List<BenchTemplate> templates;
  final void Function([String? result]) close;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late var _chosen = widget.templates.first.name;

  @override
  Widget build(BuildContext context) => FormDialogBody(
    title: 'Escolher template',
    actions: [
      FormDialogButton('Cancelar', onTap: widget.close),
      FormDialogButton(
        'Criar',
        primary: true,
        onTap: () => widget.close(_chosen),
      ),
    ],
    // O teclado vem da janela de projetos: o Enter segue valendo aqui. Num
    // botão ou numa linha com o foco, é dela que ele é.
    child: Focus(
      autofocus: true,
      onKeyEvent: (_, event) {
        final enter =
            event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter;
        if (!enter || event is! KeyDownEvent) return KeyEventResult.ignored;
        widget.close(_chosen);
        return KeyEventResult.handled;
      },
      child: TemplatePickList(
        templates: widget.templates,
        chosen: _chosen,
        offersEmpty: false,
        height: _listHeight,
        onChoose: (name) => setState(() => _chosen = name!),
      ),
    ),
  );
}
