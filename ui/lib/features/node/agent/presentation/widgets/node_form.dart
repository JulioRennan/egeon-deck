import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../commons/utils/agent_avatar.dart';
import '../../../../../commons/utils/agent_identity.dart';
import '../../../../../commons/widgets/eg/identity.dart';
import 'package:egeon_client/commons/utils/effort_names.dart';
import '../../../../../commons/widgets/agent_portrait.dart';
import '../../../../../commons/widgets/eg/button.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/field.dart';
import '../../../../../commons/widgets/eg/framed_dialog.dart';
import '../../../../../commons/widgets/eg/pressable.dart';
import '../../../../../commons/widgets/eg/segmented_control.dart';
import '../../../../../commons/widgets/eg/select.dart';
import '../../../../../commons/widgets/eg/text_area.dart';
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
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_screen.dart';
import '../cubit/form_name_cubit.dart';
import '../cubit/node_form_cubit.dart';
import 'avatar_picker.dart';
import 'cli_cards.dart';
import 'component_form_parts.dart';
import 'component_picker.dart';
import 'form_blocks.dart';
import 'rules_field.dart';
import 'saved_texts.dart';

/// Abre o formulário do agente, o mesmo para criar e para editar; o terminal
/// comum tem o dele, em `shell_form.dart`. Sem [nodeId], cria na bancada (em
/// [frame], ou no primeiro lugar livre de [visible]); com, configura o nó.
/// [root] é a pasta da bancada. Devolve o id final do nó, ou nulo se cancelou.
Future<String?> showNodeForm(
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

/// O mesmo formulário para um componente, sem bancada: cria um ou, com [name],
/// edita o que existe. Devolve o nome que ficou, ou nulo se cancelou.
Future<String?> showAgentComponentForm(BuildContext context, {String? name}) =>
    _show(context, ComponentTarget(name));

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
    child: _NodeFormBody(bench: bench, close: close),
  ),
);

/// De onde o agente novo parte.
enum _Origin { scratch, component }

/// O corpo do formulário. Os campos digitados e as escolhas da tela são
/// daqui; o que mostrar em cada CLI, e o que gravar, é do core.
class _NodeFormBody extends StatefulWidget {
  const _NodeFormBody({required this.bench, required this.close});

  /// Nula, o formulário é de um componente.
  final FormBench? bench;
  final void Function([String? nodeId]) close;

  @override
  State<_NodeFormBody> createState() => _NodeFormBodyState();
}

