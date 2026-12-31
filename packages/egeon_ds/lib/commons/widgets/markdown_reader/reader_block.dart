part of 'markdown_reader.dart';

/// Um trecho realçado num bloco do [MarkdownReader]. Com [tint], é um trecho
/// dado (um comentário juntado) na cor de quem o recebe, que responde ao
/// clique ([MarkdownReader.onMarkTap]) e acende com o mouse; sem, é o trecho
/// em edição, só pintado.
class ReaderMark {
  const ReaderMark({
    required Object this.id,
    required this.block,
    required this.range,
    required Color this.tint,
  });

  const ReaderMark.draft({required this.block, required this.range})
    : id = null,
      tint = null;

  /// Quem é o trecho para quem o deu: o clique o devolve.
  final Object? id;
  final int block;
  final MdMark range;
  final Color? tint;
}

/// Um pedaço da faixa de um trecho que cobre vários blocos: começa no texto
/// do primeiro ([start]) e termina no selo do último ([end]).
typedef _Rail = ({Object id, Color tint, bool start, bool end});

/// O selo de um bloco na coluna do marcador.
sealed class ReaderBadge {
  const ReaderBadge();
}

/// Os números dos trechos que terminam no bloco, cada um o seu (1, 2, 3…
/// na ordem de quem monta): o mouse nele acende esses trechos inteiros, em
/// todos os blocos que cobrem ([ids], os [ReaderMark.id] deles; sem eles,
/// os trechos do bloco).
final class ReaderNumbers extends ReaderBadge {
  const ReaderNumbers(this.numbers, {this.ids = const []});

  final List<int> numbers;
  final List<Object> ids;

  /// O que o selo diz: o número, dois juntos ("1,3") ou o primeiro com o
  /// resto ("2+"), para caber na coluna do marcador.
  String get label => switch (numbers) {
    [final one] => '$one',
    [final a, final b] => '$a,$b',
    [final first, ...] => '$first+',
    [] => '',
  };
}

/// Em que pé está o pedido feito num bloco (decisão 164); [label] diz por
/// extenso, na dica do mouse e ao leitor de tela.
sealed class ReaderStatus extends ReaderBadge {
  const ReaderStatus(this.label, {this.onPressed});

  final String label;
  final VoidCallback? onPressed;
}

/// O agente está com o pedido: gira, na cor dele.
final class ReaderWorking extends ReaderStatus {
  const ReaderWorking(super.label, {required this.tint, super.onPressed});

  final Color tint;
}

/// O agente precisa de você. No dedo, tocar no texto do bloco também age.
final class ReaderAsking extends ReaderStatus {
  const ReaderAsking(super.label, {super.onPressed});
}

/// O agente parou no meio. No dedo, tocar no texto do bloco também age.
final class ReaderFailed extends ReaderStatus {
  const ReaderFailed(super.label, {super.onPressed});
}

/// ✓: o agente terminou. Some sozinho pouco depois de visto, e aí [onSeen].
final class ReaderDone extends ReaderStatus {
  const ReaderDone(super.label, {this.onSeen});

  final VoidCallback? onSeen;
}

/// Um bloco com o marcador de 20 à esquerda: o selo e, no hover, o balão
/// que age sobre o bloco inteiro.
class _BlockRow extends StatefulWidget {
  const _BlockRow({
    required this.block,
    required this.style,
    required this.marker,
    required this.touch,
    required this.top,
    required this.bottom,
    required this.badge,
    required this.marks,
    required this.onMarkTap,
    required this.onBlock,
    required this.onLink,
    required this.arrival,
    required this.onArrived,
    required this.onNumber,
    required this.lit,
    required this.rails,
    super.key,
  });

  final MdBlock block;
  final MdStyle style;

  /// A largura da coluna do marcador; zero, ela não existe.
  final double marker;

  /// Na mão: o selo redondo na margem, na cor de quem recebe.
  final bool touch;
  final double top;
  final double bottom;
  final ReaderBadge? badge;
  final List<ReaderMark> marks;
  final ValueChanged<ReaderMark>? onMarkTap;
  final VoidCallback? onBlock;
  final ValueChanged<String>? onLink;

