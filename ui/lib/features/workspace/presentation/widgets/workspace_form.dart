import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/path_names.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/framed_dialog.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/adapters/path_picker.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/workspace_draft.dart';
import '../../domain/errors/workspace_error.dart';
import '../cubit/workspace_folders_cubit.dart';
import 'workspace_icon_button.dart';
import 'workspace_multis.dart';
import 'workspace_projects.dart';

/// O formulário de criar ou editar um workspace: nome, imagem, as pastas (cada
/// uma vira um projeto) e os multi-projetos. Devolve o rascunho, ou `null`. Sem
/// [workspaceId], cria.
Future<WorkspaceDraft?> showWorkspaceForm(
  BuildContext context, {
  required WorkspaceDraft initial,
  required String? workspaceId,
  required PathPicker picker,
  required Future<String> Function(List<String> folders) suggestName,
}) => showFormDialog<WorkspaceDraft>(
  context,
  builder: (_, close) => BlocProvider(
    create: (_) =>
        inject<WorkspaceFoldersCubit>(workspaceId)..read(initial.folders),
    child: _FormBody(
      initial: initial,
      editing: workspaceId != null,
      picker: picker,
      suggestName: suggestName,
      close: close,
    ),
  ),
);

class _FormBody extends StatefulWidget {
  const _FormBody({
    required this.initial,
    required this.editing,
    required this.picker,
    required this.suggestName,
    required this.close,
  });

  final WorkspaceDraft initial;
  final bool editing;
  final PathPicker picker;
  final Future<String> Function(List<String> folders) suggestName;
  final void Function([WorkspaceDraft? result]) close;

  @override
  State<_FormBody> createState() => _FormBodyState();
}