class _NodeFormBodyState extends State<_NodeFormBody> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _prompt = TextEditingController();
  final _newRule = TextEditingController();

  var _origin = _Origin.scratch;

  /// O componente que preencheu o formulário.
  ComponentInfo? _base;

  /// O retrato escolhido; nulo, ele sai do nome.
  String? _avatar;

  /// A cor escolhida, pelo nome do DS; nula, ela sai do nome.
  String? _color;
  var _folder = '';
  var _rules = '';
  var _maestro = false;
  var _save = false;
  String? _model;
  String? _effort;
  String? _config;

  NodeFormCubit get _cubit => context.read<NodeFormCubit>();

  bool get _picking => _origin == _Origin.component && _base == null;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _prompt.dispose();
    _newRule.dispose();
    super.dispose();
  }

  /// Os campos de cima voltam aos do componente que entrou.
  void _load(NodeFormLoaded open) {
    final template = open.template;
    final base = open.base;
    _base = base;
    _name.text = template.name;
    _description.text = template.description ?? '';
    // Quem vem de um componente fica com a cara que ele tinha na lista, mesmo
    // que o nome mude.
    _avatar = base == null ? template.avatar : componentAvatar(base);
    _color = base == null ? template.color : componentIdentity(base).name;
    _folder = template.cwd ?? '';
    _maestro = template.maestro;
    _show(open.screen);
  }

  /// Os campos do CLI voltam aos que o core mandou para ele.
  void _show(NodeScreen screen) {
    final fields = screen.fields;
    _model = fields.model;
    _effort = fields.effort;
    _config = fields.config;
    _prompt.text = fields.prompt ?? '';
    _rules = fields.rules ?? '';
    // O core já guardou a que estava sendo escrita: foi junto em [_shown].
    _newRule.clear();
  }

  void _onState(BuildContext context, NodeFormState state) {
    switch (state) {
      case NodeFormLoaded():
        setState(() => _load(state));
        _readName(state);
      case NodeFormSwitched():
        setState(() => _show(state.screen));
        _readName(state);
      case NodeFormFolderAdded(:final folder):
        setState(() => _folder = folder);
      case NodeFormDone(:final nodeId):
        widget.close(nodeId);
      case NodeFormOpening() ||
          NodeFormUnavailable() ||
          NodeFormSaving() ||
          NodeFormRefused():
        break;
    }
  }

  FormFields _fields(NodeFormOpen open) => FormFields(
    name: _name.text,
    kind: NodeKind.agent,
    agent: open.cli,
    cwd: _folder,
    maestro: _maestro,
    avatar: _avatar,
    color: _color,
    description: _description.text,
  );

  /// O que está na tela do CLI marcado, para o core guardar nele.
  ShownFields? _shown(NodeFormOpen open) {
    final cli = open.cli;
    if (cli == null) return null;
    return ShownFields(
      cli: cli,
      model: _model,
      effort: _effort,
      config: _config,
      prompt: _prompt.text,
      rules: withRules(_rules, _newRule.text),
    );
  }

  void _readName(NodeFormOpen open) =>
      unawaited(context.read<FormNameCubit>().read(_fields(open)));

  void _confirm(NodeFormOpen open) => unawaited(
    _cubit.confirm(_fields(open), shown: _shown(open), saveComponent: _save),
  );

  Future<void> _addFolder(String root) async {
    final path = await inject<PathPicker>().folder(
      prompt: 'Usar esta pasta',
      initialDirectory: root,
    );
    if (path != null && mounted) await _cubit.addFolder(path);
  }

  Future<void> _browseConfig(NodeFormOpen open) async {
    final path = await inject<PathPicker>().folder(
      prompt: 'Escolher',
      initialDirectory: '~',
    );
    if (path != null && mounted) await _cubit.pickConfig(path, _shown(open));
  }

  Future<void> _pickAvatar(String sprite, String name, Identity color) async {
    final chosen = await showAvatarPicker(
      context,
      current: sprite,
      name: name,
      color: color,
    );
    if (chosen != null && mounted) {
      setState(() {
        _avatar = chosen.sprite;
        _color = chosen.color.name;
      });
    }
  }

  void _choose(_Origin origin) => setState(() {
    _origin = origin;
    _base = null;
  });

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<NodeFormCubit, NodeFormState>(
        listener: _onState,
        builder: (context, state) => BlocBuilder<FormNameCubit, FormNameState>(
          builder: (context, name) => _dialog(state, switch (name) {
            FormNameWaiting() => null,
            FormNameKnown(:final name) => name,
          }),
        ),
      );

  Widget _dialog(NodeFormState state, FormName? known) {
    final open = state is NodeFormOpen ? state : null;
    final bench = widget.bench;
    return FramedDialog(
      width: 680,
      title: switch ((bench, _cubit.editing)) {
        (null, true) => 'Editar componente',
        (null, false) => 'Novo componente',
        (_, true) => 'Editar agente',
        (_, false) => 'Novo agente',
      },
      subtitle: bench == null
          ? TextSpan(text: componentSubtitle(editing: _cubit.editing))
          : TextSpan(
              children: [
                const TextSpan(text: 'Um agente na bancada '),
                TextSpan(
                  text: bench.name,
                  style: TextStyle(color: context.eg.accent),
                ),
                const TextSpan(text: '.'),
              ],
            ),
      trailing: open == null || _cubit.editing || bench == null
          ? null
          : SegmentedControl<_Origin>(
              label: 'Origem',
              options: const [
                SegmentOption(_Origin.scratch, 'Do zero'),
                SegmentOption(_Origin.component, 'De um componente'),
              ],
              value: _origin,
              onChanged: _choose,
            ),
      footer: open == null ? '' : _footer(open, known),
      actions: [
        Button(
          label: 'Cancelar',
          kind: ButtonKind.ghost,
          onPressed: widget.close,
        ),
        if (!_picking)
          Button(
            label: bench == null
                ? componentConfirm(editing: _cubit.editing)
                : switch ((_cubit.editing, _save)) {
                    (true, true) => 'Salvar e criar componente',
                    (true, false) => 'Salvar',
                    (false, true) => 'Criar e salvar',
                    (false, false) => 'Criar',
                  },
            kind: ButtonKind.primary,
            onPressed: open == null || open is NodeFormSaving
                ? null
                : () => _confirm(open),
          ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: EgeonSpace.s6,
                vertical: 18,
              ),
              child: switch (state) {
                NodeFormUnavailable(:final error) => NodeFormErrorText(error),
                NodeFormOpening() ||
                NodeFormDone() => const SizedBox(height: 80),
                NodeFormOpen() when _picking => ComponentPicker(
                  components: _saved(state),
                  onPicked: (c) => unawaited(_cubit.startFrom(c)),
                  onFromScratch: () => _choose(_Origin.scratch),
                ),
                NodeFormOpen() => _form(state, known),
              },
            ),
          ),
          // Fora da rolagem: o formulário é mais alto que a janela, e a recusa
          // no fim dele não se via.
          if (state case NodeFormRefused(:final error))
            Padding(
              padding: const EdgeInsets.fromLTRB(
                EgeonSpace.s6,
                0,
                EgeonSpace.s6,
                EgeonSpace.s3,
              ),
              child: NodeFormErrorText(error),
            ),
        ],
      ),
    );
  }

  /// Só os agentes: o terminal comum salvo está no "+" do canvas.
  List<ComponentInfo> _saved(NodeFormOpen open) => [
    for (final component in open.view.components)
      if (component.kind == NodeKind.agent) component,
  ];

  String _footer(NodeFormOpen open, FormName? known) {
    if (_picking) {
      return switch (_saved(open).length) {
        0 => '',
        1 => '1 componente salvo',
        final n => '$n componentes salvos',
      };
    }
    final bench = widget.bench;
    if (bench == null) return componentFooter(editing: _cubit.editing);
    final address = '${bench.name}/${known?.nodeId ?? '…'}';
    final from = _base == null ? '' : ' a partir de ${_base!.name}';
    final saved = _save ? ' e salva como componente' : '';
    return _cubit.editing ? 'Muda $address$saved' : 'Cria $address$from$saved';
  }

  Widget _form(NodeFormOpen open, FormName? known) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_base case final base?) ...[
        _BaseCard(base: base, onChange: () => _choose(_Origin.component)),
        const SizedBox(height: 14),
      ],
      _who(open, known),
      const SizedBox(height: 14),
      _agent(open),
      const SizedBox(height: 14),
      if (widget.bench case final bench?) ...[
        FolderBlock(
          number: 3,
          title: 'Onde trabalha',
          folders: open.folders,
          selected: _folder,
          root: bench.root,
          onSelected: (folder) => setState(() => _folder = folder),
          onAdd: () => unawaited(_addFolder(bench.root)),
        ),
        const SizedBox(height: 14),
      ],
      _texts(open, known, number: widget.bench == null ? 3 : 4),
      if (widget.bench == null) ...[
        const SizedBox(height: 14),
        ComponentNote(folder: _folder),
      ],
    ],
  );

  Widget _who(NodeFormOpen open, FormName? known) {
    final c = context.eg;
    // Até o core responder, o id de quem está em edição; de um novo, nenhum.
    final id =
        known?.nodeId ??
        switch (_cubit.target) {
          BenchNodeTarget(:final nodeId) => nodeId,
          ComponentTarget(:final name) => name,
        } ??
        '';
    final bench = widget.bench;
    final sprite = agentAvatar(id, chosen: _avatar);
    final identity = agentIdentity(id, chosen: _color);
    final color = identity.color(c);
    final from = _base?.name ?? open.view.origin;
    return FormBlock(
      number: 1,
      title: 'Quem é',
      hint: bench == null
          ? 'nome, avatar e maestro'
          : 'nome, avatar, componente e maestro',
      children: [
        Row(
          children: [
            _AvatarButton(
              sprite: sprite,
              color: color,
              onPressed: () => unawaited(_pickAvatar(sprite, id, identity)),
            ),
            const SizedBox(width: EgeonSpace.s5),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('node-name'),
                    controller: _name,
                    label: 'Nome',
                    placeholder: 'revisor, front, build…',
                    autofocus: true,
                    onChanged: (_) => _readName(open),
                  ),
                  const SizedBox(height: 6),
                  if (bench == null)
                    ComponentNameHint(known)
                  else
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Endereço '),
                          formMono(
                            context,
                            '${bench.name}/${known?.nodeId ?? '…'}',
                          ),
                          const TextSpan(
                            text:
                                ' · é por ele que os outros agentes te chamam',
                          ),
                        ],
                      ),
                      style: formHint(context),
                    ),
                  if ((_save || bench == null) && known != null)
                    ComponentTaken(known),
                  const SizedBox(height: EgeonSpace.s3),
                  TextField(
                    key: const ValueKey('node-description'),
                    controller: _description,
                    label: 'Descrição curta',
                    placeholder: 'Auditoria de PR',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Aparece ao lado do nome no card e na barra de '
                    'componentes; vazia, vale o começo do papel',
                    style: formHint(context),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (bench != null)
          SwitchCard(
            key: const ValueKey('save-component'),
            art: 'assets/form/componente.png',
            motion: SwitchArtMotion.bob,
            glow: const Alignment(0, -0.1),
            title: from == null
                ? 'Salvar como componente'
                : 'Salvar como componente novo',
            tag: !_save
                ? 'desligado'
                : from == null
                ? 'vai para a barra lateral'
                : 'componente novo',
            hint: switch ((from, _save)) {
              (null, true) =>
                'Aparece em Componentes na barra lateral, para arrastar para '
                    'qualquer bancada',
              (null, false) => 'Fica só nesta bancada',
              (final from?, true) =>
                'Guarda como um componente à parte; o $from fica como está',
              (final from?, false) =>
                'O $from fica como está; os ajustes valem só para este terminal',
            },
            color: c.accent,
            on: _save,
            onChanged: (on) => setState(() => _save = on),
          ),
        SwitchCard(
          key: const ValueKey('node-maestro'),
          art: 'assets/form/maestro.png',
          motion: SwitchArtMotion.sway,
          glow: const Alignment(0.4, -0.4),
          title: 'Maestro',
          tag: _maestro ? 'rege a bancada' : 'desligado',
          hint: _maestro
              ? 'Cria terminais, liga as arestas e responde as permissões do '
                    'time.'
              : 'Liga para este agente montar a bancada e reger os outros',
          color: c.idIris,
          on: _maestro,
          onChanged: (on) => setState(() => _maestro = on),
        ),
      ],
    );
  }

  Widget _agent(NodeFormOpen open) {
    final screen = open.screen;
    // O padrão do CLI vem do core, no primeiro item de modelo.
    final fallback = screen.models.firstOrNull?.label ?? '';
    return FormBlock(
      number: 2,
      title: 'Agente',
      hint: 'CLI, modelo e conta',
      children: [
        CliCards(
          clis: open.view.clis,
          selected: open.cli,
          onSelected: (cli) => unawaited(_cubit.switchCli(cli, _shown(open))),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Select<String?>(
                key: const ValueKey('node-model'),
                label: 'Modelo',
                placeholder: fallback,
                options: [
                  if (screen.offersModel)
                    for (final m in screen.models) SelectOption(m.id, m.label),
                ],
                value: _model,
                onChanged: screen.offersModel
                    ? (id) => setState(() => _model = id)
                    : null,
              ),
            ),
            const SizedBox(width: EgeonSpace.s3),
            Expanded(
              child: Select<String?>(
                key: const ValueKey('node-effort'),
                label: 'Esforço',
                placeholder: 'este CLI não oferece',
                options: [
                  if (screen.offersEffort) ...[
                    SelectOption(null, fallback),
                    for (final e in screen.efforts)
                      SelectOption(e, effortName(e)),
                  ],
                ],
                value: _effort,
                onChanged: screen.offersEffort
                    ? (effort) => setState(() => _effort = effort)
                    : null,
              ),
            ),
          ],
        ),
        _account(open),
      ],
    );
  }

  /// A pasta de configuração do CLI, que é o que troca a conta dele.
  Widget _account(NodeFormOpen open) {
    final screen = open.screen;
    final env = screen.configEnv;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: 'Conta',
            children: [
              if (env != null) ...[
                const TextSpan(text: ' '),
                formMono(context, env),
              ],
            ],
          ),
          style: fieldText(context.eg.textSecondary, weight: FontWeight.w500),
        ),
        const SizedBox(height: 6),
        Select<String?>(
          key: const ValueKey('node-config'),
          placeholder: 'usa a do sistema',
          mono: screen.offersConfig,
          options: [
            for (final c in screen.configItems)
              SelectOption(
                c.value,
                c.title,
                desc: c.value == null ? 'padrão do CLI, sem variável' : null,
              ),
          ],
          value: _config,
          onChanged: screen.offersConfig
              ? (config) => setState(() => _config = config)
              : null,
          action: SelectExtra(
            'Escolher outra pasta…',
            desc: 'vira o $env',
            icon: EgIcons.folder,
            onSelected: () => unawaited(_browseConfig(open)),
          ),
        ),
      ],
    );
  }

  /// Papel antes, regras depois: é a ordem em que os dois entram no system
  /// prompt — e é ela que faz a regra valer sobre o papel (ADR-056).
  Widget _texts(NodeFormOpen open, FormName? known, {required int number}) {
    final roles = savedRoles(open.view.components);
    final rules = savedRules(open.view.components);
    final address = switch (widget.bench) {
      final bench? => '${bench.name}/${known?.nodeId ?? '…'}',
      null => _name.text.isEmpty ? 'componente' : _name.text,
    };
    return FormBlock(
      number: number,
      title: 'Papel e regras',
      hint: 'o que este agente sabe de si',
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SavedTextsHeader(
              label: 'Papel',
              libraryLabel: 'Papéis salvos',
              libraryKey: const ValueKey('saved-roles'),
              count: roles.length,
              expandLabel: 'Abrir o papel numa janela maior',
              onLibrary: (anchor) => showSavedRoles(
                context,
                anchor: anchor,
                roles: roles,
                current: _prompt.text,
                onPicked: (text) => setState(() => _prompt.text = text),
              ),
              onExpand: () => unawaited(
                showRoleLarger(context, controller: _prompt, address: address),
              ),
            ),
            const SizedBox(height: 6),
            TextArea(
              key: const ValueKey('node-prompt'),
              controller: _prompt,
              placeholder:
                  'Quem é, do que cuida e o que entrega. Ex.: revisa os PRs do '
                  'front antes do merge e devolve os problemas por ordem de '
                  'gravidade.',
              maxRows: 12,
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SavedTextsHeader(
              label: 'Regras',
              hint: 'somam às da bancada',
              libraryLabel: 'Regras salvas',
              libraryKey: const ValueKey('saved-rules'),
              count: rules.length,
              expandLabel: 'Abrir as regras numa janela maior',
              onLibrary: (anchor) => showSavedRules(
                context,
                anchor: anchor,
                rules: rules,
                current: _rules,
                onChanged: (next) => setState(() => _rules = next),
              ),
              onExpand: () => unawaited(
                showRulesLarger(
                  context,
                  rules: _rules,
                  draft: _newRule,
                  address: address,
                  onChanged: (next) => setState(() => _rules = next),
                ),
              ),
            ),
            const SizedBox(height: 6),
            RulesField(
              key: const ValueKey('node-rules'),
              rules: _rules,
              draft: _newRule,
              onChanged: (rules) => setState(() => _rules = rules),
            ),
          ],
        ),
      ],
    );
  }
}

