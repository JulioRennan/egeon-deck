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

/// O selo de um bloco na coluna do marcador.
sealed class ReaderBadge {
  const ReaderBadge();
}

/// Os números dos trechos juntados no bloco, cada um o seu (1, 2, 3… na
/// ordem de quem monta): o mouse nele acende todos os do bloco.
final class ReaderNumbers extends ReaderBadge {
  const ReaderNumbers(this.numbers);

  final List<int> numbers;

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
    required this.onRemove,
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

  /// Apaga o trecho de número [int]: com ele, o selo numerado vira a
  /// lixeira com o mouse em cima.
  final ValueChanged<int>? onRemove;

  @override
  State<_BlockRow> createState() => _BlockRowState();
}

class _BlockRowState extends State<_BlockRow> {
  var _hover = false;

  /// O mouse no selo: todos os trechos do bloco ficam mais fortes.
  var _badgeHover = false;

  /// O trecho com o mouse em cima.
  Object? _hot;

  @override
  void didUpdateWidget(_BlockRow old) {
    super.didUpdateWidget(old);
    // Selo e trecho que saem da tela não avisam a saída do mouse.
    if (!widget.marks.any((m) => m.tint != null)) _badgeHover = false;
    if (!widget.marks.any((m) => m.id != null && identical(m.id, _hot))) {
      _hot = null;
    }
  }

  void _hotChanged(Object id, bool on) {
    // O trecho que some da tela (enviado, ou o bloco que saiu da lista)
    // avisa a saída do mouse depois do fim.
    if (!mounted) return;
    final next = on ? id : (identical(_hot, id) ? null : _hot);
    if (!identical(next, _hot)) setState(() => _hot = next);
  }

  List<MdHighlight> _highlights(EgeonColors c) => [
    for (final mark in widget.marks)
      if ((mark.id, mark.tint) case (final id?, final tint?))
        MdHighlight(
          mark.range,
          style: c.previewPending(
            tint,
            hot: _badgeHover || identical(_hot, id),
          ),
          onTap: widget.onMarkTap == null
              ? null
              : () => widget.onMarkTap!(mark),
          onHover: (on) => _hotChanged(id, on),
        )
      else
        MdHighlight(mark.range, style: c.previewDraft),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final block = widget.block;
    final onBlock = block is MdRule ? null : widget.onBlock;
    final remove = widget.onRemove;
    final Widget? marker = switch ((widget.badge, _hover)) {
      (final ReaderNumbers numbers, _) => MouseRegion(
        onEnter: (_) => setState(() => _badgeHover = true),
        onExit: (_) {
          if (mounted) setState(() => _badgeHover = false);
        },
        child: remove != null && _badgeHover
            ? Tooltip(
                message: numbers.numbers.length == 1
                    ? 'Apagar o comentário ${numbers.numbers.single}'
                    : 'Apagar um comentário',
                child: _Marker(
                  key: const ValueKey('marker-delete'),
                  background: c.dangerSoft,
                  child: EgIcon(EgIcons.trash, size: 12, color: c.danger),
                ),
              )
            : _Marker(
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
        child: EgIcon(EgIcons.check, size: 10, color: c.textSecondary),
      ),
      (null, true) when onBlock != null => _Marker(
        key: const ValueKey('marker-comment'),
        background: c.steel,
        child: EgIcon(EgIcons.message, size: 12, color: c.textSecondary),
      ),
      _ => null,
    };
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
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
                        padding: const EdgeInsets.only(top: 2),
                        child: switch ((widget.badge, remove)) {
                          // O selo numerado apaga: um só, direto; vários, a
                          // escolha de qual.
                          (final ReaderNumbers numbers, final remove?) =>
                            Builder(
                              builder: (anchor) => Pressable(
                                onPressed: () =>
                                    _remove(anchor, numbers.numbers, remove),
                                semanticLabel: 'Apagar comentário',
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
          ],
        ),
      ),
    );
  }
}

void _remove(BuildContext anchor, List<int> numbers, ValueChanged<int> remove) {
  if (numbers.length == 1) return remove(numbers.single);
  final box = anchor.findRenderObject()! as RenderBox;
  showMenu(
    anchor,
    anchor: box.localToGlobal(Offset.zero) & box.size,
    items: [
      for (final n in numbers)
        MenuItem(
          'Apagar o comentário $n',
          icon: EgIcons.trash,
          onSelected: () => remove(n),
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
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(EgeonRadius.sm),
    ),
    child: child,
  );
}
