import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../commons/utils/path_names.dart';
import '../../../../../commons/widgets/eg/button.dart';
import '../../../../../commons/widgets/eg/checkbox.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/framed_dialog.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/eg/text_field.dart';
import '../../../../../commons/widgets/form_dialog.dart';
import '../../../../../core/adapters/injector.dart';
import '../../../../../core/adapters/path_picker.dart';
import '../../../../../core/domain/entities/workbench_node.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import '../../domain/entities/node_form_submit.dart';
import '../../domain/entities/node_form_view.dart';
import '../../domain/errors/agent_error.dart';
import '../cubit/node_form_cubit.dart';
import '../cubit/shell_name_cubit.dart';

/// O formulário do terminal comum: o comando, o nome e a pasta. Sem [nodeId],
/// cria (em [frame], ou no primeiro lugar livre de [visible]); com, configura o
/// nó. [root] é a pasta da bancada. Devolve o id final, ou nulo se cancelou.
Future<String?> showShellForm(
  BuildContext context, {
  required String workbenchId,
  required String benchName,
  required String root,
  String? nodeId,
  Rect? frame,
  Rect? visible,
}) {
  final target = (
    workbenchId: workbenchId,
    nodeId: nodeId,
    frame: frame,
    visible: visible,
  );
  return showFormDialog<String>(
    context,
    builder: (_, close) => MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => inject<NodeFormCubit>(target)),
        BlocProvider(create: (_) => inject<ShellNameCubit>(target)),
      ],
      child: _ShellFormBody(benchName: benchName, root: root, close: close),
    ),
  );
}

class _ShellFormBody extends StatefulWidget {
  const _ShellFormBody({
    required this.benchName,
    required this.root,
    required this.close,
  });

  final String benchName;
  final String root;
  final void Function([String? nodeId]) close;

  @override
  State<_ShellFormBody> createState() => _ShellFormBodyState();
}

class _ShellFormBodyState extends State<_ShellFormBody> {
  final _command = TextEditingController();
  final _name = TextEditingController();
  var _folder = '';
  var _saveComponent = false;

  NodeFormCubit get _cubit => context.read<NodeFormCubit>();

  @override
  void dispose() {
    _command.dispose();
    _name.dispose();
    super.dispose();
  }

  void _onState(BuildContext context, NodeFormState state) {
    switch (state) {
      case NodeFormLoaded(:final template):
        // Terminal novo: o core abre o formulário com os campos de um agente, e
        // daqui só a pasta (a raiz) serve.
        if (_cubit.editing) {
          _command.text = template.cmd ?? '';
          _name.text = template.name;
        }
        setState(() => _folder = template.cwd ?? '');
        _readName();
      case NodeFormFolderAdded(:final folder):
        setState(() => _folder = folder);
      case NodeFormDone(:final nodeId):
        widget.close(nodeId);
      case NodeFormOpening() ||
          NodeFormUnavailable() ||
          NodeFormSwitched() ||
          NodeFormSaving() ||
          NodeFormRefused():
        break;
    }
  }

  void _readName() => unawaited(
    context.read<ShellNameCubit>().read(
      name: _name.text,
      command: _command.text,
    ),
  );

  void _typed(String _) {
    setState(() {});
    _readName();
  }

  Future<void> _addFolder() async {
    final path = await inject<PathPicker>().folder(
      prompt: 'Usar esta pasta',
      initialDirectory: widget.root,
    );
    if (path != null && mounted) await _cubit.addFolder(path);
  }

  void _confirm() => unawaited(
    _cubit.confirm(
      FormFields(
        name: _name.text,
        kind: NodeKind.shell,
        cwd: _folder,
        cmd: _command.text,
      ),
      saveComponent: _saveComponent,
    ),
  );

  /// A pasta de fora da bancada já vem inteira do core.
  String get _where => _folder.isEmpty
      ? widget.root
      : looksLikePath(_folder)
      ? _folder
      : '${widget.root}/$_folder';

