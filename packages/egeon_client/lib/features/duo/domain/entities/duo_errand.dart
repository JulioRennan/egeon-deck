enum DuoErrandState {
  /// O agente ainda está em outra coisa.
  waiting,

  /// Leu, e trabalha nisso.
  working,

  /// Respondeu.
  back,

  /// Não vem resposta; [DuoErrand.back] diz por quê.
  lost;

  static DuoErrandState fromWire(Object? raw) =>
      values.firstWhere((s) => s.name == raw, orElse: () => waiting);
}

/// Um recado que o Duo mandou a um agente fora de tarefa, e o que voltou.
class DuoErrand {
  const DuoErrand({
    required this.id,
    required this.workbench,
    required this.bench,
    required this.node,
    this.text = '',
    this.state = DuoErrandState.waiting,
    this.back,
    this.at = 0,
  });

  final int id;

  /// O id da bancada, que pode não existir mais: o nome dela é [bench].
  final String workbench;
  final String bench;

  /// O agente.
  final String node;

  /// Vazio, ele só acompanha o que o agente já fazia.
  final String text;
  final DuoErrandState state;

  /// A resposta, ou por que ela não vem.
  final String? back;

  /// Quando, em ms.
  final int at;

  factory DuoErrand.fromMap(Map<String, Object?> map) => DuoErrand(
    id: map['id']! as int,
    workbench: map['workbench'] as String? ?? '',
    bench: map['bench'] as String? ?? '',
    node: map['node'] as String? ?? '',
    text: map['text'] as String? ?? '',
    state: DuoErrandState.fromWire(map['state']),
    back: map['back'] as String?,
    at: map['at'] as int? ?? 0,
  );
}
