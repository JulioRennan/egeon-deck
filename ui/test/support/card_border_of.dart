import 'package:egeon_deck/features/node/card/presentation/widgets/card_border.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A cor da borda pintada em [card].
Color borderOf(WidgetTester tester, Finder card) => tester
    .widgetList<CustomPaint>(
      find.descendant(of: card, matching: find.byType(CustomPaint)),
    )
    .map((paint) => paint.foregroundPainter)
    .whereType<CardBorder>()
    .single
    .color;