  /// A chegada em curso do bloco, se o agente acabou de escrevê-lo.
  final int? arrival;
  final ValueChanged<int> onArrived;

  /// O clique no selo numerado: o número escolhido (um só, direto; vários,
  /// pelo menu).
  final ValueChanged<int>? onNumber;

  /// Os trechos acesos pelo mouse, repartidos por todos os blocos: o
  /// comentário de três blocos acende inteiro.
  final ValueNotifier<List<Object>> lit;

  /// A faixa de cada trecho que passa por mais de um bloco, na coluna do
  /// marcador: contínua do começo do trecho até o selo.
  final List<_Rail> rails;

  @override
  State<_BlockRow> createState() => _BlockRowState();
}

class _BlockRowState extends State<_BlockRow> {
  var _hover = false;

  /// Os trechos deste bloco que o selo acende.
  List<Object> get _badgeIds => switch (widget.badge) {
    ReaderNumbers(:final ids) when ids.isNotEmpty => ids,
    _ => [for (final m in widget.marks) ?m.id],
  };

  /// A cor de quem recebe os trechos deste bloco.
  Color? get _tint => widget.marks.map((m) => m.tint).nonNulls.firstOrNull;

  bool _isLit(Object id) => widget.lit.value.any((l) => identical(l, id));

  @override
  void initState() {
    super.initState();
    widget.lit.addListener(_relit);
  }

  @override
  void didUpdateWidget(_BlockRow old) {
    super.didUpdateWidget(old);
    if (!identical(old.lit, widget.lit)) {
      old.lit.removeListener(_relit);
      widget.lit.addListener(_relit);
    }
  }

  @override
  void dispose() {
    widget.lit.removeListener(_relit);
    super.dispose();
  }

  void _relit() {
    if (!mounted) return;
    if (widget.marks.any((m) => m.id != null) || widget.rails.isNotEmpty) {
      setState(() {});
    }
  }

  void _light(List<Object> ids, bool on) {
    // O trecho que some da tela (enviado, ou o bloco que saiu da lista)
    // avisa a saída do mouse depois do fim.
    if (!mounted) return;
    final now = widget.lit.value;
    if (on) {
      widget.lit.value = ids;
    } else if (now.length == ids.length &&
        now.indexed.every((e) => identical(e.$2, ids[e.$1]))) {
      widget.lit.value = const [];
    }
  }

  /// O trecho em que o botão desceu, e onde: soltar perto é o clique nele.
  ({VoidCallback tap, Offset at, Duration since})? _press;

  void _down(PointerDownEvent e) {
    _press = null;
    if (e.buttons != kPrimaryButton) return;
    final hits = HitTestResult();
    GestureBinding.instance.hitTestInView(hits, e.position, e.viewId);
    for (final entry in hits.path) {
      if (entry.target case MdHighlightSpan(
        highlight: MdHighlight(:final onTap?),
      )) {
        _press = (tap: onTap, at: e.position, since: e.timeStamp);
        return;
      }
      // Um link é do link.
      if (entry.target case TextSpan(recognizer: _?)) return;
    }
    if (!widget.touch) return;
    // O sinal na margem é pequeno para o dedo.
    if (widget.badge
        case ReaderAsking(:final onPressed?) ||
            ReaderFailed(:final onPressed?)) {
      _press = (tap: onPressed, at: e.position, since: e.timeStamp);
    }
  }

  void _up(PointerUpEvent e) {
    final press = _press;
    _press = null;
    if (press == null) return;
    // O dedo treme mais que o mouse, e segurar é escolher um trecho novo.
    if (e.kind == PointerDeviceKind.touch &&
        e.timeStamp - press.since >= kLongPressTimeout) {
      return;
    }
    final slop = e.kind == PointerDeviceKind.touch
        ? kTouchSlop
        : EgeonPreviewSize.markClickSlop;
    if ((e.position - press.at).distance < slop) press.tap();
  }

