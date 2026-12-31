/// O que a fala mostra junto. O conteúdo sai da tarefa, que está sempre em dia.
enum DuoCardKind {
  status,
  task,
  bench,
  delivery,
  question,
  stuck,
  routine,

  /// Um recado a um agente, e o que voltou.
  errand,

  /// As bancadas de que ele fala.
  benches,

  /// Remover uma bancada: o botão é seu.
  remove,

  /// A tarefa entrou, e a bancada ficou por causa do que só existe nela.
  kept,

  /// Guardou ou esqueceu algo que você disse.
  memory;

  /// Nulo é um cartão que este app não conhece: a fala aparece sem ele.
  static DuoCardKind? fromWire(Object? raw) {
    for (final kind in values) {
      if (kind.name == raw) return kind;
    }
    return null;
  }
}

class DuoCard {
  const DuoCard(
    this.kind, {
    this.job,
    this.routine,
    this.suggests = false,
    this.errand,
    this.benches = const [],
    this.name,
    this.fact,
    this.text = '',
  });

  final DuoCardKind kind;

  /// O id da tarefa; nulo, todas as abertas.
  final String? job;
  final String? routine;

  /// A rotina sugere uma tarefa e espera o seu sim.
  final bool suggests;

  /// O id do recado.
  final int? errand;

  /// Ids das bancadas.
  final List<String> benches;

  /// O nome da bancada quando ele falou dela.
  final String? name;

  /// O número na memória; fora dela, já foi esquecido.
  final int? fact;

  /// O que ele guardou.
  final String text;

  static DuoCard? fromMap(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final kind = DuoCardKind.fromWire(raw['kind']);
    if (kind == null) return null;
    return DuoCard(
      kind,
      job: raw['task'] as String?,
      routine: raw['routine'] as String?,
      suggests: raw['suggests'] as bool? ?? false,
      errand: raw['errand'] as int?,
      benches: [
        for (final id in (raw['benches'] as List<Object?>? ?? const []))
          id! as String,
      ],
      name: raw['name'] as String?,
      fact: raw['fact'] as int?,
      text: raw['text'] as String? ?? '',
    );
  }
}

/// Uma fala da conversa.
class DuoLine {
  const DuoLine({
    required this.at,
    required this.mine,
    this.text = '',
    this.card,
    this.images = const [],
  });

  /// Quando, em ms.
  final int at;

  /// Sua; senão, do Duo.
  final bool mine;

  /// Vazio quando a fala é só o cartão ou só fotos.
  final String text;
  final DuoCard? card;

  /// As fotos que foram junto, em caminho absoluto.
  final List<String> images;

  factory DuoLine.fromMap(Map<String, Object?> map) => DuoLine(
    at: map['at'] as int? ?? 0,
    mine: map['by'] == 'you',
    text: map['text'] as String? ?? '',
    card: DuoCard.fromMap(map['card']),
    images: [
      for (final path in (map['images'] as List<Object?>? ?? const []))
        path! as String,
    ],
  );
}

/// Algo que você disse na conversa e ele segue sempre.
class DuoFact {
  const DuoFact({required this.number, required this.text, required this.at});

  final int number;
  final String text;

  /// Quando, em ms.
  final int at;

  factory DuoFact.fromMap(Map<String, Object?> map) => DuoFact(
    number: map['number']! as int,
    text: map['text'] as String? ?? '',
    at: map['at'] as int? ?? 0,
  );
}
