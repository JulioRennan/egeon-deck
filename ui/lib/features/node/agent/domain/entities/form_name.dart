/// O nome e o endereço que o terminal vai ter com o que está no formulário.
class FormName {
  const FormName({
    required this.name,
    required this.nodeId,
    required this.component,
  });

  factory FormName.fromMap(Map<String, Object?> map) => FormName(
    name: map['name']! as String,
    nodeId: map['node']! as String,
    component: map['component']! as String,
  );

  /// O digitado ou, sem ele, o que o core tira do comando ou do CLI.
  final String name;

  /// O id do nó, já sem repetir o de outro da bancada.
  final String nodeId;

  /// O nome com que ele seria salvo como componente.
  final String component;
}