class _FormBodyState extends State<_FormBody> {
  late final _name = TextEditingController(text: widget.initial.name);
  late List<String> _folders = [...widget.initial.folders];
  late List<MultiDraft> _multis = [...widget.initial.multis];
  int? _openMulti;
  String? _iconSource;
  bool _clearIcon = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final path = await widget.picker.image();
    if (path == null || !mounted) return;
    setState(() {
      _iconSource = path;
      _clearIcon = false;
    });
  }

  void _dropImage() => setState(() {
    _iconSource = null;
    _clearIcon = widget.initial.icon != null;
  });

  Future<void> _addFolders() async {
    final picked = await widget.picker.folders(prompt: 'Adicionar');
    if (!mounted) return;
    setState(() {
      for (final path in picked) {
        final clean = path.length > 1
            ? path.replaceAll(RegExp(r'/+$'), '')
            : path;
        if (!_folders.contains(clean)) _folders.add(clean);
      }
    });
    unawaited(context.read<WorkspaceFoldersCubit>().read(_folders));
  }

  void _removeFolder(String folder) => setState(() {
    _folders = [
      for (final f in _folders)
        if (f != folder) f,
    ];
    // A pasta que saiu sai também dos conjuntos: multi-projeto aponta para
    // projeto deste workspace, e ela deixou de ser.
    _multis = [
      for (final m in _multis)
        m.copyWith(
          folders: [
            for (final f in m.folders)
              if (f != folder) f,
          ],
        ),
    ];
  });

  void _toggleMulti(int index) {
    final leaving = _openMulti;
    setState(() => _openMulti = leaving == index ? null : index);
    if (leaving != null) unawaited(_nameMulti(leaving));
  }

  void _newMulti() {
    final leaving = _openMulti;
    setState(() {
      _multis = [..._multis, const MultiDraft(name: '')];
      _openMulti = _multis.length - 1;
    });
    if (leaving != null) unawaited(_nameMulti(leaving));
  }

  void _removeMulti(int index) => setState(() {
    _multis = [..._multis]..removeAt(index);
    _openMulti = switch (_openMulti) {
      final open? when open == index => null,
      final open? when open > index => open - 1,
      final open => open,
    };
  });

  /// O novo que ficou sem nome ganha na lista o que o core daria ao salvar.
  Future<void> _nameMulti(int index) async {
    final multi = _multis[index];
    if (multi.id != null || multi.name.isNotEmpty || multi.folders.isEmpty) {
      return;
    }
    try {
      final name = await widget.suggestName(multi.folders);
      if (!mounted) return;
      setState(
        () => _multis = [
          for (final m in _multis)
            identical(m, multi) ? m.copyWith(name: name) : m,
        ],
      );
    } on WorkspaceError {
      // Fica sem nome, e o core o dá ao salvar.
    }
  }

  String? _savedName(MultiDraft multi) => widget.initial.multis
      .where((m) => m.id != null && m.id == multi.id)
      .firstOrNull
      ?.name;

  /// O multi-projeto sem projeto marcado não junta nada: não dá para salvar.
  bool get _hasEmptyMulti => _multis.any((m) => m.folders.isEmpty);

  /// O workspace que já estava sem pasta (criado só com nome, ou que perdeu o
  /// último projeto pela barra lateral) continua trocando de nome e de imagem.
  bool get _missingFolder =>
      _folders.isEmpty &&
      (!widget.editing || widget.initial.folders.isNotEmpty);

  bool get _canSave =>
      _name.text.trim().isNotEmpty && !_missingFolder && !_hasEmptyMulti;

  void _save() {
    if (!_canSave) return;
    widget.close(
      WorkspaceDraft(
        name: _name.text.trim(),
        icon: widget.initial.icon,
        folders: _folders,
        multis: _multis,
        iconSource: _iconSource,
        clearIcon: _clearIcon && _iconSource == null,
      ),
    );
  }

  String? get _iconPath =>
      _iconSource ?? (_clearIcon ? null : widget.initial.icon);

  String _footer() {
    if (_hasEmptyMulti) return 'Marque os projetos do multi-projeto.';
    if (widget.editing && _missingFolder) {
      return 'Adicione ao menos uma pasta para salvar.';
    }
    if (widget.editing) return 'As bancadas abertas não mudam.';
    return _iconPath == null
        ? 'Sem imagem, o workspace usa a inicial do nome.'
        : '';
  }

  @override
  Widget build(BuildContext context) {
    final known = context.watch<WorkspaceFoldersCubit>().state.known;
    return ListenableBuilder(
      listenable: _name,
      builder: (context, _) => FramedDialog(
        title: widget.editing ? 'Editar workspace' : 'Novo workspace',
        subtitle: const TextSpan(
          text:
              'Um workspace junta as pastas de uma frente de trabalho. Cada '
              'pasta vira um projeto.',
        ),
        footer: _footer(),
        actions: [
          Button(
            label: 'Cancelar',
            kind: ButtonKind.ghost,
            onPressed: widget.close,
          ),
          Button(
            label: widget.editing ? 'Salvar' : 'Criar workspace',
            kind: ButtonKind.primary,
            onPressed: _canSave ? _save : null,
          ),
        ],
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: EgeonSpace.s6,
            vertical: 18,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  WorkspaceIconButton(
                    name: _name.text,
                    iconPath: _iconPath,
                    onPick: _pickImage,
                    onClear: _dropImage,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('workspace-name'),
                      controller: _name,
                      label: 'Nome',
                      placeholder: 'Ex.: AGROS, Freelas, Pessoal',
                      autofocus: true,
                      onSubmitted: (_) => _save(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: EgeonSpace.s4),
              WorkspaceProjects(
                folders: _folders,
                known: known,
                onAdd: _addFolders,
                onRemove: _removeFolder,
              ),
              const SizedBox(height: EgeonSpace.s4),
              WorkspaceMultis(
                multis: _multis,
                open: _openMulti,
                folders: _folders,
                nameOf: (f) => known[f]?.name ?? lastPathComponent(f),
                savedName: _savedName,
                onToggle: _toggleMulti,
                onChanged: (i, multi) =>
                    setState(() => _multis = [..._multis]..[i] = multi),
                onRemove: _removeMulti,
                onNew: _newMulti,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
