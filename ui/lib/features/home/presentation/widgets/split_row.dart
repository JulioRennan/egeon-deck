import 'package:flutter/widgets.dart';

import 'pane_divider.dart';

/// As divisões da janela dividida lado a lado (decisão 102), como os grupos
/// de editor do VS Code: no vão entre duas, a divisória redimensiona as
/// vizinhas, o botão do meio as troca de lugar e o duplo clique volta às
/// larguras iguais. As larguras são da tela: valem enquanto a janela está
/// dividida nas mesmas bancadas.
class SplitRow extends StatefulWidget {
  const SplitRow({
    required this.ids,
    required this.builder,
    required this.onSwap,
    this.gap = 6,
    super.key,
  });

  /// As bancadas das divisões, da esquerda para a direita.
  final List<String> ids;
  final Widget Function(BuildContext context, int index) builder;

  /// Troca a divisão [left] com a da direita dela.
  final ValueChanged<int> onSwap;
  final double gap;

  /// A menor largura de uma divisão no arrasto.
  static const minDivision = 340.0;

  /// A faixa sensível de cada lado do vão.
  static const grab = 4.0;

  /// As larguras de [count] divisões em [room] com os pesos dados; sem
  /// peso, por igual.
  static List<double> widths(List<double?> weights, double room) {
    final w = [for (final x in weights) x ?? 1.0];
    final sum = w.fold(0.0, (a, b) => a + b);
    return [for (final x in w) room * x / sum];
  }

  @override
  State<SplitRow> createState() => _SplitRowState();
}

class _SplitRowState extends State<SplitRow> {
  /// O peso de cada bancada; outro conjunto de bancadas começa por igual.
  final _weights = <String, double>{};

  @override
  void didUpdateWidget(SplitRow old) {
    super.didUpdateWidget(old);
    if (!_sameSet(old.ids, widget.ids)) _weights.clear();
  }

  static bool _sameSet(List<String> a, List<String> b) =>
      a.length == b.length && a.toSet().containsAll(b);

  void _drag(int left, List<double> widths, double dx) {
    final pair = widths[left] + widths[left + 1];
    final min = SplitRow.minDivision.clamp(0.0, pair / 2);
    final l = (widths[left] + dx).clamp(min, pair - min);
    setState(() {
      for (final (i, id) in widget.ids.indexed) {
        _weights[id] = widths[i];
      }
      _weights[widget.ids[left]] = l;
      _weights[widget.ids[left + 1]] = pair - l;
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final ids = widget.ids;
      final gap = widget.gap;
      final room = box.maxWidth - gap * (ids.length - 1);
      final widths = SplitRow.widths([
        for (final id in ids) _weights[id],
      ], room);
      final lefts = <double>[];
      var x = 0.0;
      for (final w in widths) {
        lefts.add(x);
        x += w + gap;
      }
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (i, id) in ids.indexed)
            Positioned(
              key: ValueKey('division-$id'),
              left: lefts[i],
              top: 0,
              bottom: 0,
              width: widths[i],
              child: widget.builder(context, i),
            ),
          for (var i = 0; i < ids.length - 1; i++)
            Positioned(
              key: ValueKey('split-divider-$i'),
              left: lefts[i + 1] - gap - SplitRow.grab,
              top: 0,
              bottom: 0,
              width: gap + 2 * SplitRow.grab,
              child: PaneDivider(
                grab: SplitRow.grab,
                line: gap,
                visible: false,
                swapLabel: 'Trocar bancadas de lugar',
                swapKey: 'division-swap',
                onDrag: (dx) => _drag(i, widths, dx),
                onDragEnd: () {},
                onSwap: () => widget.onSwap(i),
                onReset: () => setState(_weights.clear),
              ),
            ),
        ],
      );
    },
  );
}
