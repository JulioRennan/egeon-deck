import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../core/domain/entities/bench_panels.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// Os painéis abertos de uma bancada lado a lado (decisão 102), na ordem
/// dela. O canvas é o elástico; sem ele, o arquivos; sem os dois, o chat.
/// Entre dois painéis, a divisória de 1 px: no hover acende, arrastar
/// redimensiona os vizinhos e o botão do meio os troca de lugar. Com um ícone
/// do cabeçalho em arrasto ([dragging]), as bordas onde ele pode cair.
class PanelRow extends StatefulWidget {
  const PanelRow({
    required this.panels,
    required this.filesWidth,
    required this.builder,
    required this.onSwap,
    required this.onResize,
    this.dragging,
    this.dragSlot,
    this.onHoverSlot,
    this.onDrop,
    this.onCancelDrag,
    super.key,
  });

  final BenchPanels panels;

  /// A largura guardada do arquivos (o `sideWidth` do editor).
  final double filesWidth;
  final Widget Function(BuildContext context, PanelKind panel) builder;
  final void Function(PanelKind left, PanelKind right) onSwap;
  final void Function({double? chat, double? files}) onResize;

  /// O painel cujo ícone está em arrasto; nulo, nenhum.
  final PanelKind? dragging;

  /// A posição acesa no arrasto.
  final int? dragSlot;
  final ValueChanged<int?>? onHoverSlot;
  final void Function(PanelKind panel, int slot)? onDrop;
  final VoidCallback? onCancelDrag;

  static const minCanvas = 340.0;
  static const minChat = 360.0;
  static const minFiles = 420.0;
  static const chatDefault = 460.0;
  static const chatWithThree = 420.0;
  static const filesDefault = 760.0;
  static const filesWithThree = 560.0;

  /// O chat sozinho fica no meio, com a conversa e a coluna dela.
  static const chatAloneMax = 1184.0;

  /// A faixa sensível da divisória, de cada lado do fio.
  static const grab = 6.0;

  static double minOf(PanelKind p) => switch (p) {
    PanelKind.canvas => minCanvas,
    PanelKind.chat => minChat,
    PanelKind.files => minFiles,
  };

  /// Os painéis abertos que cabem em [total] com o mínimo de cada um, da
  /// esquerda para a direita; o primeiro sempre. Numa divisão estreita da
  /// janela dividida, o que não cabe espera a divisão crescer em vez de
  /// espremer os outros abaixo do usável.
  static List<PanelKind> fitting(List<PanelKind> shown, double total) {
    final out = <PanelKind>[];
    var used = 0.0;
    for (final p in shown) {
      final need = used + minOf(p) + (out.isEmpty ? 0 : 1);
      if (out.isNotEmpty && need > total) break;
      out.add(p);
      used = need;
    }
    return out;
  }

  /// O painel que leva a sobra.
  static PanelKind elastic(List<PanelKind> shown) =>
      shown.contains(PanelKind.canvas)
      ? PanelKind.canvas
      : shown.contains(PanelKind.files)
      ? PanelKind.files
      : PanelKind.chat;

  /// As larguras de cada painel aberto em [total], perto das [wanted]; o
  /// elástico fica com o resto e nunca abaixo do mínimo.
  static Map<PanelKind, double> widths(
    List<PanelKind> shown,
    double total,
    Map<PanelKind, double> wanted,
  ) {
    final room = total - (shown.length - 1);
    if (shown.length == 1) return {shown.single: room};
    final mins = shown.fold(0.0, (a, p) => a + minOf(p));
    // Nem os mínimos cabem (a divisão estreita da janela dividida): cada um
    // fica com a sua parte, na proporção do mínimo.
    if (mins >= room) {
      return {for (final p in shown) p: room * minOf(p) / mins};
    }
    final flex = elastic(shown);
    final fixed = [
      for (final p in shown)
        if (p != flex) p,
    ];
    final out = <PanelKind, double>{
      for (final p in fixed)
        p: (wanted[p] ?? minOf(p)).clamp(minOf(p), double.infinity),
    };
    var over = out.values.fold(0.0, (a, b) => a + b) + minOf(flex) - room;
    // Não cabe: os fixos encolhem por igual até o mínimo de cada um.
    while (over > 0.5) {
      final shrinkable = [
        for (final p in fixed)
          if (out[p]! > minOf(p) + 0.5) p,
      ];
      if (shrinkable.isEmpty) break;
      final each = over / shrinkable.length;
      for (final p in shrinkable) {
        final next = (out[p]! - each).clamp(minOf(p), double.infinity);
        over -= out[p]! - next;
        out[p] = next;
      }
    }
    out[flex] = (room - fixed.fold(0.0, (a, p) => a + out[p]!)).clamp(
      0.0,
      double.infinity,
    );
    return out;
  }

