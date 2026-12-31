import '../../../../commons/utils/wire.dart';

/// Em que pé está uma tarefa do Duo.
enum DuoJobState {
  /// A bancada está com ele, sem pedido.
  standby('standby'),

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

  /// Você deu o sim, e a bancada a leva para a principal do servidor.
  landing('landing'),
  merged('merged'),

  /// Concluída fora da principal: o que ela fez fica guardado, e abre.
  done('done'),

  /// Você desistiu dela.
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
    opening || listing || working || checking || fixing || landing => true,
    _ => false,
  };

  bool get isOver => isDone || this == dropped;

  /// Terminou com o que você pediu, na principal ou fora dela.
  bool get isDone => this == merged || this == done;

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

  /// Você aceitou como está, sem prova.
  waived,
  removed;

  /// Entra na conta dos prontos.
  bool get isDone => this == verified || this == waived;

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

/// O que se abre para ver o que a tarefa fez.
class DuoResult {
  const DuoResult({required this.tab, this.web = false});

  /// Endereço ou `preview:<arquivo>`, como a prévia o abre.
  final String tab;

  /// Uma página, que pode estar parada e precisar subir.
  final bool web;

  factory DuoResult.fromMap(Map<String, Object?> map) => DuoResult(
    tab: map['tab'] as String? ?? '',
    web: map['web'] as bool? ?? false,
  );
}

/// Um ponto que você confere se quiser. Não conta na lista.
class DuoCheck {
  const DuoCheck({required this.text, this.seen = false});

  final String text;
  final bool seen;

  factory DuoCheck.fromMap(Map<String, Object?> map) => DuoCheck(
    text: map['text'] as String? ?? '',
    seen: map['seen'] as bool? ?? false,
  );
}

/// Uma linha do registro da tarefa.
class DuoHappened {
  const DuoHappened({required this.at, required this.text});

  /// Quando, em ms.
  final int at;
  final String text;

  factory DuoHappened.fromMap(Map<String, Object?> map) => DuoHappened(
    at: map['at'] as int? ?? 0,
    text: map['text'] as String? ?? '',
  );
}

/// Por que a tarefa ainda não começou.
sealed class DuoWait {
  const DuoWait();

  static DuoWait? fromMap(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    return switch (raw['why']) {
      'held' => const DuoWaitHeld(),
      'after' => DuoWaitAfter([
        for (final id in (raw['tasks'] as List<Object?>? ?? const []))
          id! as String,
      ]),
      'full' => const DuoWaitFull(),
      _ => null,
    };
  }
}

/// Você mandou parar tudo.
class DuoWaitHeld extends DuoWait {
  const DuoWaitHeld();
}

/// Precisa do que estas tarefas vão pôr na principal.
class DuoWaitAfter extends DuoWait {
  const DuoWaitAfter(this.jobs);

  final List<String> jobs;
}

/// Todas as vagas estão ocupadas.
class DuoWaitFull extends DuoWait {
  const DuoWaitFull();
}

/// Por que ninguém trabalha numa tarefa que devia andar.
enum DuoPause {
  /// Os agentes pararam.
  stopped,

  /// A bancada espera o Duo decidir ou responder.
  deciding,

  /// Um pedido ou uma pergunta está aberta na tela de um agente.
  asking,

  /// O serviço do modelo falhou.
  failed;

  static DuoPause? fromWire(Object? raw) =>
      values.where((p) => p.name == raw).firstOrNull;
}

/// Uma tarefa que você pediu ao Duo.
class DuoJob {
  const DuoJob({
    required this.id,
    required this.title,
    required this.request,
    required this.project,
    required this.state,
    this.waits,
    this.pause,
    this.updating = false,
    this.done = 0,
    this.total = 0,
    this.items = const [],
    this.workbench,
    this.branch,
    this.base,
    this.link,
    this.inPlace = false,
    this.apart = false,
    this.stays = false,
    this.delivery,
    this.result,
    this.checks = const [],
    this.kept,
    this.question,
    this.notice,
    this.createdAt = 0,
    this.closedAt,
  });

