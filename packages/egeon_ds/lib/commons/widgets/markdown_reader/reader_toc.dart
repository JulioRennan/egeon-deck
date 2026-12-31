part of 'markdown_reader.dart';

/// "Neste documento": os títulos, o da leitura em destaque e o ponto laranja
/// na seção com pergunta aberta. Clicar leva até ela.
class _Toc extends StatefulWidget {
  const _Toc({
    required this.sections,
    required this.current,
    required this.onJump,
  });

  final List<MarkdownSection> sections;
  final ValueNotifier<int> current;
  final ValueChanged<int> onJump;

  @override
  State<_Toc> createState() => _TocState();
}

class _TocState extends State<_Toc> {
  final _scroll = ScrollController();

  /// As entradas do índice (títulos até `###`) e a posição de cada seção
  /// nele.
  late List<(int, MarkdownSection)> _shown;
  late Map<int, int> _rowOf;
  late int _top;

  /// Uma linha mais o vão até a próxima: a lista tem altura fixa por item.
  static const _extent = EgeonEditorSize.row + EgeonSpace.s1;

  @override
  void initState() {
    super.initState();
    _index();
    widget.current.addListener(_follow);
  }

  @override
  void didUpdateWidget(_Toc old) {
    super.didUpdateWidget(old);
    if (old.sections != widget.sections) _index();
    if (old.current != widget.current) {
      old.current.removeListener(_follow);
      widget.current.addListener(_follow);
    }
  }

  void _index() {
    _shown = [
      for (final (i, s) in widget.sections.indexed)
        if (s.level <= 3) (i, s),
    ];
    _rowOf = {for (final (row, e) in _shown.indexed) e.$1: row};
    // O nível mais alto do documento é a margem; cada nível abaixo recua.
    _top = _shown.fold<int>(6, (low, e) => e.$2.level < low ? e.$2.level : low);
  }

  @override
  void dispose() {
    widget.current.removeListener(_follow);
    _scroll.dispose();
    super.dispose();
  }

  /// Onde a animação em curso vai parar: a folga se mede contra ela, e um
  /// alvo novo no meio do caminho não faz o índice ir e voltar.
  double? _aim;

  /// O clique já mostra a seção: a troca que ele causa não rola o índice.
  var _clicked = false;

  void _press(int index) {
    if (widget.current.value != index) _clicked = true;
    widget.onJump(index);
  }

  /// Índice maior que a tela: a seção da leitura fica perto do centro. Entre
  /// 35% e 65% da altura ela anda sem o índice rolar; saindo dessa faixa, ele
  /// desliza até ela ficar no centro, dentro dos limites da lista.
  void _follow() {
    if (_clicked) {
      _clicked = false;
      return;
    }
    final row = _rowOf[widget.current.value];
    if (row == null || !_scroll.hasClients) return;
    final position = _scroll.position;
    final view = position.viewportDimension;
    if (view <= 0) return;
    final at = _aim ?? position.pixels;
    final middle = row * _extent + _extent / 2;
    final share = (middle - at) / view;
    if (share >= EgeonPreviewSize.tocFollowTop &&
        share <= EgeonPreviewSize.tocFollowBottom) {
      return;
    }
    final target = (middle - view * EgeonPreviewSize.tocFollowAnchor).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - at).abs() < 0.5) return;
    _aim = target;
    unawaited(
      _scroll
          .animateTo(
            target,
            duration: EgeonMotion.follow,
            curve: EgeonMotion.followCurve,
          )
          .whenComplete(() {
            if (_aim == target) _aim = null;
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.caption.copyWith(fontWeight: FontWeight.w400);
    final padding = EgeonPreviewSize.tocPadding;
    return Container(
      key: const ValueKey('preview-toc'),
      width: EgeonPreviewSize.toc,
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: c.lineSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              padding.left + EgeonPreviewSize.tocMark,
              padding.top,
              padding.right,
              EgeonSpace.s3,
            ),
            child: Text(
              'Neste documento',
              style: style.copyWith(
                color: c.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(
                padding.left,
                0,
                padding.right,
                padding.bottom,
              ),
              itemExtent: _extent,
              itemCount: _shown.length,
              itemBuilder: (context, row) {
                final (i, s) = _shown[row];
                return Align(
                  alignment: Alignment.topCenter,
                  child: _TocItem(
                    index: i,
                    section: s,
                    depth: s.level - _top,
                    current: widget.current,
                    style: style,
                    onJump: _press,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Uma linha do índice: 28 de altura, recuo por nível, a marca à esquerda na
/// seção da leitura e o título inteiro no tooltip quando não cabe. Só ela
/// reconstrói quando deixa de ser (ou passa a ser) a seção da leitura.
class _TocItem extends StatefulWidget {
  const _TocItem({
    required this.index,
    required this.section,
    required this.depth,
    required this.current,
    required this.style,
    required this.onJump,
  });

  final int index;
  final MarkdownSection section;
  final int depth;
  final ValueNotifier<int> current;
  final TextStyle style;
  final ValueChanged<int> onJump;

  @override
  State<_TocItem> createState() => _TocItemState();
}

class _TocItemState extends State<_TocItem> {
  late bool _current = widget.current.value == widget.index;

  @override
  void initState() {
    super.initState();
    widget.current.addListener(_changed);
  }

  @override
  void didUpdateWidget(_TocItem old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) {
      old.current.removeListener(_changed);
      widget.current.addListener(_changed);
    }
    _current = widget.current.value == widget.index;
  }

  @override
  void dispose() {
    widget.current.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final now = widget.current.value == widget.index;
    if (now != _current) setState(() => _current = now);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final section = widget.section;
    final depth = widget.depth;
    return Pressable(
      key: ValueKey('toc-${widget.index}'),
      onPressed: () => widget.onJump(widget.index),
      builder: (context, p) {
        final text = widget.style.copyWith(
          color: _current || p.hovered
              ? c.textPrimary
              : depth > 0
              ? c.textMuted
              : c.textSecondary,
          fontWeight: _current ? FontWeight.w500 : FontWeight.w400,
        );
        return SizedBox(
          height: EgeonEditorSize.row,
          child: Row(
            children: [
              Container(
                key: _current ? const ValueKey('toc-current') : null,
                width: EgeonSpace.s05,
                height: EgeonSpace.s4,
                decoration: BoxDecoration(
                  color: _current ? c.accent : EgeonColors.clear,
                  borderRadius: BorderRadius.circular(EgeonSpace.s05),
                ),
              ),
              SizedBox(
                width:
                    EgeonPreviewSize.tocMark -
                    EgeonSpace.s05 +
                    depth * EgeonPreviewSize.tocIndent,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final label = Text(
                      section.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text,
                    );
                    // O corte só se mede com o mouse em cima: medir cada
                    // linha a cada quadro custava mais que o índice inteiro.
                    if (!p.hovered) return label;
                    final painter = TextPainter(
                      text: TextSpan(text: section.title, style: text),
                      maxLines: 1,
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                    )..layout(maxWidth: box.maxWidth);
                    final cut = painter.didExceedMaxLines;
                    painter.dispose();
                    return cut
                        ? Tooltip(message: section.title, child: label)
                        : label;
                  },
                ),
              ),
              if (section.question)
                Padding(
                  padding: const EdgeInsets.only(left: EgeonSpace.s2),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: c.attention,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