  @override
  State<PanelRow> createState() => _PanelRowState();
}

class _PanelRowState extends State<PanelRow> {
  /// As larguras durante o arrasto de uma divisória; soltas, vão ao core.
  Map<PanelKind, double>? _drag;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_escape);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_escape);
    super.dispose();
  }

  bool _escape(KeyEvent event) {
    if (widget.dragging == null || event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.escape) return false;
    widget.onCancelDrag?.call();
    return true;
  }

  Map<PanelKind, double> get _wanted {
    final three = widget.panels.shown.length == 3;
    final files = widget.filesWidth;
    return {
      PanelKind.chat:
          widget.panels.chatWidth ??
          (three ? PanelRow.chatWithThree : PanelRow.chatDefault),
      PanelKind.files: three && files == PanelRow.filesDefault
          ? PanelRow.filesWithThree
          : files,
    };
  }

  void _dragDivider(
    List<PanelKind> shown,
    Map<PanelKind, double> now,
    int at,
    double dx,
  ) {
    final left = shown[at];
    final right = shown[at + 1];
    final flex = PanelRow.elastic(shown);
    final next = {...now};
    if (left != flex) next[left] = now[left]! + dx;
    if (right != flex) next[right] = now[right]! - dx;
    final total = now.values.fold(0.0, (a, b) => a + b) + shown.length - 1;
    final wanted = {
      for (final p in shown)
        if (p != flex) p: next[p]!,
    };
    // Os dois fixos dividem o mesmo espaço: um não cresce além do que o
    // outro pode ceder.
    if (left != flex && right != flex) {
      final pair = now[left]! + now[right]!;
      final l = next[left]!.clamp(
        PanelRow.minOf(left),
        pair - PanelRow.minOf(right),
      );
      wanted[left] = l;
      wanted[right] = pair - l;
    }
    setState(() => _drag = PanelRow.widths(shown, total, wanted));
  }

  void _endDivider() {
    final drag = _drag;
    setState(() => _drag = null);
    if (drag == null) return;
    widget.onResize(
      chat: drag[PanelKind.chat]?.roundToDouble(),
      files: drag[PanelKind.files]?.roundToDouble(),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final total = box.maxWidth;
      final shown = PanelRow.fitting(widget.panels.shown, total);
      final widths = _drag ?? PanelRow.widths(shown, total, _wanted);
      final alone = shown.length == 1 && shown.single == PanelKind.chat;
      final lefts = <double>[];
      var x = 0.0;
      for (final p in shown) {
        lefts.add(x);
        x += widths[p]! + 1;
      }
      final dragging = widget.dragging;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (i, p) in shown.indexed)
            Positioned(
              key: ValueKey('panel-${p.wire}'),
              left: lefts[i],
              top: 0,
              bottom: 0,
              width: widths[p],
              child: alone
                  ? Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: PanelRow.chatAloneMax,
                        ),
                        child: widget.builder(context, p),
                      ),
                    )
                  : widget.builder(context, p),
            ),
          for (var i = 0; i < shown.length - 1; i++)
            Positioned(
              key: ValueKey('divider-${shown[i].wire}-${shown[i + 1].wire}'),
              left: lefts[i + 1] - 1 - PanelRow.grab,
              top: 0,
              bottom: 0,
              width: 1 + 2 * PanelRow.grab,
              child: _Divider(
                dragging: _drag != null,
                onDrag: (dx) => _dragDivider(shown, _drag ?? widths, i, dx),
                onDragEnd: _endDivider,
                onSwap: () => widget.onSwap(shown[i], shown[i + 1]),
              ),
            ),
          if (dragging != null) ...[
            ..._zones(context, shown, lefts, widths, total, dragging),
            Positioned(
              top: EgeonSpace.s3,
              left: 0,
              right: 0,
              child: const IgnorePointer(child: Center(child: _DropNotice())),
            ),
          ],
        ],
      );
    },
  );

  /// As bordas onde o painel em arrasto pode cair: a esquerda, cada
  /// divisória e a direita. As duas em volta do lugar dele não mudam nada e
  /// ficam de fora.
  List<Widget> _zones(
    BuildContext context,
    List<PanelKind> shown,
    List<double> lefts,
    Map<PanelKind, double> widths,
    double total,
    PanelKind panel,
  ) {
    final at = shown.indexOf(panel);
    final rest = [
      for (final p in shown)
        if (p != panel) p,
    ];
    final out = <Widget>[];
    for (var k = 0; k <= shown.length; k++) {
      if (at >= 0 && (k == at || k == at + 1)) continue;
      final slot = at >= 0 && k > at ? k - 1 : k;
      final x = k == 0
          ? 0.0
          : k == shown.length
          ? total
          : lefts[k] - 0.5;
      final edge = k == 0
          ? _Edge.left
          : k == shown.length
          ? _Edge.right
          : _Edge.middle;
      final label = switch (edge) {
        _Edge.left =>
          'à esquerda do ${_name(rest.isEmpty ? shown.first : rest.first)}',
        _Edge.right =>
          'à direita do ${_name(rest.isEmpty ? shown.last : rest.last)}',
        _Edge.middle => 'entre o ${_name(shown[k - 1])} e o ${_name(shown[k])}',
      };
      out.add(
        Positioned(
          key: ValueKey('drop-$slot'),
          left: switch (edge) {
            _Edge.left => 0,
            _Edge.right => total - _DropZone.width,
            _Edge.middle => x - _DropZone.width / 2,
          },
          top: 0,
          bottom: 0,
          width: _DropZone.width,
          child: _DropZone(
            edge: edge,
            lit: widget.dragSlot == slot,
            label: 'Soltar: ${panel.label} $label',
            onHover: (inside) => widget.onHoverSlot?.call(inside ? slot : null),
            onDrop: (p) => widget.onDrop?.call(p, slot),
          ),
        ),
      );
    }
    return out;
  }

  static String _name(PanelKind p) => switch (p) {
    PanelKind.canvas => 'canvas',
    PanelKind.chat => 'chat',
    PanelKind.files => 'arquivos',
  };
}