/// O retrato grande, que abre os outros.
class _AvatarButton extends StatelessWidget {
  const _AvatarButton({
    required this.sprite,
    required this.color,
    required this.onPressed,
  });

  final String sprite;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      key: const ValueKey('node-avatar'),
      onPressed: onPressed,
      semanticLabel: 'Trocar avatar: ${agentAvatars[sprite]}',
      builder: (context, state) => Stack(
        children: [
          ExcludeSemantics(
            child: AgentPortrait(sprite, size: 148, color: color),
          ),
          Positioned(
            right: 3,
            bottom: 3,
            child: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: state.hovered ? c.steelActive : c.steel,
                shape: BoxShape.circle,
                border: Border.all(color: c.carbon, width: 3),
              ),
              child: EgIcon(
                EgIcons.edit,
                size: EgIconSize.sm,
                color: c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// De que componente o formulário saiu, com o "Trocar".
class _BaseCard extends StatelessWidget {
  const _BaseCard({required this.base, required this.onChange});

  final ComponentInfo base;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s3,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: c.accent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.accent.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          AgentPortrait(
            componentAvatar(base),
            size: 40,
            color: componentIdentity(base).color(c),
          ),
          const SizedBox(width: EgeonSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: 'Começando de ',
                    children: [
                      TextSpan(
                        text: base.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  style: fieldText(c.textPrimary),
                ),
                Text(
                  'Tudo abaixo veio dele. O que você mudar vale só para este '
                  'terminal; o componente só muda pela edição, na barra lateral.',
                  style: formHint(context),
                ),
              ],
            ),
          ),
          const SizedBox(width: EgeonSpace.s3),
          Button(
            label: 'Trocar',
            kind: ButtonKind.ghost,
            size: ButtonSize.sm,
            onPressed: onChange,
          ),
        ],
      ),
    );
  }
}
