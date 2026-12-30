import 'package:flutter/widgets.dart';

/// Um caminho numa linha que, sem espaço, perde o começo e não o fim:
/// `…/jotabyte/egeon-deck` diz onde é, `~/Documents/works…` não. Corta em
/// pastas inteiras; nem a última cabendo, ela perde o fim.
class PathText extends StatelessWidget {
  const PathText(this.path, {required this.style, super.key});

  final String path;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Text(
      fitPath(
        path,
        box.maxWidth,
        style,
        textScaler: MediaQuery.textScalerOf(context),
        direction: Directionality.of(context),
      ),
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

/// O maior final de [path] que cabe em [width], a partir de uma pasta, com
/// `…/` na frente.
String fitPath(
  String path,
  double width,
  TextStyle style, {
  TextScaler textScaler = TextScaler.noScaling,
  TextDirection direction = TextDirection.ltr,
}) {
  bool fits(String text) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final ok = painter.width <= width;
    painter.dispose();
    return ok;
  }

  if (!width.isFinite || fits(path)) return path;
  final parts = path.split('/');
  for (var i = 1; i < parts.length; i++) {
    final tail = '…/${parts.sublist(i).join('/')}';
    if (fits(tail)) return tail;
  }
  return '…/${parts.last}';
}
