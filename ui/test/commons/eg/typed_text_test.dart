import 'package:egeon_deck/commons/widgets/eg/typed_text.dart';
import 'package:egeon_deck/features/sidebar/presentation/widgets/sidebar_item.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/inject_fakes.dart';
import '../../support/sidebar_fixtures.dart';

void main() {
  late StateSetter rebuild;

  Future<void> host(
    WidgetTester tester,
    Widget Function() child, {
    bool reduceMotion = false,
  }) => tester.pumpWidget(
    egHost(
      SizedBox(
        width: 320,
        child: StatefulBuilder(
          builder: (context, set) {
            rebuild = set;
            return child();
          },
        ),
      ),
      reduceMotion: reduceMotion,
    ),
  );

  String shown(WidgetTester tester) => tester
      .widget<Text>(
        find.descendant(
          of: find.byType(TypedText),
          matching: find.byType(Text),
        ),
      )
      .data!;

  testEg('a bancada de nome automático escreve o nome novo', (tester) async {
    injectFakes();
    var name = 'feature-x';
    await host(
      tester,
      () => SidebarItem.bench(
        bench: bench('a', name: name, autoName: true),
        onPressed: () {},
        onMenu: (_) {},
      ),
    );
    expect(shown(tester), 'feature-x', reason: 'o da montagem entra pronto');

    rebuild(() => name = 'Login com Google');
    await tester.pump();
    expect(shown(tester), TypedText.cursor);
    await tester.pump(const Duration(milliseconds: 45 * 8));
    expect(shown(tester), 'Login co${TypedText.cursor}');
    await tester.pumpAndSettle();
    expect(shown(tester), 'Login com Google');
  });

  testEg('nome à mão, outra bancada e menos movimento trocam direto', (
    tester,
  ) async {
    var id = 'a';
    var text = 'um';
    var typing = false;
    Widget child() => TypedText(
      text,
      key: ValueKey(id),
      typing: typing,
      style: const TextStyle(),
    );
    await host(tester, child);
    rebuild(() => text = 'dois');
    await tester.pump();
    expect(shown(tester), 'dois');

    rebuild(() => (id, text, typing) = ('b', 'três', true));
    await tester.pump();
    expect(shown(tester), 'três');

    await host(tester, child, reduceMotion: true);
    rebuild(() => text = 'quatro');
    await tester.pump();
    expect(shown(tester), 'quatro');
  });
}
