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

/// ✓: o bloco já foi tratado (comentário enviado).
final class ReaderDone extends ReaderBadge {
  const ReaderDone();
}

/// Um bloco com o marcador de 20 à esquerda: o selo e, no hover, o balão
/// que age sobre o bloco inteiro.
class _BlockRow extends StatefulWidget {
  const _BlockRow({
    required this.block,
    required this.style,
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
  ({VoidCallback tap, Offset at})? _press;

  void _down(PointerDownEvent e) {
    _press = null;
    if (e.buttons != kPrimaryButton) return;
    final hits = HitTestResult();
    GestureBinding.instance.hitTestInView(hits, e.position, e.viewId);
    for (final entry in hits.path) {
      if (entry.target case MdHighlightSpan(
        highlight: MdHighlight(:final onTap?),
      )) {
        _press = (tap: onTap, at: e.position);
        return;
      }
    }
  }

  void _up(PointerUpEvent e) {
    final press = _press;
    _press = null;
    if (press == null) return;
    if ((e.position - press.at).distance < EgeonPreviewSize.markClickSlop) {
      press.tap();
    }
  }

  List<MdHighlight> _highlights(EgeonColors c) => [
    for (final mark in widget.marks)
      if ((mark.id, mark.tint) case (final id?, _?))
        MdHighlight(
          mark.range,
          style: c.previewPending(hot: _isLit(id)),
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
          background: c.accentSoft,
          child: Text(
            numbers.label,
            style: EgeonEditorType.tag.copyWith(color: c.accent),
          ),
        ),
      ),
      (ReaderDone(), _) => _Marker(
        key: const ValueKey('marker-sent'),
        background: c.steelActive,
        child: EgIcon.scaled(
          EgIcons.check,
          dimension: 10,
          color: c.textSecondary,
        ),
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
    const markerTop = 2.0;
    final content = Padding(
      padding: EdgeInsets.only(top: widget.top, bottom: widget.bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: EgeonPreviewSize.markerOffset,
            child: marker == null
                ? null
                : Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: markerTop),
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
                    // Ao lado do selo, sem passar por cima dele.
                    left:
                        EgeonPreviewSize.marker +
                        EgeonPreviewSize.railGap +
                        k * EgeonPreviewSize.railStep,
                    width: EgeonPreviewSize.rail,
                    top: rail.start ? widget.top : 0,
                    bottom: rail.end ? widget.bottom : 0,
                    child: ColoredBox(
                      color: c.previewRail(hot: _isLit(rail.id)),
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

class _Marker extends StatelessWidget {
  const _Marker({required this.background, required this.child, super.key});

  final Color background;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: EgeonPreviewSize.marker),
    height: EgeonPreviewSize.marker,
    padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s05),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(EgeonRadius.sm),
    ),
    // Só a largura do conteúdo: com `alignment` o selo tomava a coluna toda
    // e a faixa do comentário não tinha onde ficar ao lado dele.
    child: Center(widthFactor: 1, child: child),
  );
}
