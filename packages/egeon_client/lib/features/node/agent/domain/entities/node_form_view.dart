import '../../../../../core/domain/entities/workbench_node.dart';
import 'node_screen.dart';
import 'node_template.dart';

/// Um CLI dos cartões do formulário.
class CliChoice {
  const CliChoice({required this.key, required this.name, this.command = ''});

  final String key;
  final String name;

  /// O que ele roda (`agy acp`).
  final String command;

  factory CliChoice.fromMap(Map<String, Object?> map) => CliChoice(
    key: map['key']! as String,
    name: map['name'] as String? ?? '',
    command: map['command'] as String? ?? '',
  );
}

/// Uma pasta da lista: o valor gravado e o texto (`root` é a raiz da bancada).
class FolderOption {
  const FolderOption({required this.value, required this.shown});

  final String value;
  final String shown;

  factory FolderOption.fromMap(Map<String, Object?> map) => FolderOption(
    value: map['value'] as String? ?? '',
    shown: map['shown'] as String? ?? '',
  );
}

/// Um componente salvo: card de "De um componente" e item do menu do
/// botão Terminal.
class ComponentInfo {
  const ComponentInfo({
    required this.name,
    required this.kind,
    required this.subtitle,
    this.model,
    this.projects = const [],
    required this.template,
    this.prompt,
    String? nodeId,
  }) : nodeId = nodeId ?? name;

  final String name;

  /// O id de um terminal dele, quando a bancada não tem outro igual. É dele
  /// que saem a cor e o retrato, para a lista e o canvas mostrarem o mesmo.
  final String nodeId;
  final NodeKind kind;
  final String subtitle;

  /// O modelo com nome de gente (`Sonnet 4.6`); nulo, o padrão do CLI.
  final String? model;

  /// Os projetos com um terminal tirado dele, pelo nome.
  final List<String> projects;
  final String? prompt;
  final NodeTemplate template;

  factory ComponentInfo.fromMap(Map<String, Object?> map) => ComponentInfo(
    name: map['name'] as String? ?? '',
    nodeId: map['node'] as String?,
    kind: NodeKind.fromWire(map['kind']),
    subtitle: map['subtitle'] as String? ?? '',
    model: map['model'] as String?,
    projects: [
      for (final b in (map['projects'] as List<Object?>? ?? const []))
        b! as String,
    ],
    prompt: map['prompt'] as String?,
    template: NodeTemplate.fromMap(map['template']! as Map<String, Object?>),
  );
}

/// O formulário aberto: o componente, os CLIs, as pastas, os componentes
/// salvos e a tela do CLI marcado.
class NodeFormView {
  const NodeFormView({
    required this.template,
    required this.screen,
    this.cli,
    this.clis = const [],
    this.folders = const [],
    this.components = const [],
    this.origin,
  });

  final NodeTemplate template;

  /// O CLI marcado ao abrir; nulo quando não há perfil nenhum.
  final String? cli;
  final List<CliChoice> clis;
  final List<FolderOption> folders;
  final List<ComponentInfo> components;

  /// O componente salvo de onde veio o nó em edição.
  final String? origin;
  final NodeScreen screen;

  factory NodeFormView.fromMap(Map<String, Object?> map) => NodeFormView(
    template: NodeTemplate.fromMap(map['template']! as Map<String, Object?>),
    cli: map['cli'] as String?,
    clis: [
      for (final c in (map['clis'] as List<Object?>? ?? const []))
        CliChoice.fromMap(c! as Map<String, Object?>),
    ],
    folders: [
      for (final f in (map['folders'] as List<Object?>? ?? const []))
        FolderOption.fromMap(f! as Map<String, Object?>),
    ],
    components: [
      for (final c in (map['components'] as List<Object?>? ?? const []))
        ComponentInfo.fromMap(c! as Map<String, Object?>),
    ],
    origin: map['origin'] as String?,
    screen: NodeScreen.fromMap(map['screen']! as Map<String, Object?>),
  );
}