  final String id;
  final String title;

  /// O que você pediu, nas suas palavras.
  final String request;

  /// O id do projeto.
  final String project;
  final DuoJobState state;

  /// Na fila: o que a segura.
  final DuoWait? waits;

  /// Devia andar e está parada: nenhum item está em andamento.
  final DuoPause? pause;

  /// Já estava pronta, e agora traz o que entrou na principal para ser
  /// conferida de novo.
  final bool updating;

  /// Itens conferidos ou aceitos por você, de [total].
  final int done;
  final int total;
  final List<DuoItem> items;

  /// O id da bancada; nulo até ela abrir.
  final String? workbench;
  final String? branch;

  /// Para onde vai o merge.
  final String? base;

  /// O pull request que a leva para lá, enquanto não entra.
  final String? link;

  /// Trabalha direto na pasta do projeto: o seu sim manda fazer o commit, e
  /// não há merge.
  final bool inPlace;

  /// Plano, pesquisa, design ou protótipo: não vai para a principal, e não
  /// pede o seu sim.
  final bool apart;

  /// A bancada continua com ele depois deste pedido.
  final bool stays;
  final DuoDelivery? delivery;

  /// Nulo quando não há o que abrir.
  final DuoResult? result;

  /// O que conferir antes do sim, se você quiser.
  final List<DuoCheck> checks;

  /// Já entrou, e a bancada ficou: o que só existe nela.
  final String? kept;

  /// A pergunta que espera você.
  final String? question;

  /// Por que parou, ou por que o merge não saiu.
  final String? notice;

  /// Quando foi pedida, em ms.
  final int createdAt;

  /// Quando terminou, em ms; nulo na aberta.
  final int? closedAt;

  /// Os que contam: o que saiu da lista não volta à conta.
  Iterable<DuoItem> get counted =>
      items.where((i) => i.state != DuoItemState.removed);

  /// Os itens em que a bancada está agora. Vazio quando ela não disse.
  Iterable<DuoItem> get underway =>
      items.where((i) => i.state == DuoItemState.doing);

  factory DuoJob.fromMap(Map<String, Object?> map) => DuoJob(
    id: map['id']! as String,
    title: map['title'] as String? ?? '',
    request: map['request'] as String? ?? '',
    project: map['project'] as String? ?? '',
    state: DuoJobState.fromWire(map['state']),
    waits: DuoWait.fromMap(map['waits']),
    pause: DuoPause.fromWire(map['pause']),
    updating: map['updating'] as bool? ?? false,
    done: map['done'] as int? ?? 0,
    total: map['total'] as int? ?? 0,
    items: mapList(map['items'], DuoItem.fromMap),
    workbench: map['workbench'] as String?,
    branch: map['branch'] as String?,
    base: map['base'] as String?,
    link: map['link'] as String?,
    inPlace: map['in_place'] as bool? ?? false,
    apart: map['apart'] as bool? ?? false,
    stays: map['stays'] as bool? ?? false,
    delivery: switch (map['delivery']) {
      final Map<String, Object?> delivery => DuoDelivery.fromMap(delivery),
      _ => null,
    },
    result: switch (map['result']) {
      final Map<String, Object?> result => DuoResult.fromMap(result),
      _ => null,
    },
    checks: mapList(map['checks'], DuoCheck.fromMap),
    kept: map['kept'] as String?,
    question: map['question'] as String?,
    notice: map['notice'] as String?,
    createdAt: map['created_at'] as int? ?? 0,
    closedAt: map['closed_at'] as int?,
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
  merged('merged'),

  /// Apaga a bancada que ficou, com o que só existe nela.
  clear('clear'),

  /// Tira do histórico, ou põe de volta.
  hide('hide'),
  unhide('unhide');

  const DuoMove(this.wire);

  final String wire;
}
