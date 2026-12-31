import 'package:egeon_client/core/domain/entities/message_quote.dart';
import 'package:egeon_mobile/core/cubits/tab_cubit.dart';
import 'package:egeon_mobile/core/domain/repository/owner_check.dart';
import 'package:egeon_mobile/features/bench/presentation/page/bench_page.dart';
import 'package:egeon_mobile/features/duo/presentation/page/duo_page.dart';
import 'package:egeon_mobile/features/duo/presentation/widgets/duo_talk_view.dart';
import 'package:egeon_mobile/features/shell/presentation/page/shell_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/design_duos.dart';
import '../support/design_team.dart';
import '../support/fake_computer.dart';
import '../support/fake_pages.dart';
import '../support/phone.dart';

Finder key(String key) => find.byKey(ValueKey(key));

Future<void> tap(WidgetTester tester, String at) async {
  await tester.ensureVisible(key(at));
  await tester.tap(key(at));
  await settle(tester);
}

Future<void> send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  await tap(tester, 'send');
}

Map<String, Object?> only(FakeComputer computer, String cmd) =>
    {...computer.of(cmd).single}..remove('id');

void main() {
  FakeComputer asking() => duoComputer(
    first: designDuo(
      jobs: [workingJob(state: 'asking', question: 'Sandbox ou produção?')],
    ),
  );

  group('a conversa', () {
    testWidgets('o que se escreve vai ao Duo', (tester) async {
      final computer = duoComputer();
      await showPhone(tester, const DuoPage('egeon'), computer: computer);
      await send(tester, 'como estamos?');
      expect(only(computer, 'duo_say'), {
        'cmd': 'duo_say',
        'duo': 'egeon',
        'text': 'como estamos?',
      });
      await leavePhone(tester);
    });

    testWidgets('com uma pergunta aberta, o texto é a resposta', (
      tester,
    ) async {
      final computer = asking();
      await showPhone(tester, const DuoPage('egeon'), computer: computer);
      await send(tester, 'sandbox');
      expect(only(computer, 'duo_answer'), {
        'cmd': 'duo_answer',
        'duo': 'egeon',
        'task': 'pedidos',
        'text': 'sandbox',
      });
      expect(computer.of('duo_say'), isEmpty);
      await leavePhone(tester);
    });

    testWidgets('"para tudo" é ordem mesmo com uma pergunta aberta', (
      tester,
    ) async {
      final computer = asking();
      await showPhone(tester, const DuoPage('egeon'), computer: computer);
      await send(tester, 'Para tudo!');
      expect(computer.of('duo_answer'), isEmpty);
      expect(only(computer, 'duo_say')['text'], 'Para tudo!');
      await leavePhone(tester);
    });

    testWidgets('dá para deixar a pergunta e falar de outra coisa', (
      tester,
    ) async {
      final computer = asking();
      await showPhone(tester, const DuoPage('egeon'), computer: computer);
      await tap(tester, 'duo-leave-ask');
      expect(key('duo-ask-pedidos'), findsNothing);
      await send(tester, 'e a busca?');
      expect(only(computer, 'duo_say')['text'], 'e a busca?');

      await tap(tester, 'duo-side-jobs');
      await tap(tester, 'duo-reply-pedidos');
      expect(key('duo-ask-pedidos'), findsOne);
      await leavePhone(tester);
    });

    testWidgets('recusado, o texto volta para o campo', (tester) async {
      final computer = duoComputer()..refusals['duo_say'] = 'Agora não';
      await showPhone(tester, const DuoPage('egeon'), computer: computer);
      await send(tester, 'oi');
      expect(find.text('Agora não'), findsOne);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'oi',
      );
      await leavePhone(tester);
    });
  });

  group('o merge', () {
    testWidgets('sai com um toque só', (tester) async {
      final computer = duoComputer();
      await showPhone(tester, const DuoPage('egeon'), computer: computer);
      await tap(tester, 'duo-merge-busca');
      await tap(tester, 'duo-merge-busca');
      expect(only(computer, 'duo_task'), {
        'cmd': 'duo_task',
        'duo': 'egeon',
        'task': 'busca',
        'action': 'merge',
      });
      await leavePhone(tester);
    });

    testWidgets('com a biometria ligada, sem ela não vai', (tester) async {
      final computer = duoComputer();
      await showPhone(
        tester,
        const DuoPage('egeon'),
        computer: computer,
        guarded: true,
        owner: OwnerAnswer.no,
      );
      await tap(tester, 'duo-merge-busca');
      expect(computer.of('duo_task'), isEmpty);
      await leavePhone(tester);
    });
  });

  group('a concluída fora da principal', () {
    final plan = {
      ...readyJob(web: false),
      'state': 'done',
      'apart': true,
      'closed_at': DateTime.now().millisecondsSinceEpoch,
    };

    testWidgets('abre pelo histórico, sem o botão do sim', (tester) async {
      final computer = duoComputer(first: designDuo(jobs: [plan]));
      const jobs = DuoPage('egeon', side: DuoSide.jobs);
      await showPhone(tester, jobs, computer: computer);
      expect(key('duo-approve'), findsNothing);
      await tap(tester, 'duo-kept-busca');
      // A bancada pode ter sido removida: quem a traz é o computador.
      expect(only(computer, 'duo_show'), {
        'cmd': 'duo_show',
        'duo': 'egeon',
        'task': 'busca',
      });
      expect(key('result-busca'), findsNothing);
      computer.say({
        'topic': 'duos',
        ...designDuos(
          designDuo(jobs: [plan], showing: {'task': 'busca', 'state': 'open'}),
        ),
      });
      await settle(tester);
      expect(key('result-busca'), findsOne);
      expect(key('duo-approve'), findsNothing);
      await leavePhone(tester);
    });

    testWidgets('na conversa, o cartão diz concluída e abre', (tester) async {
      final computer = duoComputer(first: designDuo(jobs: [plan]));
      await showPhone(tester, const DuoPage('egeon'), computer: computer);
      expect(find.text('Concluída'), findsOne);
      expect(key('duo-approve'), findsNothing);
      await tap(tester, 'duo-kept-busca');
      expect(computer.of('duo_show'), hasLength(1));
      await leavePhone(tester);
    });
  });

  group('o resultado', () {
    const page = DuoPage('egeon', side: DuoSide.results, job: 'busca');

    testWidgets('o site parado sobe antes de a página abrir', (tester) async {
      final computer = duoComputer();
      final pages = FakePages();
      await showPhone(tester, page, computer: computer, pages: pages);
      expect(only(computer, 'duo_show'), {
        'cmd': 'duo_show',
        'duo': 'egeon',
        'task': 'busca',
      });
      expect(key('native-page'), findsNothing);

      computer.say({
        'topic': 'duos',
        ...designDuos(designDuo(showing: {'task': 'busca', 'state': 'open'})),
      });
      await settle(tester);
      expect(key('native-page'), findsOne);

      // O computador foi ver outra coisa: a daqui continua.
      computer.say({'topic': 'duos', ...designDuos()});
      await settle(tester);
      expect(key('native-page'), findsOne);
      expect(computer.of('duo_show'), hasLength(1));
      await leavePhone(tester);
    });

    testWidgets('se não subiu, diz por quê e tenta de novo', (tester) async {
      final computer = duoComputer(
        first: designDuo(
          showing: {'task': 'busca', 'state': 'failed', 'why': 'Porta ocupada'},
        ),
      );
      await showPhone(tester, page, computer: computer);
      expect(find.text('Porta ocupada'), findsOne);
      final before = computer.of('duo_show').length;
      await tap(tester, 'duo-show-again');
      expect(computer.of('duo_show'), hasLength(before + 1));
      await leavePhone(tester);
    });

    testWidgets('marcar um ponto e pedir ajuste', (tester) async {
      final computer = duoComputer(
        first: designDuo(jobs: [readyJob(web: false)]),
      );
      await showPhone(tester, page, computer: computer);
      await tap(tester, 'duo-check-busca-1');
      expect(only(computer, 'duo_check'), {
        'cmd': 'duo_check',
        'duo': 'egeon',
        'task': 'busca',
        'check': 1,
        'seen': true,
      });
      await tap(tester, 'duo-adjust');
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Em “Busca na vitrine”, ',
      );
      await leavePhone(tester);
    });

    test('o elemento escolhido vai em palavras, sem o código', () {
      const quote = MessageQuote(
        label: 'Busca, button.principal · html',
        snippet: 'button#ok\n<button id="ok"><b>Finalizar</b> compra</button>',
      );
      expect(
        withQuotes('deixa maior', const [quote]),
        'Sobre Busca, button.principal · html (“Finalizar compra”)\n'
        'deixa maior',
      );
    });
  });

  group('a bancada', () {
    testWidgets('o cartão na conversa diz o item em andamento', (tester) async {
      final computer = duoComputer();
      await showPhone(tester, const DuoPage('egeon'), computer: computer);
      expect(key('duo-now-pedidos-2'), findsOne);
      computer.say({
        'topic': 'duos',
        ...designDuos(designDuo(jobs: [workingJob(pause: 'stopped')])),
      });
      await settle(tester);
      expect(key('duo-now-pedidos-2'), findsNothing);
      expect(find.text('Parada'), findsWidgets);
      await leavePhone(tester);
    });

    testWidgets('o item em andamento, e a parada sem nenhum', (tester) async {
      final computer = duoComputer(first: designDuo(jobs: [workingJob()]));
      await showPhone(
        tester,
        const ShellPage(),
        tab: AppTab.duos,
        computer: computer,
      );
      await tap(tester, 'duo-bench-pedidos');
      expect(key('duo-now-2'), findsOne);
      expect(find.text('Fazendo agora'), findsOne);
      computer.say({
        'topic': 'duos',
        ...designDuos(designDuo(jobs: [workingJob(pause: 'deciding')])),
      });
      await settle(tester);
      expect(key('duo-now-2'), findsNothing);
      expect(find.text('Espera o Duo'), findsWidgets);
      expect(find.text('Trabalhando'), findsNothing);
      await leavePhone(tester);
    });

    testWidgets('o reprovado volta a fazer, com o motivo à vista', (
      tester,
    ) async {
      final refused = {
        ...workingJob(),
        'state': 'fixing',
        'items': [
          {
            'id': '2',
            'text': 'Cobre a última página',
            'state': 'pending',
            'note': 'a página vazia dá erro',
          },
        ],
      };
      await showPhone(
        tester,
        const DuoPage('egeon', side: DuoSide.jobs),
        computer: duoComputer(first: designDuo(jobs: [refused])),
      );
      expect(find.text('a página vazia dá erro'), findsOne);
      expect(key('duo-now-2'), findsNothing);
      expect(find.text('Fazendo agora'), findsNothing);
      await leavePhone(tester);
    });

    testWidgets('assumir e devolver', (tester) async {
      final computer = duoComputer();
      await showPhone(
        tester,
        const BenchPage(benchId: 'vitrine'),
        computer: computer,
      );
      await tap(tester, 'duo-take');
      expect(only(computer, 'duo_task')['action'], 'take_over');
      computer.say({
        'topic': 'duos',
        ...designDuos(designDuo(jobs: [workingJob(state: 'with_you')])),
      });
      await settle(tester);
      await tap(tester, 'duo-done');
      expect(computer.of('duo_task').last['action'], 'hand_back_done');
      await leavePhone(tester);
    });

    testWidgets('a que nenhum Duo toca não tem a faixa', (tester) async {
      await showPhone(
        tester,
        const BenchPage(benchId: 'pagamentos'),
        computer: duoComputer(),
      );
      expect(key('duo-strip'), findsNothing);
      await leavePhone(tester);
    });
  });

  group('o Início', () {
    testWidgets('na bancada do Duo, quem chama é ele e não o agente', (
      tester,
    ) async {
      await showPhone(tester, const ShellPage(), computer: duoComputer());
      // A busca pronta e a pergunta do gateway; o pedido do front, na bancada
      // do Duo, é com o Duo.
      expect(find.text('2 esperando você'), findsOne);
      expect(key('duo-asks-busca'), findsOne);
      expect(find.text('npm run build'), findsNothing);
      await leavePhone(tester);
    });

    testWidgets('sem Duo, tudo como era', (tester) async {
      await showPhone(tester, const ShellPage(), computer: designComputer());
      expect(key('duo-heads'), findsNothing);
      expect(find.text('2 esperando você'), findsOne);
      await leavePhone(tester);
    });

    testWidgets('na lista, quem espera você vem primeiro', (tester) async {
      await showPhone(
        tester,
        const ShellPage(),
        tab: AppTab.duos,
        computer: duoComputer(),
      );
      expect(
        tester.getTopLeft(key('duo-egeon')).dy,
        lessThan(tester.getTopLeft(key('duo-agro')).dy),
      );
      await tap(tester, 'duo-bench-pedidos');
      expect(key('duo-jobs'), findsOne);
      await leavePhone(tester);
    });
  });
}
