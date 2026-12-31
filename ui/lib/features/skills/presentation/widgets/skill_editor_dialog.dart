import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/skill_items.dart';
import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/dialog.dart' as eg;
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/text_area.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_document.dart';
import '../cubit/skill_document_cubit.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'skill_item_picker.dart';
import 'skill_markdown_editor.dart';
import 'skill_tiles.dart';
import 'skills_library_view.dart';

/// Cria (sem [name]) ou abre uma skill da biblioteca, com o item [figure]: o
/// dela ou, na nova, um que ninguém usa ainda. Completa com `true` se salvou ou apagou.
Future<bool> showSkillEditor(
  BuildContext context, {
  required SkillFigure figure,
  String? name,
}) async {
  final size = MediaQuery.sizeOf(context);
  final width = math.min(680.0, size.width - EgeonSpace.s16);
  final height = math.min(820.0, size.height - EgeonSpace.s12);
  final done = await showFormDialog<bool>(
    context,
    width: width,
    barrierColor: EgeonColors.veil,
    builder: (context, close) => BlocProvider(
      create: (_) => inject<SkillDocumentCubit>(name),
      child: BlocConsumer<SkillDocumentCubit, SkillDocumentState>(
        listener: (context, state) {
          if (state is SkillDocumentSaved || state is SkillDocumentDeleted) {
            close(true);
          }
        },
        builder: (context, state) => SkillEditorBody(
          state: state,
          isNew: name == null,
          figure: figure,
          width: width,
          height: height,
          onCancel: close,
        ),
      ),
    ),
  );
  return done ?? false;
}

/// O corpo do diálogo: o item, o nome e quando usar; onde vale; e os arquivos
/// da skill.
class SkillEditorBody extends StatelessWidget {
  const SkillEditorBody({
    required this.state,
    required this.isNew,
    required this.width,
    required this.height,
    required this.onCancel,
    required this.figure,
    super.key,
  });

  final SkillDocumentState state;
  final bool isNew;
  final SkillFigure figure;
  final double width;
  final double height;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return switch (state) {
      SkillDocumentLoading() => SkillSheet(
        label: 'Abrindo a skill…',
        width: width,
        height: height,
        children: [
          Text('Abrindo a skill…', style: skillTitle(context)),
          const Expanded(child: Center(child: Spinner())),
        ],
      ),
      SkillDocumentUnavailable(:final message) => eg.Dialog(
        title: 'Não deu para abrir a skill',
        width: 440,
        actions: [Button(label: 'OK', onPressed: onCancel)],
        child: Text(message, style: TextStyle(color: c.textSecondary)),
      ),
      SkillDocumentReady(:final document) ||
      SkillDocumentSaving(:final document) ||
      SkillDocumentRefused(:final document) ||
      SkillDocumentSaved(:final document) ||
      SkillDocumentDeleted(:final document) => _SkillForm(
        key: const ValueKey('skill-form'),
        document: document,
        isNew: isNew,
        figure: figure,
        width: width,
        height: height,
        saving: state is SkillDocumentSaving,
        error: switch (state) {
          SkillDocumentRefused(:final message) => message,
          _ => null,
        },
        onCancel: onCancel,
      ),
    };
  }
}

class _SkillForm extends StatefulWidget {
  const _SkillForm({
    required this.document,
    required this.isNew,
    required this.width,
    required this.height,
    required this.saving,
    required this.onCancel,
    required this.figure,
    this.error,
    super.key,
  });

  final SkillDocument document;
  final bool isNew;
  final SkillFigure figure;
  final double width;
  final double height;
  final bool saving;
  final String? error;
  final VoidCallback onCancel;

  @override
  State<_SkillForm> createState() => _SkillFormState();
}

class _SkillFormState extends State<_SkillForm> {
  late final _name = TextEditingController(text: widget.document.name);
  late final _description = TextEditingController(
    text: widget.document.description,
  );
  late var _global = widget.document.global;
  late var _figure = widget.figure;
  late final List<(String, TextEditingController)> _files = [
    for (final f in _ordered(widget.document.files))
      (f.path, SkillMarkdownController(text: f.text)),
  ];
  var _selected = 0;

  bool get _editable => widget.document.editable;

