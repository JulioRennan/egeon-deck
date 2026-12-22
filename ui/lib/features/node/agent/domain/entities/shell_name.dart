/// O nome e o endereço que o terminal comum do formulário vai ter.
class ShellName {
  const ShellName({required this.name, required this.nodeId});

  factory ShellName.fromMap(Map<String, Object?> map) =>
      ShellName(name: map['name']! as String, nodeId: map['node']! as String);

  /// O digitado ou, sem ele, o que sai do comando.
  final String name;

  /// O id do nó, já sem repetir o de outro da bancada.
  final String nodeId;
}
