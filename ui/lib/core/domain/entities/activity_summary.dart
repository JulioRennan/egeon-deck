/// Os avisos de uma bancada: quantos agentes trabalham, esperam por você ou
/// terminaram. Chega pronto do core Rust; a UI só mostra.
class ActivitySummary {
  const ActivitySummary({
    this.starting = 0,
    this.working = 0,
    this.background = 0,
    this.attention = 0,
    this.done = 0,
  });

  static const none = ActivitySummary();

  final int starting;
  final int working;
  final int background;
  final int attention;
  final int done;

  bool get isWorking => working > 0 || starting > 0;
  bool get wantsAttention => attention > 0;

  /// Só terminais subindo, nada mais a dizer: é a bancada se preparando.
  bool get isPreparing =>
      starting > 0 &&
      working == 0 &&
      background == 0 &&
      attention == 0 &&
      done == 0;

  /// Os estados que a bancada tem agora, na ordem fixa em que a barra aberta
  /// os escreve e o trilho escolhe o do canto: pedido, terminou, trabalho e
  /// segundo plano. Vazio é bancada parada.
  List<BenchState> get states => [
    if (attention > 0) BenchState.attention,
    if (done > 0) BenchState.done,
    if (isPreparing)
      BenchState.preparing
    else if (isWorking)
      BenchState.working,
    if (background > 0) BenchState.background,
  ];

  /// A borda da bancada (o `AttentionRing.tone` do Swift): laranja quando
  /// pede você, verde quando terminou; laranja vence verde, porque um pede
  /// coisa e o outro só informa. Nulo, sem borda.
  BenchState? get ring => attention > 0
      ? BenchState.attention
      : done > 0
      ? BenchState.done
      : null;

  /// O texto de um estado, o mesmo na barra aberta e na dica do trilho.
  String label(BenchState state) => switch (state) {
    BenchState.attention => '$attention esperando você',
    BenchState.done => done == 1 ? '1 terminou' : '$done terminaram',
    BenchState.preparing => 'preparando…',
    BenchState.working => '${working + starting} em trabalho',
    BenchState.background => '$background em segundo plano',
  };

  factory ActivitySummary.fromMap(Map<String, Object?> map) => ActivitySummary(
    starting: map['starting'] as int? ?? 0,
    working: map['working'] as int? ?? 0,
    background: map['background'] as int? ?? 0,
    attention: map['attention'] as int? ?? 0,
    done: map['done'] as int? ?? 0,
  );

  Map<String, Object?> toMap() => {
    'starting': starting,
    'working': working,
    'background': background,
    'attention': attention,
    'done': done,
  };

  @override
  bool operator ==(Object other) =>
      other is ActivitySummary &&
      other.starting == starting &&
      other.working == working &&
      other.background == background &&
      other.attention == attention &&
      other.done == done;

  @override
  int get hashCode =>
      Object.hash(starting, working, background, attention, done);
}

/// Um estado da bancada na barra lateral. `background` é quem parou esperando
/// um vizinho ou um processo de fundo: a ampulheta.
enum BenchState { attention, done, preparing, working, background }
