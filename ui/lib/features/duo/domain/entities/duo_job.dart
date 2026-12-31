import '../../../../commons/utils/wire.dart';

/// Em que pé está uma tarefa do Duo.
enum DuoJobState {
  /// Espera a vez.
  queued('queued'),

  /// A bancada está abrindo.
  opening('opening'),
  listing('listing'),
  working('working'),
  checking('checking'),
  fixing('fixing'),

  /// Uma pergunta espera você.
  asking('asking'),

  /// Você assumiu a bancada.
  withYou('with_you'),
  blocked('blocked'),

  /// Tudo conferido, falta o merge.
  ready('ready'),
  merged('merged'),
  dropped('dropped');

  const DuoJobState(this.wire);

  final String wire;

  static DuoJobState fromWire(Object? raw) =>
      values.firstWhere((s) => s.wire == raw, orElse: () => queued);

  /// Só você destrava.
  bool get waitsYou => switch (this) {
    asking || blocked || ready => true,
    _ => false,
  };

  bool get isRunning => switch (this) {
    opening || listing || working || checking || fixing => true,
    _ => false,
  };

  bool get isOver => this == merged || this == dropped;

  /// Dá para tirar a bancada das mãos dele.
  bool get canTakeOver => switch (this) {
    listing || working || checking || fixing || asking => true,
    _ => false,
  };
}

enum DuoItemState {
  pending,
  doing,

  /// O maestro diz que fez; falta o Duo conferir.
  claimed,
  verified,
  removed;

  static DuoItemState fromWire(Object? raw) =>
      values.firstWhere((s) => s.name == raw, orElse: () => pending);
}

/// Um item da lista de pronto.
class DuoItem {
  const DuoItem({
    required this.id,
    required this.text,
    this.state = DuoItemState.pending,
    this.technical = false,
    this.note,
  });

  final String id;
  final String text;
  final DuoItemState state;

  /// Veio do maestro, que leu o código.
  final bool technical;

  /// O que provou, ou por que saiu ou voltou.
  final String? note;

  factory DuoItem.fromMap(Map<String, Object?> map) => DuoItem(
    id: map['id']! as String,
    text: map['text'] as String? ?? '',
    state: DuoItemState.fromWire(map['state']),
    technical: map['technical'] as bool? ?? false,
    note: map['note'] as String?,
  );
}

/// O que a bancada entregou.
class DuoDelivery {
  const DuoDelivery({
    required this.commit,
    this.files = 0,
    this.summary,
    this.approved = false,
    this.review,
  });

  final String commit;

  /// Quantos arquivos mudaram.
  final int files;
  final String? summary;
  final bool approved;
  final String? review;

  factory DuoDelivery.fromMap(Map<String, Object?> map) => DuoDelivery(
    commit: map['commit'] as String? ?? '',
    files: map['files'] as int? ?? 0,
    summary: map['summary'] as String?,
    approved: map['approved'] as bool? ?? false,
    review: map['review'] as String?,
  );
}

/// Uma tarefa que você pediu ao Duo.
class DuoJob {
  const DuoJob({
    required this.id,
    required this.title,
    required this.request,
    required this.project,
    required this.state,
    this.done = 0,
    this.total = 0,
    this.items = const [],
    this.workbench,
    this.branch,
    this.base,
    this.delivery,
    this.question,
    this.notice,
    this.createdAt = 0,
  });

  final String id;
  final String title;

  /// O que você pediu, nas suas palavras.
  final String request;

  /// O id do projeto.
  final String project;
  final DuoJobState state;

  /// Itens conferidos, de [total].
  final int done;
  final int total;
  final List<DuoItem> items;

  /// O id da bancada; nulo até ela abrir.
  final String? workbench;
  final String? branch;

  /// Para onde vai o merge.
  final String? base;
  final DuoDelivery? delivery;

  /// A pergunta que espera você.
  final String? question;

  /// Por que parou, ou por que o merge não saiu.
  final String? notice;

  /// Quando foi pedida, em ms.
  final int createdAt;

  /// Os que contam: o que saiu da lista não volta à conta.
  Iterable<DuoItem> get counted =>
      items.where((i) => i.state != DuoItemState.removed);

  factory DuoJob.fromMap(Map<String, Object?> map) => DuoJob(
    id: map['id']! as String,
    title: map['title'] as String? ?? '',
    request: map['request'] as String? ?? '',
    project: map['project'] as String? ?? '',
    state: DuoJobState.fromWire(map['state']),
    done: map['done'] as int? ?? 0,
    total: map['total'] as int? ?? 0,
    items: mapList(map['items'], DuoItem.fromMap),
    workbench: map['workbench'] as String?,
    branch: map['branch'] as String?,
    base: map['base'] as String?,
    delivery: switch (map['delivery']) {
      final Map<String, Object?> delivery => DuoDelivery.fromMap(delivery),
      _ => null,
    },
    question: map['question'] as String?,
    notice: map['notice'] as String?,
    createdAt: map['created_at'] as int? ?? 0,
  );
}

/// O que você decide numa tarefa.
enum DuoMove {
  takeOver('take_over'),
  handBack('hand_back'),

  /// Devolve pronta, para ele conferir.
  handBackDone('hand_back_done'),
  retry('retry'),

  /// Encerra sem merge.
  drop('drop'),
  merge('merge'),

  /// O merge já foi feito por fora.
  merged('merged');

  const DuoMove(this.wire);

  final String wire;
}