  /// O `SKILL.md` primeiro; sem ele (skill nova), um em branco.
  static List<SkillFile> _ordered(List<SkillFile> files) {
    final main = files.where((f) => f.path == SkillFile.main);
    return [
      main.isEmpty ? const SkillFile(SkillFile.main, '') : main.first,
      for (final f in files)
        if (f.path != SkillFile.main) f,
    ];
  }

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    for (final (_, controller) in _files) {
      controller.dispose();
    }
    super.dispose();
  }

  SkillDocument get _draft => SkillDocument(
    name: _name.text.trim(),
    description: _description.text.trim(),
    global: _global,
    files: [for (final (path, text) in _files) SkillFile(path, text.text)],
    // O automático de uma skill que já existe não se grava só por salvar.
    look: widget.isNew || _figure != widget.figure ? _figure.look : null,
  );

  Future<void> _pickItem() async {
    final picked = await showSkillItemPicker(context, current: _figure);
    if (picked != null && mounted) setState(() => _figure = picked);
  }

  Future<void> _addFile() async {
    final typed = await promptDialog(
      context,
      title: 'Novo arquivo da skill',
      message: 'O SKILL.md pode citar este arquivo pelo nome.',
      confirmLabel: 'Adicionar',
      placeholder: 'checklist.md',
    );
    final path = typed?.trim() ?? '';
    if (path.isEmpty || !mounted) return;
    final name = path.contains('.') ? path : '$path.md';
    final at = _files.indexWhere((f) => f.$1 == name);
    setState(() {
      if (at >= 0) {
        _selected = at;
        return;
      }
      _files.add((name, SkillMarkdownController()));
      _selected = _files.length - 1;
    });
  }

  void _removeFile(int index) {
    final (_, controller) = _files.removeAt(index);
    controller.dispose();
    setState(() => _selected = math.min(_selected, _files.length - 1));
  }

  Future<void> _delete() async {
    final cubit = context.read<SkillDocumentCubit>();
    final confirmed = await confirmSkillDelete(context, widget.document.name);
    if (confirmed) unawaited(cubit.delete(_draft));
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SkillDocumentCubit>();
    final title = !_editable
        ? widget.document.name
        : widget.isNew
        ? 'Nova skill'
        : 'Editar skill';
    final typed = _name.text.trim();
    return SkillSheet(
      label: title,
      width: widget.width,
      height: widget.height,
      children: [
        Text(title, style: skillTitle(context)),
        if (widget.error case final error?)
          NoticeBanner(tone: BannerTone.danger, child: Text(error)),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: EgeonSpace.s5,
          children: [
            _ItemButton(
              figure: _figure,
              onPressed: _editable ? () => unawaited(_pickItem()) : null,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  TextField(
                    key: const ValueKey('skill-name'),
                    controller: _name,
                    label: 'Nome',
                    mono: true,
                    enabled: _editable,
                    autofocus: widget.isNew,
                    placeholder: 'minha-skill',
                    hint:
                        'Minúsculas e hífen. Vira o comando '
                        '/${typed.isEmpty ? 'nome' : typed}.',
                  ),
                  TextArea(
                    key: const ValueKey('skill-description'),
                    controller: _description,
                    label: 'Quando usar',
                    // Uma linha, como o nome; a descrição longa cresce até três.
                    rows: 1,
                    maxRows: 3,
                    enabled: _editable,
                    hint:
                        'O agente lê só isto para decidir se carrega a '
                        'skill.',
                  ),
                ],
              ),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: EgeonSpace.s2,
          children: [
            Text(
              'Onde vale',
              style: EgeonType.small.copyWith(
                fontWeight: FontWeight.w500,
                color: EgeonColors.soft,
                decoration: TextDecoration.none,
              ),
            ),
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: _ScopeOption(
                    key: const ValueKey('skill-scope-global'),
                    title: 'Global',
                    text: 'Todos os agentes, em todas as bancadas',
                    selected: _global,
                    onSelected: _editable
                        ? () => setState(() => _global = true)
                        : null,
                  ),
                ),
                Expanded(
                  child: _ScopeOption(
                    key: const ValueKey('skill-scope-linked'),
                    title: 'Só onde eu adicionar',
                    text: 'Você leva para uma bancada ou um terminal',
                    selected: !_global,
                    onSelected: _editable
                        ? () => setState(() => _global = false)
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: EgeonSpace.s2,
            children: [
              SizedBox(
                height: _FileChip.height,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (var i = 0; i < _files.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: EgeonSpace.s1),
                        child: _FileChip(
                          key: ValueKey('skill-file-${_files[i].$1}'),
                          path: _files[i].$1,
                          selected: i == _selected,
                          onPressed: () => setState(() => _selected = i),
                          onRemove: _editable && i > 0
                              ? () => _removeFile(i)
                              : null,
                        ),
                      ),
                    if (_editable)
                      Tooltip(
                        message: 'Adicionar arquivo',
                        child: _FileChip(
                          key: const ValueKey('skill-add-file'),
                          path: '+',
                          selected: false,
                          onPressed: () => unawaited(_addFile()),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SkillMarkdownEditor(
                  key: ValueKey('skill-editor-${_files[_selected].$1}'),
                  controller: _files[_selected].$2,
                  readOnly: !_editable,
                ),
              ),
            ],
          ),
        ),
        Row(
          spacing: EgeonSpace.s2,
          children: [
            if (_editable && !widget.isNew)
              Button(
                key: const ValueKey('skill-delete'),
                label: 'Excluir',
                kind: ButtonKind.danger,
                flat: true,
                onPressed: widget.saving ? null : () => unawaited(_delete()),
              ),
            const Spacer(),
            Button(
              label: _editable ? 'Cancelar' : 'Fechar',
              kind: ButtonKind.ghost,
              flat: true,
              onPressed: widget.onCancel,
            ),
            if (_editable)
              Button(
                key: const ValueKey('skill-save'),
                label: 'Salvar skill',
                kind: ButtonKind.primary,
                flat: true,
                loading: widget.saving,
                onPressed: widget.saving || typed.isEmpty
                    ? null
                    : () => unawaited(cubit.save(_draft)),
              ),
          ],
        ),
      ],
    );
  }
}

