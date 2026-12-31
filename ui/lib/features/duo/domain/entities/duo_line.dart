/// O que a fala mostra junto. O conteúdo sai da tarefa, que está sempre em dia.
enum DuoCardKind {
  status,
  task,
  bench,
  delivery,
  question,
  stuck,
  routine;

  /// Nulo é um cartão que este app não conhece: a fala aparece sem ele.
  static DuoCardKind? fromWire(Object? raw) {
    for (final kind in values) {
      if (kind.name == raw) return kind;
    }
    return null;
  }
}

class DuoCard {
  const DuoCard(this.kind, {this.job, this.routine, this.suggests = false});

  final DuoCardKind kind;

  /// O id da tarefa; nulo, todas as abertas.
  final String? job;
  final String? routine;

  /// A rotina sugere uma tarefa e espera o seu sim.
  final bool suggests;

  static DuoCard? fromMap(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final kind = DuoCardKind.fromWire(raw['kind']);
    if (kind == null) return null;
    return DuoCard(
      kind,
      job: raw['task'] as String?,
      routine: raw['routine'] as String?,
      suggests: raw['suggests'] as bool? ?? false,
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
  });

  /// Quando, em ms.
  final int at;

  /// Sua; senão, do Duo.
  final bool mine;

  /// Vazio quando a fala é só o cartão.
  final String text;
  final DuoCard? card;

  factory DuoLine.fromMap(Map<String, Object?> map) => DuoLine(
    at: map['at'] as int? ?? 0,
    mine: map['by'] == 'you',
    text: map['text'] as String? ?? '',
    card: DuoCard.fromMap(map['card']),
  );
}

/// Um combinado seu com ele.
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
