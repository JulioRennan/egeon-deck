import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';

/// Passa [by] da margem dos dois lados, sem mudar o lugar do que vem em volta.
class Bleed extends StatelessWidget {
  const Bleed({required this.by, required this.child, super.key});

  final double by;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Transform.translate(
      offset: Offset(-by, 0),
      child: OverflowBox(
        alignment: Alignment.topLeft,
        fit: OverflowBoxFit.deferToChild,
        minWidth: box.maxWidth + by * 2,
        maxWidth: box.maxWidth + by * 2,
        child: child,
      ),
    ),
  );
}
