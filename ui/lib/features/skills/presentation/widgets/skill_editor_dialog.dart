import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/dialog.dart' as eg;
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/radio.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/text_area.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/skill_document.dart';
import '../cubit/skill_document_cubit.dart';
import 'skill_markdown_editor.dart';

/// Cria (sem [name]) ou abre uma skill da biblioteca. As importadas e as do
/// repositório abrem só para ler. Completa com `true` se salvou ou apagou.
Future<bool> showSkillEditor(
  BuildContext context, {
  String? name,
  String? benchName,
}) async {
  final size = MediaQuery.sizeOf(context);
  final width = math.min(1100.0, size.width - EgeonSpace.s16);
  // 780 de janela, como no design, tirando o título e o pé do diálogo.
  final height = math.min(628.0, size.height - 216);
  final done = await showFormDialog<bool>(
    context,
    width: width,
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
          benchName: benchName,
          width: width,
          height: math.max(height, 240),
          onCancel: close,
        ),
      ),
    ),
  );
  return done ?? false;
}

/// O corpo do diálogo: à esquerda nome, quando usar e onde vale; à direita os
/// arquivos da skill. O rodapé diz como cada CLI recebe.
class SkillEditorBody extends StatelessWidget {
  const SkillEditorBody({
    required this.state,
    required this.isNew,
    required this.width,
    required this.height,
    required this.onCancel,
    this.benchName,
    super.key,
  });

  final SkillDocumentState state;
  final bool isNew;
  final String? benchName;
  final double width;
  final double height;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return switch (state) {
      SkillDocumentLoading() => eg.Dialog(
        title: 'Abrindo a skill…',
        width: width,
        child: SizedBox(
          height: height,
          child: const Center(child: Spinner()),
        ),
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
        benchName: benchName,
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
    this.benchName,
    this.error,
    super.key,
  });

