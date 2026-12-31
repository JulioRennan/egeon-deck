import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_mobile/features/bench/presentation/page/bench_page.dart';
import 'package:egeon_mobile/features/chat/presentation/widgets/message_view.dart';
import 'package:egeon_mobile/features/duo/presentation/page/duo_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/design_duos.dart';
import '../support/design_team.dart';
import '../support/phone.dart';

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

void main() {
  /// Os balões de [type] são da cor pedida, e cada texto se lê sobre ela.
  void check(
    WidgetTester tester,
    Type type,
    Color Function(EgeonColors) color,
  ) {
    final bubbles = find.byType(type);
    expect(bubbles, findsWidgets);
    final wanted = color(tester.element(bubbles.first).eg);
    for (final bubble in bubbles.evaluate()) {
      final inside = find.byElementPredicate((e) => e == bubble);
      final box = tester.widget<Container>(
        find.descendant(of: inside, matching: find.byType(Container)).first,
      );
      expect((box.decoration! as BoxDecoration).color, wanted);
      if (type != MyBubble) continue;
      final texts = find.descendant(
        of: inside,
        matching: find.byType(RichText),
      );
      for (final text in tester.widgetList<RichText>(texts)) {
        text.text.visitChildren((span) {
          if (span.style?.color case final ink?) {
            expect(
              _contrast(ink, wanted),
              greaterThanOrEqualTo(4.5),
              reason: text.text.toPlainText(),
            );
          }
          return true;
        });
      }
    }
  }

  testWidgets('no Duo, o que você manda é azul, com foto também', (
    tester,
  ) async {
    final photo = <String, Object?>{
      ...line('you', 9, 4, 'olha isto'),
      'images': ['/tmp/a.png'],
    };
    await showPhone(
      tester,
      const DuoPage('egeon'),
      computer: duoComputer(
        first: designDuo(lines: [photo, line('duo', 9, 5, 'Vi.')]),
      ),
    );
    expect(find.text('1 foto'), findsOneWidget);
    check(tester, MyBubble, (c) => c.primary);
    check(tester, TheirBubble, (c) => c.carbon);
    await leavePhone(tester);
  });

  testWidgets('no chat da bancada também', (tester) async {
    await showPhone(
      tester,
      const BenchPage(benchId: 'loja'),
      computer: designComputer(),
    );
    check(tester, MyBubble, (c) => c.primary);
    check(tester, TheirBubble, (c) => c.carbon);
    await leavePhone(tester);
  });
}
