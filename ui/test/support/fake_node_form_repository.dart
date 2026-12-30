import 'dart:ui';

import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/node/agent/domain/entities/form_name.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_submit.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_screen.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_template.dart';
import 'package:egeon_deck/features/node/agent/domain/errors/agent_error.dart';
import 'package:egeon_client/features/node/agent/domain/repository/node_form_repository.dart';

/// A tela do Claude Code: modelos com nome de gente, esforço e configuração.
NodeScreen claudeScreen(NodeTemplate template, {ScreenFields? fields}) =>
    NodeScreen(
      template: template,
      fields: fields ?? const ScreenFields(),
      models: const [
        ModelOption(label: 'padrão do CLI'),
        ModelOption(label: 'Opus 5.5', id: 'claude-opus-5-5'),
      ],
      efforts: const ['low', 'medium', 'high'],
      configEnv: 'CLAUDE_CONFIG_DIR',
      configItems: const [
        ConfigOption(title: '~/.claude'),
        ConfigOption(title: '~/.claude-agro', value: '/h/.claude-agro'),
      ],
    );

/// O OpenCode: sem modelo, esforço nem configuração.
NodeScreen bareScreen(NodeTemplate template, {ScreenFields? fields}) =>
    NodeScreen(
      template: template,
      fields: fields ?? const ScreenFields(),
      models: const [ModelOption(label: 'padrão do CLI')],
    );

/// O formulário sem core: o que ele mandou, e respostas fixas.
class FakeNodeFormRepository implements NodeFormRepository {
  FakeNodeFormRepository({this.saved = const [], this.nodeTemplate});

  /// Os componentes salvos.
  final List<ComponentInfo> saved;

  /// As regras que a tela traz ao abrir.
  String? nodeRules;

  /// O nó em edição; sem ele, o formulário é de terminal novo.
  final NodeTemplate? nodeTemplate;

  final opened = <String?>[];
  final screens = <({String? cli, ShownFields? shown, String? config})>[];
  final created = <({NodeFormSubmit form, Rect? frame, Rect? visible})>[];
  final applied = <({String nodeId, NodeFormSubmit form})>[];

  /// O próximo pedido é recusado com esta mensagem.
  String? refuse;

  /// Só o catálogo da tela é recusado (o resto responde).
  bool refuseScreen = false;
  String createdId = 'revisor';

  static const clis = [
    CliChoice(key: 'claude', name: 'Claude Code', command: 'claude'),
    CliChoice(key: 'opencode', name: 'OpenCode', command: 'opencode'),
  ];

  Future<void> _gate() async {
    final reason = refuse;
    if (reason != null) {
      refuse = null;
      throw AgentRefused(reason);
    }
  }

  @override
  Future<NodeFormView> open(String workbenchId, {String? nodeId}) async {
    opened.add(nodeId);
    await _gate();
    final template =
        nodeTemplate ??
        const NodeTemplate(name: '', kind: NodeKind.agent, agent: 'claude');
    return NodeFormView(
      template: template,
      cli: template.agent ?? 'claude',
      clis: clis,
      folders: const [
        FolderOption(value: '', shown: 'root'),
        FolderOption(value: 'api', shown: 'api'),
      ],
      components: saved,
      origin: saved.any((c) => c.name == nodeTemplate?.name)
          ? nodeTemplate?.name
          : null,
      screen: claudeScreen(
        template,
        fields: ScreenFields(prompt: template.prompt, rules: nodeRules),
      ),
    );
  }

  /// Os componentes abertos no formulário, e os gravados.
  final openedComponents = <String?>[];
  final savedComponents = <({String? name, NodeFormSubmit form})>[];

  @override
  Future<NodeFormView> openComponent(String? name) async {
    openedComponents.add(name);
    await _gate();
    final template =
        saved.where((c) => c.name == name).firstOrNull?.template ??
        const NodeTemplate(name: '', kind: NodeKind.agent, agent: 'claude');
    return NodeFormView(
      template: template,
      cli: template.agent ?? 'claude',
      clis: clis,
      components: saved,
      screen: claudeScreen(
        template,
        fields: ScreenFields(prompt: template.prompt, rules: nodeRules),
      ),
    );
  }

  @override
  Future<FormName> componentName(FormFields fields, {String? component}) async {
    final known = await name('', fields);
    final kept = known.name == component ? known.name : known.component;
    return FormName(
      name: known.name,
      nodeId: kept.toLowerCase(),
      component: kept,
    );
  }

  @override
  Future<String> saveComponent(NodeFormSubmit form, {String? name}) async {
    savedComponents.add((name: name, form: form));
    await _gate();
    return form.fields.name;
  }

  @override
  Future<NodeScreen> screen(
    String? workbenchId, {
    required NodeTemplate template,
    String? nodeId,
    ShownFields? shown,
    String? cli,
    String? config,
  }) async {
    screens.add((cli: cli, shown: shown, config: config));
    if (refuseScreen) throw const AgentRefused('sem catálogo');
    await _gate();
    final fields = ScreenFields(
      prompt: shown?.prompt ?? template.prompt,
      config: config,
    );
    return cli == 'claude'
        ? claudeScreen(template, fields: fields)
        : bareScreen(template, fields: fields);
  }

  @override
  Future<FolderOption> folder(String workbenchId, String path) async {
    await _gate();
    final value = path.split('/').last;
    return FolderOption(value: value, shown: value);
  }

  final namesAsked = <({String? nodeId, FormFields fields})>[];

  /// O que o "core" dá de nome a cada comando; fora daqui, `sh`.
  Map<String, String> commandNames = const {'npm run dev': 'dev'};

  @override
  Future<FormName> name(
    String workbenchId,
    FormFields fields, {
    String? nodeId,
  }) async {
    namesAsked.add((nodeId: nodeId, fields: fields));
    final given = fields.name.isNotEmpty
        ? fields.name
        : fields.agent ?? commandNames[fields.cmd] ?? 'sh';
    final taken = saved.any((c) => c.name == given);
    return FormName(
      name: given,
      nodeId: given,
      component: taken ? '$given-2' : given,
    );
  }

  @override
  Future<String> create(
    String workbenchId,
    NodeFormSubmit form, {
    Rect? frame,
    Rect? visible,
  }) async {
    created.add((form: form, frame: frame, visible: visible));
    await _gate();
    return createdId;
  }

  @override
  Future<String> apply(
    String workbenchId,
    String nodeId,
    NodeFormSubmit form,
  ) async {
    applied.add((nodeId: nodeId, form: form));
    await _gate();
    return form.fields.name;
  }

  @override
  Future<List<ComponentInfo>> components() async {
    await _gate();
    return saved;
  }
}