  final SkillDocument document;
  final bool isNew;
  final String? benchName;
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
  );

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
    final confirmed = await confirmDialog(
      context,
      title: 'Apagar a skill "${widget.document.name}"?',
      message: 'Ela sai da biblioteca e de todas as bancadas e terminais.',
      confirmLabel: 'Apagar',
      destructive: true,
    );
    if (confirmed) unawaited(cubit.delete(_draft));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cubit = context.read<SkillDocumentCubit>();
    final hint = EgeonType.caption.copyWith(
      color: c.textSecondary,
      fontWeight: FontWeight.w400,
    );
    final title = !_editable
        ? widget.document.name
        : widget.isNew
        ? 'Nova skill'
        : 'Editar skill';
    final typed = _name.text.trim();
    return eg.Dialog(
      title: title,
      width: widget.width,
      actions: [
        Expanded(
          child: Text(
            _editable
                ? 'Claude Code usa a skill de forma nativa. Codex e Gemini '
                      'recebem um índice nas instruções do terminal.'
                : 'Só leitura: esta skill vem de fora da biblioteca do Egeon.',
            style: hint,
          ),
        ),
        if (_editable && !widget.isNew)
          Button(
            key: const ValueKey('skill-delete'),
            label: 'Apagar',
            icon: EgIcons.trash,
            kind: ButtonKind.danger,
            onPressed: widget.saving ? null : () => unawaited(_delete()),
          ),
        Button(
          label: _editable ? 'Cancelar' : 'Fechar',
          kind: ButtonKind.ghost,
          onPressed: widget.onCancel,
        ),
        if (_editable)
          Button(
            key: const ValueKey('skill-save'),
            label: 'Salvar skill',
            kind: ButtonKind.primary,
            loading: widget.saving,
            onPressed: widget.saving || typed.isEmpty
                ? null
                : () => unawaited(cubit.save(_draft)),
          ),
      ],
      child: SizedBox(
        height: widget.height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 400,
              child: ListView(
                children: [
                  if (widget.benchName != null && widget.isNew)
                    Padding(
                      padding: const EdgeInsets.only(bottom: EgeonSpace.s4),
                      child: Text.rich(
                        TextSpan(
                          style: hint,
                          children: [
                            const TextSpan(
                              text:
                                  'Entra na biblioteca. Aberta a partir da '
                                  'bancada ',
                            ),
                            TextSpan(
                              text: widget.benchName,
                              style: TextStyle(color: c.accent),
                            ),
                            const TextSpan(text: '.'),
                          ],
                        ),
                      ),
                    ),
                  if (widget.error case final error?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: EgeonSpace.s4),
                      child: NoticeBanner(
                        tone: BannerTone.danger,
                        child: Text(error),
                      ),
                    ),
                  TextField(
                    key: const ValueKey('skill-name'),
                    controller: _name,
                    label: 'Nome',
                    mono: true,
                    enabled: _editable,
                    autofocus: widget.isNew,
                    placeholder: 'minha-skill',
                    hint:
                        'Minúsculas e hífen. Vira a pasta e o comando '
                        '/${typed.isEmpty ? 'nome' : typed}.',
                  ),
                  const SizedBox(height: EgeonSpace.s4),
                  TextArea(
                    key: const ValueKey('skill-description'),
                    controller: _description,
                    label: 'Quando usar',
                    rows: 3,
                    enabled: _editable,
                    hint:
                        'O agente lê só isto para decidir se carrega a skill. '
                        'Diga em que situação ela serve.',
                  ),
                  const SizedBox(height: EgeonSpace.s4),
                  Text(
                    'Onde vale',
                    style: EgeonType.label.copyWith(color: c.textPrimary),
                  ),
                  const SizedBox(height: EgeonSpace.s2),
                  _ScopeOption(
                    key: const ValueKey('skill-scope-global'),
                    title: 'Global',
                    text:
                        'Todos os agentes, em todas as bancadas. Dá para '
                        'desligar numa bancada ou num terminal depois.',
                    selected: _global,
                    onSelected: _editable
                        ? () => setState(() => _global = true)
                        : null,
                  ),
                  const SizedBox(height: EgeonSpace.s2),
                  _ScopeOption(
                    key: const ValueKey('skill-scope-linked'),
                    title: 'Só onde eu adicionar',
                    text:
                        'Fica na biblioteca. Você leva para uma bancada ou '
                        'para um terminal pelo painel Nesta bancada ou '
                        'arrastando para o card.',
                    selected: !_global,
                    onSelected: _editable
                        ? () => setState(() => _global = false)
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(width: EgeonSpace.s8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: EgeonSpace.s6 + EgeonSpace.s1,
                    child: Row(
                      children: [
                        for (var i = 0; i < _files.length; i++) ...[
                          _FileChip(
                            key: ValueKey('skill-file-${_files[i].$1}'),
                            path: _files[i].$1,
                            selected: i == _selected,
                            onPressed: () => setState(() => _selected = i),
                            onRemove: _editable && i > 0
                                ? () => _removeFile(i)
                                : null,
                          ),
                          const SizedBox(width: EgeonSpace.s1),
                        ],
                        if (_editable)
                          Button(
                            key: const ValueKey('skill-add-file'),
                            label: '+ arquivo',
                            kind: ButtonKind.ghost,
                            size: ButtonSize.sm,
                            onPressed: () => unawaited(_addFile()),
                          ),
                        const Spacer(),
                        Text('Markdown', style: hint),
                      ],
                    ),
                  ),
                  const SizedBox(height: EgeonSpace.s2),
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
          color: selected ? c.accentSoft : c.graphite,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          border: Border.all(color: selected ? c.accent : c.line),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: EgeonSpace.s3 + 2,
            vertical: EgeonSpace.s3,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Radio(checked: selected, onSelected: onSelected),
              const SizedBox(width: EgeonSpace.s3),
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

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onPressed,
      builder: (context, state) => DecoratedBox(
        decoration: BoxDecoration(
          color: selected || state.hovered ? c.steel : EgeonColors.clear,
          borderRadius: BorderRadius.circular(EgeonRadius.sm),
        ),
        child: SizedBox(
          height: EgeonSpace.s6,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  path,
                  style: EgeonType.monoMeta.copyWith(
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
                      size: EgeonSize.iconSm - 2,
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
