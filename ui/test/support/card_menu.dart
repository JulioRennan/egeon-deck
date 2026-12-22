import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// O ⋯ do card de terminal [id].
Finder cardMore(String id) => find.descendant(
  of: find.byKey(ValueKey('card-$id')),
  matching: find.byKey(const ValueKey('card-more')),
);

/// Abre o ⋯ do card [id] e escolhe [label].
Future<void> chooseCardAction(
  WidgetTester tester,
  String id,
  String label,
) async {
  await tester.tap(cardMore(id));
  await tester.pump();
  await tester.tap(find.text(label));
  await tester.pump();
}
