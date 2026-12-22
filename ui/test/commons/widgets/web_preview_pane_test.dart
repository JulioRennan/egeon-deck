import 'package:egeon_deck/commons/widgets/web_preview/web_preview_pane.dart';
import 'package:egeon_deck/commons/widgets/web_preview/web_unavailable.dart';
import 'package:egeon_deck/commons/widgets/web_surface.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_web_surface.dart';
import '../../support/pump.dart';

const site = 'http://localhost:5173/carrinho';

void main() {
  group('WebPreviewController', () {
    late DateTime clock;
    WebPreviewController preview() =>
        WebPreviewController(url: site, script: 'SCRIPT', now: () => clock);

    setUp(() => clock = DateTime(2026, 12, 18, 10));

    test('a carga pedida antes da página espera por ela, e o script entra '
        'antes', () async {
      final c = preview();
      await c.load(site);
      expect(c.surface, isNull);
      final page = FakeWebSurface('p');
      c.attach(page);
      await pump();
      expect(page.inspected, ['SCRIPT']);
      expect(page.loaded, [site]);
      c.attach(FakeWebSurface('outra'));
      expect(c.surface, same(page), reason: 'a página é uma só');
      c.dispose();
      expect(page.disposed, isTrue, reason: 'o controller é dono da página');
    });

    test('o console conta, para em 200, recomeça a cada endereço e a cada '
        'recarga, e cada linha sai também em entries', () async {
      final c = preview();
      final page = FakeWebSurface('p');
      c.attach(page);
      final heard = <ConsoleEntry>[];
      c.entries.listen(heard.add);
      page.navigate(const WebPageState(url: site));
      await pump();
      for (var i = 0; i < 205; i++) {
        page.say({'type': 'console', 'level': 'warn', 'text': 'w$i'});
      }
      page.say({'type': 'console', 'level': 'error', 'text': 'quebrou'});
      await pump();
      expect(c.value.console, hasLength(200));
      expect(c.value.console.first.text, 'w6');
      expect((c.value.warnings, c.value.errors), (199, 1));
      expect(heard, hasLength(206));

      page.navigate(const WebPageState(url: site, loading: true));
      await pump();
      expect(c.value.console, hasLength(200), reason: 'mesmo endereço');
      page.navigate(const WebPageState(url: '$site/2'));
      await pump();
      expect(c.value.console, isEmpty);
      expect(c.value.shownUrl, '$site/2');

      c.report(ConsoleLevel.error, 'o core recusou');
      expect(c.value.console.single.text, 'o core recusou');
      await c.reload(file: 'src/Banner.tsx');
      expect(c.value.console, isEmpty);
      expect(c.value.reloaded, (at: clock, file: 'src/Banner.tsx'));
      expect(page.reloads, 1);
      c.dispose();
    });

    test('escolher elemento: liga, recebe o escolhido relativo à raiz e '
        'desliga', () async {
      final c = preview()..root = '/projetos/loja';
      final page = FakeWebSurface('p');
      c.attach(page);
      await c.togglePick();
      expect(c.value.pick, isA<WebPickArmed>());
      expect(page.evaluated.last, contains('pick(true)'));
      page.say({
        'type': 'pick',
        'label': 'div.free-shipping',
        'selector': 'div.free-shipping',
        'html': '<div class="free-shipping">',
        'file': '/projetos/loja/src/pages/Banner.tsx',
        'line': 12,
      });
      await pump();
      final chosen = (c.value.pick as WebPickChosen).element;
      expect(chosen.file, 'src/pages/Banner.tsx');
      expect(chosen.title, 'div.free-shipping · Banner.tsx:12');
      await c.togglePick();
      expect(c.value.pick, isA<WebPickOff>());
      expect(page.evaluated.last, contains('pick(false)'));

      await c.togglePick();
      page.say({'type': 'pickCancel'});
      await pump();
      expect(c.value.pick, isA<WebPickOff>(), reason: 'Esc na página');
      c.dispose();
    });

    test(
      'o endereço digitado vira url; texto que não é endereço fica',
      () async {
        final c = preview();
        final page = FakeWebSurface('p');
        c.attach(page);
        await c.go('claude.ai/public/artifacts/9c1e');
        await c.go('não é endereço');
        expect(page.loaded, ['https://claude.ai/public/artifacts/9c1e']);
        c.dispose();
      },
    );
  });

  group('WebPreviewPane', () {
    late WebPreviewController controller;
    late FakeWebSurface page;

    setUp(() {
      controller = WebPreviewController(url: site, script: 'S');
      page = FakeWebSurface('p');
    });

    tearDown(() => controller.dispose());

    Future<void> show(WidgetTester tester, WebPreviewPane pane) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        egHost(size: const Size(1400, 800), fill: true, pane),
      );
      await tester.pump();
    }

    testWidgets('sem página, só o fundo; com ela, a moldura na largura '
        'escolhida', (tester) async {
      await show(tester, WebPreviewPane(controller: controller));
      expect(find.byKey(const ValueKey('web-frame')), findsNothing);
      expect(find.text(site), findsOneWidget, reason: 'o endereço de abertura');
      controller.attach(page);
      await tester.pump();
      double frame() =>
          tester.getSize(find.byKey(const ValueKey('web-frame'))).width;
      expect(frame(), greaterThan(800));
      await tester.tap(find.byKey(const ValueKey('web-width-phone')));
      await tester.pump();
      expect(frame(), 390);
      await tester.tap(find.byKey(const ValueKey('web-width-desktop')));
      await tester.pump();
      expect(frame(), greaterThan(800));
    });

    testWidgets('o elemento escolhido: onPick, os botões de quem monta e a '
        'barra que fecha depois deles', (tester) async {
      final picked = <PickedElement>[];
      final cited = <String>[];
      controller.attach(page);
      await show(
        tester,
        WebPreviewPane(
          controller: controller,
          onPick: picked.add,
          pickActions: (element) => [
            WebPickAction(
              key: const ValueKey('cite'),
              label: 'Citar',
              onPressed: () => cited.add(element.label),
            ),
          ],
        ),
      );
      await tester.tap(find.byKey(const ValueKey('web-pick')));
      await tester.pump();
      page.say({'type': 'pick', 'label': 'button.buy', 'selector': 'b'});
      await tester.pump();
      expect(picked.single.label, 'button.buy');
      expect(find.text('button.buy'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cite')));
      await tester.pump();
      expect(cited, ['button.buy']);
      expect(find.byKey(const ValueKey('web-picked')), findsNothing);
      expect(page.evaluated.last, contains('pick(false)'));
    });

    testWidgets('o console no pé e em onConsole; recarregar zera e conta', (
      tester,
    ) async {
      final heard = <String>[];
      controller.attach(page);
      await show(
        tester,
        WebPreviewPane(
          controller: controller,
          onConsole: (e) => heard.add(e.text),
        ),
      );
      page.say({'type': 'console', 'level': 'error', 'text': 'x'});
      // A mensagem da página chega depois do quadro: o seguinte a mostra.
      await tester.pump();
      await tester.pump();
      expect(find.text('1 erro'), findsOneWidget);
      expect(heard, ['x']);
      await tester.tap(find.byKey(const ValueKey('web-reload')));
      await tester.pump();
      expect(find.text('0 erros'), findsOneWidget);
      expect(find.byKey(const ValueKey('web-reloaded')), findsOneWidget);
      expect(page.reloads, 1);
    });

    testWidgets('o endereço digitado vai a onNavigate e à página; um arquivo '
        'mostra o caminho e não se edita', (tester) async {
      final went = <String>[];
      controller.attach(page);
      await show(
        tester,
        WebPreviewPane(
          controller: controller,
          addressHint: 'recarrega quando front salva',
          onNavigate: went.add,
        ),
      );
      expect(find.textContaining('recarrega quando front salva'), findsOne);
      final field = find.descendant(
        of: find.byKey(const ValueKey('web-address')),
        matching: find.byType(EditableText),
      );
      await tester.tap(field);
      await tester.pump();
      await tester.enterText(field, 'localhost:3000');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(went, ['http://localhost:3000']);
      expect(page.loaded.last, 'http://localhost:3000');

      await show(
        tester,
        WebPreviewPane(
          controller: controller,
          address: 'site/index.html',
          file: true,
        ),
      );
      expect(find.text('site/index.html'), findsWidgets);
      expect(
        tester.widget<EditableText>(field).readOnly,
        isTrue,
        reason: 'o caminho do arquivo não se troca',
      );
    });
  });

  group('WebUnavailable', () {
    testWidgets('leva ao navegador com a url; sem ela, o botão espera', (
      tester,
    ) async {
      final opened = <String>[];
      await tester.pumpWidget(
        egHost(
          WebUnavailable(
            label: 'site/index.html',
            url: 'http://127.0.0.1:43127/site/index.html',
            onOpenExternal: opened.add,
          ),
        ),
      );
      expect(find.text('A prévia web ainda é só do macOS'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('web-open-browser')));
      expect(opened, ['http://127.0.0.1:43127/site/index.html']);

      await tester.pumpWidget(
        egHost(
          WebUnavailable(
            label: 'site/index.html',
            failure: 'fora da raiz',
            onOpenExternal: opened.add,
          ),
        ),
      );
      expect(find.text('fora da raiz'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('web-open-browser')));
      expect(opened, hasLength(1));
    });
  });
}