/// O item da skill, com o lápis de trocar.
class _ItemButton extends StatelessWidget {
  const _ItemButton({required this.figure, required this.onPressed});

  final SkillFigure figure;
  final VoidCallback? onPressed;

  static const _pencil = 32.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: 'Trocar item',
      child: Pressable(
        key: const ValueKey('skill-item'),
        onPressed: onPressed,
        semanticLabel: 'Trocar item',
        builder: (context, state) => Stack(
          clipBehavior: Clip.none,
          children: [
            SkillItem(figure, size: 88),
            if (onPressed != null)
              Positioned(
                right: -6,
                bottom: -6,
                child: Container(
                  width: _pencil,
                  height: _pencil,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: state.hovered ? c.steelActive : c.steel,
                    border: Border.all(
                      color: c.carbon,
                      width: EgeonBorder.focus,
                    ),
                  ),
                  child: EgIcon(
                    EgIcons.edit,
                    size: EgIconSize.sm,
                    color: EgeonColors.soft,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Uma das opções de "Onde vale": a caixa inteira escolhe.
class _ScopeOption extends StatelessWidget {
  const _ScopeOption({
    required this.title,
    required this.text,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final String title;
  final String text;
  final bool selected;
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onSelected,
      builder: (context, state) => DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? c.accent.withValues(alpha: 0.08)
              : Color.alphaBlend(
                  state.hovered ? EgeonColors.overlay2 : EgeonColors.clear,
                  c.graphite,
                ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? c.accent.withValues(alpha: 0.5)
                : EgeonColors.overlay8,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: EgeonType.label.copyWith(color: c.textPrimary),
                    ),
                    const SizedBox(height: EgeonSpace.s05),
                    Text(
                      text,
                      style: EgeonType.caption.copyWith(
                        color: c.textSecondary,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A aba de um arquivo da skill.
class _FileChip extends StatelessWidget {
  const _FileChip({
    required this.path,
    required this.selected,
    required this.onPressed,
    this.onRemove,
    super.key,
  });

  final String path;
  final bool selected;
  final VoidCallback onPressed;
  final VoidCallback? onRemove;

  static const height = 28.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onPressed,
      builder: (context, state) => DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? c.steel
              : state.hovered
              ? EgeonColors.overlay6
              : EgeonColors.clear,
          borderRadius: BorderRadius.circular(7),
        ),
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  path,
                  style: EgeonType.monoMeta.copyWith(
                    fontWeight: FontWeight.w500,
                    color: selected ? c.textPrimary : c.textSecondary,
                  ),
                ),
                if (onRemove != null && (selected || state.hovered)) ...[
                  const SizedBox(width: EgeonSpace.s1),
                  Pressable(
                    key: ValueKey('skill-file-remove-$path'),
                    onPressed: onRemove,
                    semanticLabel: 'Tirar $path',
                    builder: (context, _) => EgIcon(
                      EgIcons.x,
                      size: EgIconSize.xs,
                      color: c.textSecondary,
                    ),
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
