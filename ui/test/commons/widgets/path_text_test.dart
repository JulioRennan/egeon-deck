import 'package:egeon_deck/commons/widgets/path_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const style = TextStyle(fontSize: 10);
  const path = '~/Documents/workspaces/jotabyte/egeon-deck';

  double widthOf(String text) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  test('cabendo, fica inteiro', () {
    expect(fitPath(path, widthOf(path), style), path);
  });

  test('sem espaço, perde as pastas do começo e mantém o fim', () {
    const tail = '…/jotabyte/egeon-deck';
    expect(fitPath(path, widthOf(tail), style), tail);
  });

  test('nem a última cabendo, fica a última', () {
    expect(fitPath(path, 5, style), '…/egeon-deck');
  });
}