  List<MdHighlight> _highlights(EgeonColors c) => [
    for (final mark in widget.marks)
      if ((mark.id, mark.tint) case (final id?, final tint?))
        MdHighlight(
          mark.range,
          style: widget.touch
              ? c.previewPendingTouch(tint)
              : c.previewPending(hot: _isLit(id)),
          onTap: widget.onMarkTap == null
              ? null
              : () => widget.onMarkTap!(mark),
          onHover: (on) => _light([id], on),
        )
      else
        MdHighlight(mark.range, style: c.previewDraft),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final block = widget.block;
    final onBlock = block is MdRule ? null : widget.onBlock;
    final onNumber = widget.onNumber;
    final Widget? marker = switch ((widget.badge, _hover)) {
      (final ReaderNumbers numbers, _) => MouseRegion(
        onEnter: (_) => _light(_badgeIds, true),
        onExit: (_) => _light(_badgeIds, false),
        child: _Marker(
          key: const ValueKey('marker-count'),
          round: widget.touch,
          background: widget.touch ? _tint ?? c.accent : c.accentSoft,
          child: Text(
            numbers.label,
            style: EgeonEditorType.tag.copyWith(
              color: widget.touch ? c.obsidian : c.accent,
            ),
          ),
        ),
      ),
      (final ReaderStatus status, _) => _StatusMark(
        status,
        touch: widget.touch,
      ),
      (null, true) when onBlock != null => _Marker(
        key: const ValueKey('marker-comment'),
        background: c.steel,
        child: EgIcon(
          EgIcons.message,
          size: EgIconSize.xs,
          color: c.textSecondary,
        ),
      ),
      _ => null,
    };
    final markerTop = widget.touch ? EgeonSpace.s1 : EgeonSpace.s05;
    final content = Padding(
      padding: EdgeInsets.only(top: widget.top, bottom: widget.bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: widget.marker,
            child: marker == null
                ? null
                : Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: EdgeInsets.only(top: markerTop),
                      child: switch ((widget.badge, onNumber)) {
                        // O selo numerado abre o comentário dele: um só,
                        // direto; vários, a escolha de qual.
                        (final ReaderNumbers numbers, final onNumber?) =>
                          Builder(
                            builder: (anchor) => Pressable(
                              onPressed: () =>
                                  _pick(anchor, numbers.numbers, onNumber),
                              semanticLabel: 'Abrir o comentário',
                              builder: (context, _) => marker,
                            ),
                          ),
                        (ReaderStatus(:final onPressed?, :final label), _) =>
                          Pressable(
                            onPressed: onPressed,
                            semanticLabel: label,
                            builder: (context, _) => marker,
                          ),
                        _ when onBlock != null => Pressable(
                          onPressed: onBlock,
                          semanticLabel: 'Comentar',
                          builder: (context, _) => marker,
                        ),
                        _ => marker,
                      },
                    ),
                  ),
          ),
          Expanded(
            child: Listener(
              onPointerDown: _down,
              onPointerUp: _up,
              onPointerCancel: (_) => _press = null,
              child: _Arrival(
                stamp: widget.arrival,
                onSettled: widget.onArrived,
                child: MdBlockView(
                  block: block,
                  style: widget.style,
                  onLink: widget.onLink,
                  highlights: _highlights(c),
                  alertAction: (alert) =>
                      alert.kind == MdAlertKind.question && onBlock != null
                      ? Pressable(
                          key: const ValueKey('preview-answer'),
                          onPressed: onBlock,
                          builder: (context, s) => Text(
                            'Responder',
                            style: widget.style.base.copyWith(
                              color: s.hovered ? c.accentHover : c.accent,
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: widget.rails.isEmpty
          ? content
          : Stack(
              children: [
                for (final (k, rail) in widget.rails.indexed)
                  Positioned(
                    key: ValueKey('rail-$k'),
                    // Ao lado do selo, sem passar por cima dele; na mão, onde
                    // só há a margem, sai de baixo dele.
                    left: widget.touch
                        ? widget.marker -
                              EgeonPreviewSize.rail * 2 -
                              k * EgeonPreviewSize.railStep
                        : EgeonPreviewSize.marker +
                              EgeonPreviewSize.railGap +
                              k * EgeonPreviewSize.railStep,
                    width: EgeonPreviewSize.rail,
                    top: rail.start ? widget.top : 0,
                    bottom: rail.end ? widget.bottom : 0,
                    child: ColoredBox(
                      color: widget.touch
                          ? rail.tint
                          : c.previewRail(hot: _isLit(rail.id)),
                    ),
                  ),
                content,
              ],
            ),
    );
  }
}

void _pick(BuildContext anchor, List<int> numbers, ValueChanged<int> pick) {
  if (numbers.length == 1) return pick(numbers.single);
  final box = anchor.findRenderObject()! as RenderBox;
  showMenu(
    anchor,
    anchor: box.localToGlobal(Offset.zero) & box.size,
    items: [
      for (final n in numbers)
        MenuItem(
          'Comentário $n',
          icon: EgIcons.message,
          onSelected: () => pick(n),
        ),
    ],
  );
}

/// O sinal de um pedido: sem fundo, para não parecer um número.
class _StatusMark extends StatelessWidget {
  const _StatusMark(this.status, {required this.touch});

  final ReaderStatus status;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final small = touch ? 14.0 : 12.0;
    final large = touch ? 16.0 : 14.0;
    final (key, child) = switch (status) {
      ReaderWorking(:final tint) => (
        'marker-working',
        Spinner(size: small, color: tint),
      ),
      ReaderAsking() => (
        'marker-asking',
        EgIcon.scaled(EgIcons.alert, dimension: large, color: c.attention),
      ),
      ReaderFailed() => (
        'marker-failed',
        EgIcon.scaled(EgIcons.alert, dimension: large, color: c.danger),
      ),
      ReaderDone(:final onSeen) => (
        'marker-done',
        _Passing(
          onSeen: onSeen,
          child: EgIcon.scaled(
            EgIcons.check,
            dimension: small,
            color: c.success,
          ),
        ),
      ),
    };
    final mark = Semantics(
      label: status.label,
      child: _Marker(
        key: ValueKey(key),
        round: touch,
        background: EgeonColors.clear,
        child: child,
      ),
    );
    return touch ? mark : Tooltip(message: status.label, child: mark);
  }
}

/// Fica à vista por um tempo, some e avisa. O relógio é o da tela: escondida,
/// ela não conta.
class _Passing extends StatefulWidget {
  const _Passing({required this.onSeen, required this.child});

  final VoidCallback? onSeen;
  final Widget child;

  @override
  State<_Passing> createState() => _PassingState();
}

class _PassingState extends State<_Passing>
    with SingleTickerProviderStateMixin {
  late final _clock =
      AnimationController(
        vsync: this,
        duration: EgeonMotion.doneMark,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onSeen?.call();
      });
  late final _shown = ReverseAnimation(
    CurvedAnimation(parent: _clock, curve: const Interval(0.9, 1)),
  );

  @override
  void initState() {
    super.initState();
    if (widget.onSeen != null) _clock.forward();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _shown, child: widget.child);
}

class _Marker extends StatelessWidget {
  const _Marker({
    required this.background,
    required this.child,
    this.round = false,
    super.key,
  });

  final Color background;
  final Widget child;
  final bool round;

  double get _size =>
      round ? EgeonPreviewSize.touchMarker : EgeonPreviewSize.marker;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minWidth: _size),
    height: _size,
    padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s05),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(
        round ? EgeonRadius.full : EgeonRadius.sm,
      ),
    ),
    // Só a largura do conteúdo: com `alignment` o selo tomava a coluna toda
    // e a faixa do comentário não tinha onde ficar ao lado dele.
    child: Center(widthFactor: 1, child: child),
  );
}