  String get _footer {
    final command = _command.text.trim();
    final place = _folder.isEmpty ? 'na raiz da bancada' : 'em $_folder/';
    return command.isEmpty
        ? 'Sem comando, abre um zsh $place'
        : 'Roda $command $place';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return BlocConsumer<NodeFormCubit, NodeFormState>(
      listener: _onState,
      builder: (context, state) {
        final ready = state is NodeFormOpen && state is! NodeFormSaving;
        return FramedDialog(
          title: _cubit.editing
              ? 'Configurar ${_cubit.target.nodeId}'
              : 'Novo terminal comum',
          subtitle: TextSpan(
            children: [
              const TextSpan(text: 'Um shell na bancada '),
              TextSpan(
                text: widget.benchName,
                style: TextStyle(color: c.accent),
              ),
              const TextSpan(
                text: ', sem agente: servidor de dev, testes, logs.',
              ),
            ],
          ),
          leading: const _Glyph(),
          footer: _footer,
          actions: [
            Button(
              label: 'Cancelar',
              kind: ButtonKind.ghost,
              onPressed: widget.close,
            ),
            Button(
              label: _cubit.editing ? 'Aplicar' : 'Criar terminal',
              kind: ButtonKind.primary,
              onPressed: ready ? _confirm : null,
            ),
          ],
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: EgeonSpace.s6,
              vertical: 18,
            ),
            child: switch (state) {
              NodeFormUnavailable(:final error) => _ErrorText(error),
              NodeFormOpening() || NodeFormDone() => const SizedBox(
                height: 80,
                width: double.infinity,
              ),
              NodeFormOpen() => _fields(state, ready: ready),
            },
          ),
        );
      },
    );
  }

  Widget _fields(NodeFormOpen open, {required bool ready}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Block(
        number: 1,
        title: 'O que roda',
        hint: 'vazio abre o zsh',
        children: [
          TextField(
            key: const ValueKey('shell-command'),
            controller: _command,
            label: 'Comando',
            placeholder: 'ex.: npm run dev',
            mono: true,
            autofocus: true,
            onChanged: _typed,
            onSubmitted: ready ? (_) => _confirm() : null,
          ),
          Text(
            'O comando volta sozinho quando o terminal reinicia ou o app '
            'reabre.',
            style: _hint(context),
          ),
        ],
      ),
      const SizedBox(height: 14),
      BlocBuilder<ShellNameCubit, ShellNameState>(
        builder: (context, state) => _nameBlock(switch (state) {
          ShellNameWaiting() => null,
          ShellNameKnown(:final shell) => (shell.name, shell.nodeId),
        }, ready: ready),
      ),
      const SizedBox(height: 14),
      _Block(
        number: 3,
        title: 'Onde roda',
        hint: 'pasta relativa à raiz da bancada',
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final folder in open.folders)
                _Chip(
                  key: ValueKey('folder-${folder.value}'),
                  folder: folder,
                  on: folder.value == _folder,
                  onPressed: () => setState(() => _folder = folder.value),
                ),
              _Chip.add(
                key: const ValueKey('folder-add'),
                onPressed: () => unawaited(_addFolder()),
              ),
            ],
          ),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Abre em '),
                _mono(context, _where),
              ],
            ),
            style: _hint(context),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Checkbox(
        key: const ValueKey('save-component'),
        checked: _saveComponent,
        label: const Text('Salvar como componente reutilizável'),
        onChanged: (on) => setState(() => _saveComponent = on),
      ),
      if (open case NodeFormRefused(:final error)) ...[
        const SizedBox(height: EgeonSpace.s3),
        _ErrorText(error),
      ],
    ],
  );

  Widget _nameBlock((String, String)? known, {required bool ready}) => _Block(
    number: 2,
    title: 'Nome',
    hint: 'vem do comando; troque se quiser',
    children: [
      TextField(
        key: const ValueKey('shell-name'),
        controller: _name,
        placeholder: _name.text.trim().isEmpty ? known?.$1 : null,
        onChanged: _typed,
        onSubmitted: ready ? (_) => _confirm() : null,
      ),
      Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: 'Endereço '),
            _mono(context, '${widget.benchName}/${known?.$2 ?? '…'}'),
            const TextSpan(
              text: ' · é por ele que os agentes leem a saída e mandam comando',
            ),
          ],
        ),
        style: _hint(context),
      ),
    ],
  );
}

TextStyle _hint(BuildContext context) => EgeonType.caption.copyWith(
  letterSpacing: 0,
  color: context.eg.textMuted,
  decoration: TextDecoration.none,
);

TextSpan _mono(BuildContext context, String text) => TextSpan(
  text: text,
  style: EgeonType.monoMeta.copyWith(
    fontWeight: FontWeight.w400,
    color: context.eg.textSecondary,
  ),
);

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.error);

  final AgentError error;

  @override
  Widget build(BuildContext context) => Text(
    switch (error) {
      AgentRefused(:final message) => message,
      AgentOffline() => 'Sem conexão com o core. Tente de novo.',
    },
    key: const ValueKey('node-form-error'),
    style: _hint(context).copyWith(color: context.eg.attention),
  );
}

/// O `>_` do cabeçalho.
class _Glyph extends StatelessWidget {
  const _Glyph();

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.steel,
        borderRadius: BorderRadius.circular(11),
      ),
      child: EgIcon(EgIcons.terminal, size: 20, color: c.textSecondary),
    );
  }
}

/// Um passo do formulário, numerado.
class _Block extends StatelessWidget {
  const _Block({
    required this.number,
    required this.title,
    required this.hint,
    required this.children,
  });

  final int number;
  final String title;
  final String hint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s4,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.steel,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$number',
                  style: EgeonType.caption.copyWith(
                    fontSize: 11,
                    height: 1,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const SizedBox(width: EgeonSpace.s2),
              Text(
                title,
                style: EgeonType.label.copyWith(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(width: EgeonSpace.s2),
              Flexible(child: Text(hint, style: _hint(context))),
            ],
          ),
          for (final child in children) ...[
            const SizedBox(height: EgeonSpace.s3),
            child,
          ],
        ],
      ),
    );
  }
}

/// Uma pasta da bancada, ou o "+ Outra pasta" que abre o seletor.
class _Chip extends StatelessWidget {
  const _Chip({
    required FolderOption this.folder,
    required this.on,
    required this.onPressed,
    super.key,
  });

  const _Chip.add({required this.onPressed, super.key})
    : folder = null,
      on = false;

  final FolderOption? folder;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final add = folder == null;
    final color = add
        ? c.accent
        : on
        ? c.textPrimary
        : c.textSecondary;
    final style = add
        ? EgeonType.caption.copyWith(letterSpacing: 0)
        : EgeonType.monoMeta.copyWith(fontWeight: FontWeight.w400);
    return Semantics(
      selected: add ? null : on,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: folder?.shown ?? 'Outra pasta',
        builder: (context, state) => Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: on ? c.accentSoft : c.obsidian,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
            border: Border.all(
              color: on || state.focused
                  ? c.accent
                  : state.hovered
                  ? c.lineHover
                  : c.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              EgIcon(
                add ? EgIcons.plus : EgIcons.folder,
                size: 13,
                color: color,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  folder?.shown ?? 'Outra pasta',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(
                    color: color,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
