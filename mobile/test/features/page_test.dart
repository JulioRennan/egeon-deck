import 'dart:async';

import 'package:egeon_client/features/preview/domain/errors/preview_error.dart';
import 'package:egeon_mobile/core/adapters/injector.dart';
import 'package:egeon_mobile/features/bench/presentation/page/bench_page.dart';
import 'package:egeon_mobile/features/preview/presentation/cubit/page_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/design_team.dart';
import '../support/fake_computer.dart';
import '../support/fake_pages.dart';
import '../support/phone.dart';

const _bench = BenchPage(benchId: 'loja', side: BenchSide.preview);
const _element = 'button.principal';
const _quote = '$_element · html';

void main() {
  late FakePages pages;
  late FakeComputer computer;

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, String name) async {
    await tester.tap(key(name));
    await settle(tester);
  }

  setUp(() {
    pages = FakePages();
    computer = designComputer(seen: designPage);
  });

  tearDown(Injector.reset);

  Future<void> show(WidgetTester tester) =>
      showPhone(tester, _bench, computer: computer, pages: pages);

  Future<void> loaded(WidgetTester tester) async {
    await show(tester);
    pages.page.at(designPage);
    await settle(tester);
  }

  /// Um agente grava um arquivo da bancada.
  Future<void> writes(WidgetTester tester, int added) {
    computer.say({
      'topic': 'files/loja',
      ...filesNow(path: 'src/App.tsx', by: 'front', added: added),
    });
    return settle(tester);
  }

  testWidgets('a página abre pelo computador, e fechar a aba fecha as portas', (
    tester,
  ) async {
    await loaded(tester);
    expect(key('native-page'), findsOne);
    expect(pages.opened, [designPage]);
    expect(pages.page.loaded, [designPage]);
    expect(pages.closes, 0);
    await tap(tester, 'close-$designPage');
    expect(key('native-page'), findsNothing);
    expect(pages.closes, 1);
    expect(pages.page.disposed, isTrue);
    await leavePhone(tester);
  });

  testWidgets(
    'o .html da bancada abre por localhost, o único nome que o iPhone '
    'manda ao computador',
    (tester) async {
      await loaded(tester);
      final page = inject<PageCubit>((
        bench: 'loja',
        tab: 'preview:vitrine.html',
      ));
      await settle(tester);
      expect(pages.page.loaded, ['http://localhost:4100/vitrine.html']);
      unawaited(page.close());
      await settle(tester);
      await leavePhone(tester);
    },
  );

  testWidgets('sair da bancada fecha as portas', (tester) async {
    await loaded(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(pages.closes, 1);
    await leavePhone(tester);
  });

  testWidgets('escolher um elemento e citar leva à conversa, e a mensagem o '
      'leva junto', (tester) async {
    await loaded(tester);
    await tap(tester, 'page-pick');
    expect(pages.page.ran.last, contains('pick(true)'));
    expect(find.text('Toque em um elemento'), findsOne);
    pages.page.pick('outro');
    await settle(tester);
    pages.page.pick();
    await settle(tester);
    expect(find.text(_element), findsOne);
    await tap(tester, 'page-cite');

    expect(pages.page.ran.last, contains('pick(false)'));
    expect(key('composer'), findsOne);
    expect(key('quote-$_quote'), findsOne);
    await tap(tester, 'send');
    final sent = computer.of('chat_send').single;
    expect(sent['quotes'], [
      containsPair(
        'snippet',
        'button#finalizar.principal\n'
            '<button id="finalizar" class="principal">Finalizar</button>',
      ),
    ]);
    expect(key('quote-$_quote'), findsNothing);
    await leavePhone(tester);
  });

  testWidgets('"Mandar para" escolhe quem abriu a página', (tester) async {
    await loaded(tester);
    await tap(tester, 'page-pick');
    pages.page.pick();
    await settle(tester);
    expect(find.text('Mandar para front'), findsOne);
    await tap(tester, 'page-send');
    await tap(tester, 'send');
    expect(computer.of('chat_send').single['to'], ['front']);
    await leavePhone(tester);
  });

  testWidgets('o que se escrevia continua depois de ir citar, e a página '
      'também', (tester) async {
    await loaded(tester);
    await tap(tester, 'side-chat');
    await tester.enterText(key('composer'), 'muda a cor deste');
    await tap(tester, 'side-preview');
    expect(pages.made, hasLength(1));
    expect(pages.page.loaded, hasLength(1));
    await tap(tester, 'page-pick');
    pages.page.pick();
    await settle(tester);
    await tap(tester, 'page-cite');
    expect(find.text('muda a cor deste'), findsOne);
    await tap(tester, 'uncite-$_quote');
    expect(key('quote-$_quote'), findsNothing);
    await leavePhone(tester);
  });

  testWidgets('recusada, a citação fica para tentar de novo', (tester) async {
    await loaded(tester);
    await tap(tester, 'page-pick');
    pages.page.pick();
    await settle(tester);
    await tap(tester, 'page-cite');
    computer.refusals['chat_send'] = 'ninguém para receber';
    await tap(tester, 'send');
    expect(key('quote-$_quote'), findsOne);
    await leavePhone(tester);
  });

  testWidgets('quando um agente grava, a página recarrega; escondida, só ao '
      'voltar', (tester) async {
    await loaded(tester);
    await writes(tester, 1);
    expect(pages.page.reloads, 0, reason: 'já estava gravado');
    await writes(tester, 2);
    expect(pages.page.reloads, 1);
    await tap(tester, 'side-chat');
    await writes(tester, 3);
    await writes(tester, 4);
    expect(pages.page.reloads, 1);
    await tap(tester, 'side-preview');
    expect(pages.page.reloads, 2);
    await leavePhone(tester);
  });

  testWidgets('o que a página reclama abre no console', (tester) async {
    await loaded(tester);
    expect(key('page-console'), findsNothing);
    pages.page
      ..say({'type': 'console', 'level': 'error', 'text': 'total is null'})
      ..say({'type': 'console', 'level': 'warn', 'text': 'sem key'});
    await settle(tester);
    expect(find.text('1 erro, 1 aviso'), findsOne);
    await tap(tester, 'page-console');
    expect(find.text('total is null'), findsOne);
    await leavePhone(tester);
  });

  testWidgets('ao navegar, o voltar toma o lugar do rosto', (tester) async {
    await loaded(tester);
    expect(key('page-back'), findsNothing);
    pages.page.at('${designPage}carrinho', canGoBack: true);
    await settle(tester);
    expect(find.text('/carrinho'), findsOne);
    await tap(tester, 'page-back');
    expect(pages.page.backs, 1);
    await leavePhone(tester);
  });

  testWidgets('tocar na aba à vista troca o endereço; fora do computador, as '
      'portas fecham', (tester) async {
    await loaded(tester);
    await tap(tester, 'preview-$designPage');
    await tester.enterText(key('page-address'), 'https://exemplo.com');
    await tap(tester, 'page-go');
    expect(key('page-address'), findsNothing);
    expect(pages.page.loaded.last, 'https://exemplo.com');
    expect(pages.closes, 1);
    for (final host in ['0.0.0.0', '127.0.0.1']) {
      pages.page.crossings.add('http://$host:3000/');
      await settle(tester);
      expect(pages.opened.last, 'http://localhost:3000/');
      expect(pages.page.loaded.last, 'http://localhost:3000/');
    }
    expect(pages.holder, isNotNull);
    await leavePhone(tester);
  });

  testWidgets('a largura do computador volta a cada carga', (tester) async {
    await loaded(tester);
    await tap(tester, 'page-wide');
    expect(pages.page.ran.last, contains('wide(true)'));
    pages.page.ran.clear();
    pages.page.at(designPage, loading: true);
    await settle(tester);
    pages.page.at(designPage);
    await settle(tester);
    expect(pages.page.ran.single, contains('wide(true)'));
    await leavePhone(tester);
  });

  testWidgets('o servidor parado diz o que houve e tenta de novo', (
    tester,
  ) async {
    await show(tester);
    pages.page.at(designPage, failed: true);
    await settle(tester);
    expect(find.textContaining('Nada respondeu em localhost:5173'), findsOne);
    await tap(tester, 'page-retry');
    expect(pages.page.loaded, hasLength(2));
    pages.page.at('http://localhost:9999/', failed: true);
    await settle(tester);
    expect(find.textContaining('localhost:9999'), findsOne);
    await tap(tester, 'page-retry');
    expect(pages.page.loaded.last, 'http://localhost:9999/');
    pages.page.at(designPage);
    await settle(tester);
    expect(key('native-page'), findsOne);
    await leavePhone(tester);
  });

  testWidgets('sem conexão ela espera, e abre sozinha na volta', (
    tester,
  ) async {
    pages.refusal = const PreviewOffline();
    await show(tester);
    expect(find.textContaining('Sem conexão'), findsOne);
    pages
      ..refusal = null
      ..back.add(null);
    await settle(tester);
    expect(pages.renews, 1);
    expect(key('native-page'), findsOne);
    await leavePhone(tester);
  });

  testWidgets('na volta da conexão as portas abrem sem recarregar a página', (
    tester,
  ) async {
    await loaded(tester);
    pages.back.add(null);
    await settle(tester);
    expect(pages.opened, hasLength(2));
    expect(pages.page.loaded, hasLength(1));
    await leavePhone(tester);
  });

  testWidgets('computador antigo e celular antigo dizem o que falta', (
    tester,
  ) async {
    pages.refusal = const PreviewRefused(
      'unknown variant `preview_web`, expected one of `ping`',
    );
    await show(tester);
    expect(find.textContaining('Atualize o Egeon'), findsOne);
    await leavePhone(tester);

    pages = FakePages()..reaches = Future.value(false);
    computer = designComputer(seen: designPage);
    await show(tester);
    expect(find.textContaining('iOS 17'), findsOne);
    expect(pages.opened, isEmpty);
    await leavePhone(tester);
  });

  testWidgets('fechada enquanto o computador respondia, não deixa porta '
      'aberta', (tester) async {
    await loaded(tester);
    final page = inject<PageCubit>((bench: 'loja', tab: designPage));
    pages.hold = Completer();
    unawaited(page.go('localhost:3000'));
    await tester.pump();
    await tester.pump();
    unawaited(page.close());
    pages.hold!.complete();
    await settle(tester);
    expect(pages.holder, isNot(page));
    await leavePhone(tester);
  });
}
