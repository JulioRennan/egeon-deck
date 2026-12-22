import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Os [children] lado a lado; os que não cabem somem, do último para o
/// primeiro, sem encolher ninguém. O sumido também sai do Tab e do leitor de
/// tela: um controle que não se vê não pode responder ao teclado.
class FirstLine extends StatefulWidget {
  const FirstLine({required this.children, super.key});

  final List<Widget> children;

  @override
  State<FirstLine> createState() => _FirstLineState();
}

class _FirstLineState extends State<FirstLine> {
  final _wrap = GlobalKey();

  /// Quantos couberam na última medida.
  late int _shown = widget.children.length;

  /// Quem cabe só se sabe depois do layout.
  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final wrap = _wrap.currentContext?.findRenderObject();
    if (!mounted || wrap is! RenderWrap) return;
    var shown = 0;
    for (final child in wrap.getChildrenAsList()) {
      if ((child.parentData! as WrapParentData).offset.dy > 0) break;
      shown++;
    }
    if (shown != _shown) setState(() => _shown = shown);
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, _) {
      _measure();
      return Wrap(
        key: _wrap,
        clipBehavior: Clip.hardEdge,
        children: [
          for (final (index, child) in widget.children.indexed)
            ExcludeFocus(
              excluding: index >= _shown,
              child: ExcludeSemantics(excluding: index >= _shown, child: child),
            ),
        ],
      );
    },
  );
}
