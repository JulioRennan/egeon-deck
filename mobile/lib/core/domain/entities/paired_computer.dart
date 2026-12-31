/// O computador com que este celular se pareou: por onde e com que chave falar
/// com ele. As chaves do celular ficam no cofre, fora daqui.
class PairedComputer {
  const PairedComputer({
    required this.name,
    required this.relay,
    required this.room,
    required this.key,
  });

  final String name;
  final String relay;
  final String room;
  final String key;

  PairedComputer named(String name) =>
      PairedComputer(name: name, relay: relay, room: room, key: key);
}