enum _Edge { left, middle, right }

/// A divisória: o fio de 1 px que acende no hover, a faixa de arrastar e o
/// botão de trocar os vizinhos.
class _Divider extends StatefulWidget {
  const _Divider({
    required this.dragging,
    required this.onDrag,
    required this.onDragEnd,
    required this.onSwap,
  });

  final bool dragging;
  final ValueChanged<double> onDrag;
  final VoidCallback onDragEnd;
  final VoidCallback onSwap;

  @override
  State<_Divider> createState() => _DividerState();
}

class _DividerState extends State<_Divider> {
  bool _hover = false;
  bool _held = false;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final lit = _hover || _held;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => setState(() => _held = true),
        onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
        onHorizontalDragEnd: (_) {
          setState(() => _held = false);
          widget.onDragEnd();
        },
        onHorizontalDragCancel: () {
          setState(() => _held = false);
          widget.onDragEnd();
        },
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: 0,
              bottom: 0,
              left: PanelRow.grab,
              width: 1,
              child: AnimatedContainer(
                duration: egDuration(context, EgeonMotion.fast),
                color: lit ? c.accent.withValues(alpha: 0.6) : c.line,
              ),
            ),
            AnimatedOpacity(
              opacity: _hover && !_held ? 1 : 0,
              duration: egDuration(context, EgeonMotion.fast),
              child: IgnorePointer(
                ignoring: !_hover || _held,
                child: OverflowBox(
                  maxWidth: 24,
                  child: _SwapButton(onPressed: widget.onSwap),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// O botão de 24 do meio da divisória, com só a dica nativa.
class _SwapButton extends StatelessWidget {
  const _SwapButton({required this.onPressed});

  final VoidCallback onPressed;

  static const _icon = EgIconData('swap', [
    EgPath('M4.5 5.5h7M9.5 3.5l2 2-2 2'),
    EgPath('M11.5 10.5h-7M6.5 8.5l-2 2 2 2'),
  ]);

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      tooltip: 'Trocar painéis de lugar',
      child: Pressable(
        key: const ValueKey('panel-swap'),
        onPressed: onPressed,
        semanticLabel: 'Trocar painéis de lugar',
        builder: (context, s) => Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.carbon,
            borderRadius: BorderRadius.circular(EgeonRadius.sm),
            border: Border.all(color: s.hovered ? c.lineStrong : c.line),
          ),
          child: EgIcon(
            _icon,
            size: 14,
            color: s.hovered ? c.textPrimary : c.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Uma borda onde o painel em arrasto pode cair: um traço fraco e, com o
/// ponteiro em cima, a faixa em degradê, a linha de 4 e o rótulo.
class _DropZone extends StatelessWidget {
  const _DropZone({
    required this.edge,
    required this.lit,
    required this.label,
    required this.onHover,
    required this.onDrop,
  });

  final _Edge edge;
  final bool lit;
  final String label;
  final ValueChanged<bool> onHover;
  final ValueChanged<PanelKind> onDrop;

  static const width = 120.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final line = switch (edge) {
      _Edge.left => Alignment.centerLeft,
      _Edge.right => Alignment.centerRight,
      _Edge.middle => Alignment.center,
    };
    final soft = c.accent.withValues(alpha: 0.16);
    final none = c.accent.withValues(alpha: 0);
    return DragTarget<PanelKind>(
      onMove: (_) => onHover(true),
      onLeave: (_) => onHover(false),
      onAcceptWithDetails: (d) => onDrop(d.data),
      builder: (context, _, _) => Stack(
        children: [
          if (lit)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: switch (edge) {
                      _Edge.left => [soft, none],
                      _Edge.right => [none, soft],
                      _Edge.middle => [none, soft, none],
                    },
                  ),
                ),
              ),
            ),
          Align(
            alignment: line,
            child: Container(
              width: 4,
              decoration: BoxDecoration(
                color: lit ? c.accent : c.accent.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          if (lit)
            Align(
              alignment: switch (edge) {
                _Edge.left => const Alignment(-0.6, 0),
                _Edge.right => const Alignment(0.6, 0),
                _Edge.middle => Alignment.center,
              },
              child: OverflowBox(
                maxWidth: 360,
                child: Padding(
                  padding: const EdgeInsets.only(top: 64),
                  child: _Pill(label),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s3,
        vertical: EgeonSpace.s2,
      ),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
        border: Border.all(color: c.accent.withValues(alpha: 0.5)),
      ),
      child: Text(text, style: EgeonType.label.copyWith(color: c.textPrimary)),
    );
  }
}

/// O aviso no alto durante o arrasto de um ícone.
class _DropNotice extends StatelessWidget {
  const _DropNotice();

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s3,
        vertical: EgeonSpace.s2,
      ),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
        border: Border.all(color: c.line),
      ),
      child: Text.rich(
        TextSpan(
          style: EgeonType.label.copyWith(color: c.textPrimary),
          children: [
            const TextSpan(text: 'Solte numa das bordas marcadas · '),
            TextSpan(
              text: 'esc',
              style: EgeonType.label.copyWith(color: c.textMuted),
            ),
            const TextSpan(text: ' cancela'),
          ],
        ),
      ),
    );
  }
}
