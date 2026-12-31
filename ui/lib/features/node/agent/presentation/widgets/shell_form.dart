import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../commons/widgets/eg/button.dart';
import '../../../../../commons/widgets/eg/checkbox.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/framed_dialog.dart';
import '../../../../../commons/widgets/eg/text_field.dart';
import '../../../../../commons/widgets/form_dialog.dart';
import '../../../../../core/adapters/injector.dart';
import '../../../../../core/adapters/path_picker.dart';
import '../../../../../core/domain/entities/workbench_node.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import 'package:egeon_client/features/node/agent/domain/entities/form_name.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_submit.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_target.dart';
import '../cubit/form_name_cubit.dart';
import '../cubit/node_form_cubit.dart';
import 'component_form_parts.dart';
import 'form_blocks.dart';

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
  return _show(
    context,
    BenchNodeTarget(
      workbenchId: workbenchId,
      nodeId: nodeId,
      frame: frame,
      visible: visible,
    ),
    bench: (name: benchName, root: root),
  );
}

/// O mesmo formulário para o componente [name], de terminal comum, sem
/// bancada. Devolve o nome que ficou, ou nulo se cancelou.
Future<String?> showShellComponentForm(
  BuildContext context, {
  required String name,
}) => _show(context, ComponentTarget(name));

Future<String?> _show(
  BuildContext context,
  NodeFormTarget target, {
  FormBench? bench,
}) => showFormDialog<String>(
  context,
  builder: (_, close) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => inject<NodeFormCubit>(target)),
      BlocProvider(create: (_) => inject<FormNameCubit>(target)),
    ],
    child: _ShellFormBody(bench: bench, close: close),
  ),
);

class _ShellFormBody extends StatefulWidget {
  const _ShellFormBody({required this.bench, required this.close});

  /// Nula, o formulário é de um componente.
  final FormBench? bench;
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

  void _readName() =>
      unawaited(context.read<FormNameCubit>().read(_formFields));

  void _typed(String _) {
    setState(() {});
    _readName();
  }

  Future<void> _addFolder(String root) async {
    final path = await inject<PathPicker>().folder(
      prompt: 'Usar esta pasta',
      initialDirectory: root,
    );
    if (path != null && mounted) await _cubit.addFolder(path);
  }

  FormFields get _formFields => FormFields(
    name: _name.text,
    kind: NodeKind.shell,
    cwd: _folder,
    cmd: _command.text,
  );

  void _confirm() =>
      unawaited(_cubit.confirm(_formFields, saveComponent: _saveComponent));

  String get _footer {
    if (widget.bench == null) return componentFooter(editing: _cubit.editing);
    final command = _command.text.trim();
    final place = _folder.isEmpty ? 'na raiz da bancada' : 'em $_folder/';
    return command.isEmpty
        ? 'Sem comando, abre um zsh $place'
        : 'Roda $command $place';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final bench = widget.bench;
    return BlocConsumer<NodeFormCubit, NodeFormState>(
      listener: _onState,
      builder: (context, state) {
        final ready = state is NodeFormOpen && state is! NodeFormSaving;
        return FramedDialog(
          title: switch (_cubit.target) {
            ComponentTarget() => 'Editar componente',
            BenchNodeTarget(:final nodeId?) => 'Configurar $nodeId',
            BenchNodeTarget() => 'Novo terminal comum',
          },
          subtitle: bench == null
              ? TextSpan(text: componentSubtitle(editing: _cubit.editing))
              : TextSpan(
                  children: [
                    const TextSpan(text: 'Um shell na bancada '),
                    TextSpan(
                      text: bench.name,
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
              label: bench == null
                  ? componentConfirm(editing: _cubit.editing)
                  : _cubit.editing
                  ? 'Aplicar'
                  : 'Criar terminal',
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
              NodeFormUnavailable(:final error) => NodeFormErrorText(error),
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
      FormBlock(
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
            style: formHint(context),
          ),
        ],
      ),
      const SizedBox(height: 14),
      BlocBuilder<FormNameCubit, FormNameState>(
        builder: (context, state) => _nameBlock(switch (state) {
          FormNameWaiting() => null,
          FormNameKnown(:final name) => name,
        }, ready: ready),
      ),
      const SizedBox(height: 14),
      if (widget.bench case final bench?) ...[
        FolderBlock(
          number: 3,
          title: 'Onde roda',
          folders: open.folders,
          selected: _folder,
          root: bench.root,
          onSelected: (folder) => setState(() => _folder = folder),
          onAdd: () => unawaited(_addFolder(bench.root)),
        ),
        const SizedBox(height: 14),
        Checkbox(
          key: const ValueKey('save-component'),
          checked: _saveComponent,
          label: const Text('Salvar como componente reutilizável'),
          onChanged: (on) => setState(() => _saveComponent = on),
        ),
      ] else
        ComponentNote(folder: _folder),
      if (open case NodeFormRefused(:final error)) ...[
        const SizedBox(height: EgeonSpace.s3),
        NodeFormErrorText(error),
      ],
    ],
  );

  Widget _nameBlock(FormName? known, {required bool ready}) => FormBlock(
    number: 2,
    title: 'Nome',
    hint: 'vem do comando; troque se quiser',
    children: [
      TextField(
        key: const ValueKey('shell-name'),
        controller: _name,
        placeholder: _name.text.trim().isEmpty ? known?.name : null,
        onChanged: _typed,
        onSubmitted: ready ? (_) => _confirm() : null,
      ),
      if (widget.bench case final bench?)
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Endereço '),
              formMono(context, '${bench.name}/${known?.nodeId ?? '…'}'),
              const TextSpan(
                text:
                    ' · é por ele que os agentes leem a saída e mandam '
                    'comando',
              ),
            ],
          ),
          style: formHint(context),
        )
      else ...[
        ComponentNameHint(known),
        if (known != null) ComponentTaken(known),
      ],
    ],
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
      child: EgIcon(
        EgIcons.terminal,
        size: EgIconSize.lg,
        color: c.textSecondary,
      ),
    );
  }
}
