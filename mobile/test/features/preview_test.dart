import 'dart:async';

import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:egeon_client/core/adapters/organization_feed.dart';
import 'package:egeon_client/features/preview/domain/errors/preview_error.dart';
import 'package:egeon_client/features/preview/domain/repository/preview_repository.dart';
import 'package:egeon_client/features/preview/domain/repository/socket_preview_repository.dart';
import 'package:egeon_client/features/preview/domain/usecase/watch_preview.dart';
import 'package:egeon_mobile/commons/clock_text.dart';
import 'package:egeon_mobile/features/bench/presentation/page/bench_page.dart';
import 'package:egeon_mobile/features/preview/presentation/cubit/document_cubit.dart';
import 'package:egeon_mobile/features/preview/presentation/cubit/preview_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/design_team.dart';
import '../support/fake_computer.dart';
import '../support/phone.dart';

const _plan = 'preview:docs/plano.md';
const _site = 'http://localhost:5173/';

EgeonMessage _org(Map<String, String> openers, String? seen) => {
  'kind': 'workspaces',
  'workspaces': const <Object?>[],
  'workbenches': [
    {
      'id': 'w1',
      'name': 'Loja',
      'path': '/projetos/loja',
      'live': true,
      'agents': 2,
      'editor': previewEditor(openers, seen),
    },
  ],
};

/// Um documento que não cabe na tela, e o que o agente acrescenta no fim dele.
String _long([String ending = '']) => [
  '# Plano',
  for (var i = 1; i <= 20; i++) ...[
    '## Parte $i',
    'O que fazer na parte $i, com calma e na ordem.',
    'Outro parágrafo da parte $i.',
  ],
  ending,
].join('\n\n');

/// O computador que só responde ao fechar quando o teste manda.
class _SlowClose implements PreviewRepository {
  final asked = <String>[];
  var answer = Completer<void>();

  @override
  Future<void> closeTab(String workbenchId, String tab) {
    asked.add('$workbenchId $tab');
    return answer.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  group('as abas', () {
    late _SlowClose slow;
    late FakeComputer computer;
    late PreviewCubit preview;

    Future<PreviewState> shows(Map<String, String> openers, String? seen) {
      final next = preview.stream.first;
      computer.say({'topic': 'workspaces', ..._org(openers, seen)});
      return next;
    }

    PreviewOpen open() => preview.state as PreviewOpen;

    setUp(() async {
      computer = FakeComputer();
      await computer.client.whenConnected;
      slow = _SlowClose();
      preview = PreviewCubit(
        'w1',
        OrganizationFeed(computer.client).watch(),
        slow,
      );
      await shows({_site: 'front', _plan: 'back'}, _plan);
    });
    tearDown(() async {
      await preview.close();
      await computer.client.dispose();
    });

    test('é a que o computador mostra, com o nome e quem a abriu', () {
      expect(open().shown.title, 'plano.md');
      expect(open().shown.opener, 'back');
      expect(open().shown.path, 'docs/plano.md');
      expect(
        [for (final t in open().tabs) t.title],
        ['localhost:5173', 'plano.md'],
      );
      expect(open().count, 2);
    });

    test('segue o computador até você escolher outra', () async {
      await shows({_site: 'front', _plan: 'back'}, _site);
      expect(open().shown.tab, _site);
      preview.look(open().tabs.last);
      await shows({_site: 'front', _plan: 'back', 'a.rs': 'back'}, 'a.rs');
      expect(open().shown.tab, _plan);
    });

    test('a que você lê não some quando o computador a fecha', () async {
      preview.look(open().shown);
      await shows({_site: 'front'}, _site);
      expect(open().shown.tab, _plan);
      expect(open().shown.opener, 'back');
      expect(open().count, 1, reason: 'a conta é a do computador');
      preview.enter();
      expect([for (final t in open().tabs) t.tab], [_site]);
    });

    test('ao voltar à prévia, vale o que o agente abriu depois da sua '
        'escolha; sem nada novo, vale a escolha', () async {
      preview
        ..look(open().tabs.first)
        ..enter();
      expect(open().shown.tab, _site);
      await shows({_site: 'front', _plan: 'back', 'a.rs': 'back'}, 'a.rs');
      expect(open().shown.tab, _site);
      preview.enter();
      expect(open().shown.tab, 'a.rs');
    });

    test('fechar tira a aba na hora, e o que o computador já vinha mandando '
        'não a traz de volta', () async {
      final closing = preview.dismiss(open().shown);
      expect(slow.asked, ['w1 $_plan']);
      expect([for (final t in open().tabs) t.tab], [_site]);
      expect(open().shown.tab, _site);
      expect(open().count, 1);
      await shows({_site: 'front', _plan: 'back', 'a.rs': 'back'}, _plan);
      expect([for (final t in open().tabs) t.tab], [_site, 'a.rs']);
      await shows({_site: 'front', 'a.rs': 'back'}, 'a.rs');
      slow.answer.complete();
      await closing;
      expect([for (final t in open().tabs) t.tab], [_site, 'a.rs']);
      // O agente a abriu de novo: é outra vez, e aparece.
      await shows({_site: 'front', _plan: 'back'}, _plan);
      expect(open().shown.tab, _plan);
    });

    test('se o computador recusa fechar, a aba volta', () async {
      final closing = preview.dismiss(open().shown);
      slow.answer.completeError(const PreviewOffline());
      await expectLater(closing, throwsA(isA<PreviewOffline>()));
      expect(open().shown.tab, _plan);
      expect(open().count, 2);
    });

    test('a que só este celular ainda mostra fecha sem falar com o '
        'computador', () async {
      preview.look(open().shown);
      await shows({_site: 'front'}, _site);
      await preview.dismiss(open().shown);
      expect(slow.asked, isEmpty);
      expect([for (final t in open().tabs) t.tab], [_site]);
    });

    test(
      'sem nada aberto não há o que ler; a página não é um arquivo',
      () async {
        expect(preview.state.readable, isTrue);
        expect(await shows({}, null), isA<PreviewEmpty>());
        expect(preview.state.readable, isFalse);
        await shows({_site: 'front', 'preview:site/a.html': 'front'}, _site);
        expect([for (final t in open().tabs) t.path], [null, null]);
        expect(open().readable, isTrue);
      },
    );

    test('markdown é texto corrido; o resto, código', () {
      expect(const PreviewItem(_plan).prose, isTrue);
      expect(const PreviewItem('notas.md').prose, isTrue);
      expect(const PreviewItem('src/main.rs').prose, isFalse);
    });
  });

  group('o documento', () {
    late FakeComputer computer;

    setUp(() async {
      computer = FakeComputer();
      await computer.client.whenConnected;
    });
    tearDown(() => computer.client.dispose());

    Future<DocumentState> after(DocumentCubit cubit, EgeonMessage file) {
      final next = cubit.stream.first;
      computer.say({'topic': 'file/w1/docs%2Fplano.md', ...file});
      return next;
    }

    DocumentCubit opened({bool prose = true}) {
      final cubit = DocumentCubit(
        WatchPreviewFile(SocketPreviewRepository(computer.client))(
          'w1',
          'docs/plano.md',
        ),
        prose: prose,
      );
      addTearDown(cubit.close);
      return cubit;
    }

    EgeonMessage file({String? text, String? writer}) =>
        fileNow('docs/plano.md', text: text, writer: writer);

    test('o mesmo texto é o mesmo documento, com o autor de agora', () async {
      final cubit = opened();
      expect(cubit.state, isA<DocumentOpening>());
      final first = await after(cubit, file(text: '# Plano', writer: 'back'));
      final second = await after(cubit, file(text: '# Plano'));
      expect(first.file!.lockedBy, 'back');
      expect(second.file!.lockedBy, isNull);
      expect(
        (second as DocumentProse).document,
        same((first as DocumentProse).document),
      );
      final third = await after(cubit, file(text: '# Plano\n\nFeito.'));
      expect((third as DocumentProse).document.blocks, hasLength(2));
    });

    test('apagado, sem texto, e de volta', () async {
      final cubit = opened();
      expect(await after(cubit, file()), isA<DocumentGone>());
      expect(
        await after(cubit, {...file(), 'exists': true, 'binary': true}),
        isA<DocumentUnreadable>(),
      );
      expect(await after(cubit, file(text: 'oi')), isA<DocumentProse>());
    });

    test('código vem linha a linha', () async {
      final state = await after(
        opened(prose: false),
        file(text: 'fn main() {\n\n}\n'),
      );
      expect((state as DocumentCode).lines, ['fn main() {', '', '}']);
    });
  });

  test('há quanto tempo, numa medida só', () {
    expect(
      [
        const Duration(seconds: -40),
        const Duration(seconds: 12),
        const Duration(minutes: 3, seconds: 59),
        const Duration(hours: 2),
        const Duration(days: 1),
        const Duration(days: 9),
      ].map(agoText),
      ['agora', 'há 12 s', 'há 3 min', 'há 2 h', 'há 1 dia', 'há 9 dias'],
    );
  });

  group('na bancada', () {
    const topic = 'file/loja/docs%2Fpedidos.md';
    const preview = BenchPage(benchId: 'loja', side: BenchSide.preview);

    Finder key(String name) => find.byKey(ValueKey(name));
    Finder says(String text) => find.textContaining(text, findRichText: true);

    Future<void> tap(WidgetTester tester, String name) async {
      await tester.tap(key(name));
      await settle(tester);
    }

    /// A bancada com o documento longo aberto na prévia.
    Future<FakeComputer> reading(WidgetTester tester) async {
      final computer = designComputer();
      computer.topics[topic] = fileNow('docs/pedidos.md', text: _long());
      await showPhone(tester, preview, computer: computer);
      return computer;
    }

    ScrollPosition place(WidgetTester tester) => tester
        .state<ScrollableState>(
          find.descendant(
            of: key('preview-scroll'),
            matching: find.byType(Scrollable),
          ),
        )
        .position;

    Future<void> writes(WidgetTester tester, FakeComputer to, String end) {
      to.say({
        'topic': topic,
        ...fileNow('docs/pedidos.md', text: _long(end), writer: 'back'),
      });
      return settle(tester);
    }

    testWidgets('o aviso da conversa leva ao que o agente abriu', (
      tester,
    ) async {
      await showPhone(
        tester,
        const BenchPage(benchId: 'loja'),
        computer: designComputer(opened: true),
      );
      expect(says('Rota de pedidos'), findsNothing);
      await tester.tap(says('abriu localhost:5173'));
      await settle(tester);
      expect(key('native-page'), findsOne);
      await tap(tester, 'preview-$designDocument');
      expect(says('Rota de pedidos'), findsOne);
      expect(says('está escrevendo'), findsOne);
      await leavePhone(tester);
    });

    testWidgets('o × fecha a aba no computador, e a última volta à conversa', (
      tester,
    ) async {
      final computer = await reading(tester);
      await tap(tester, 'close-$designPage');
      expect(key('preview-$designPage'), findsNothing);
      expect(key('preview-scroll'), findsOne, reason: 'a que se lê fica');
      await tap(tester, 'close-$designDocument');
      expect(key('preview-scroll'), findsNothing);
      expect(key('composer'), findsOne);
      expect(find.bySemanticsLabel('Prévia'), findsOne);
      expect(
        [for (final m in computer.of('preview_close')) m['tab']],
        [designPage, designDocument],
      );
      await leavePhone(tester);
    });

    testWidgets('sem conseguir fechar, conta por quê e a aba fica', (
      tester,
    ) async {
      final computer = await reading(tester);
      computer.refusals['preview_close'] = "bancada desconhecida 'loja'";
      await tap(tester, 'close-$designPage');
      expect(find.text("bancada desconhecida 'loja'"), findsOne);
      expect(key('preview-$designPage'), findsOne);
      await leavePhone(tester);
    });

    testWidgets('a leitura vai ao que o agente escreve, e fica se você subiu', (
      tester,
    ) async {
      final computer = await reading(tester);
      expect(place(tester).pixels, 0);
      await writes(tester, computer, 'Acabei de escrever isto.');
      expect(says('Acabei de escrever isto.').hitTestable(), findsOne);

      await tester.drag(key('preview-scroll'), const Offset(0, 500));
      await settle(tester);
      final here = place(tester).pixels;
      await writes(tester, computer, 'Acabei de escrever isto.\n\nE isto.');
      expect(place(tester).pixels, here);
      await leavePhone(tester);
    });

    testWidgets('ir à conversa e voltar continua de onde se lia', (
      tester,
    ) async {
      await reading(tester);
      await tester.drag(key('preview-scroll'), const Offset(0, -700));
      await settle(tester);
      final here = place(tester).pixels;
      expect(here, greaterThan(500));
      await tap(tester, 'side-chat');
      expect(key('preview-scroll'), findsNothing);
      await tap(tester, 'side-preview');
      expect(place(tester).pixels, here);
      await leavePhone(tester);
    });

    testWidgets('o índice leva ao título', (tester) async {
      await reading(tester);
      expect(says('Parte 9').hitTestable(), findsNothing);
      await tap(tester, 'sections');
      expect(find.text('Neste documento'), findsOne);
      await tester.ensureVisible(key('section-9'));
      await tap(tester, 'section-9');
      expect(find.text('Neste documento'), findsNothing);
      expect(says('Parte 9').hitTestable(), findsOne);
      await leavePhone(tester);
    });

    testWidgets('tela cheia é só o documento, no mesmo lugar; o voltar do '
        'celular sai dela antes de sair da bancada', (tester) async {
      await reading(tester);
      await tester.drag(key('preview-scroll'), const Offset(0, -300));
      await settle(tester);
      final here = place(tester).pixels;
      await tap(tester, 'full');
      expect(key('side-chat'), findsNothing);
      expect(key('preview-$designDocument'), findsNothing);
      expect(place(tester).pixels, here);
      await tap(tester, 'leave-full');
      expect(key('side-chat'), findsOne);

      await tap(tester, 'full');
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(key('side-chat'), findsOne);
      expect(key('leave-full'), findsNothing);
      await leavePhone(tester);
    });

    testWidgets('deitar o celular enche a tela, e sair vale até ele virar', (
      tester,
    ) async {
      Future<void> turn(Size size) async {
        tester.view.physicalSize = size * 2;
        await settle(tester);
      }

      const up = Size(390, 844);
      const lying = Size(844, 390);
      await reading(tester);
      expect(key('leave-full'), findsNothing);
      await turn(lying);
      expect(key('side-chat'), findsNothing);
      await tap(tester, 'leave-full');
      expect(key('side-chat'), findsOne);
      await turn(up);
      expect(key('leave-full'), findsNothing);
      await tap(tester, 'full');
      await turn(lying);
      expect(key('leave-full'), findsOne);
      await leavePhone(tester);
    });

    testWidgets('deitar o celular enche a tela também com a página web', (
      tester,
    ) async {
      await showPhone(
        tester,
        preview,
        computer: designComputer(seen: designPage),
        size: const Size(844, 390),
      );
      expect(key('leave-full'), findsOne);
      expect(key('side-chat'), findsNothing);
      await leavePhone(tester);
    });

    testWidgets('fora da conversa, um ponto diz que alguém espera você', (
      tester,
    ) async {
      await reading(tester);
      expect(key('chat-asks'), findsOne);
      expect(
        find.bySemanticsLabel('Conversa, alguém precisa de você'),
        findsOne,
      );
      expect(find.bySemanticsLabel('Prévia, 2 abertas'), findsOne);
      expect(find.bySemanticsLabel('pedidos.md'), findsOne);
      await tap(tester, 'side-chat');
      expect(key('chat-asks'), findsNothing);
      await leavePhone(tester);

      await showPhone(tester, preview, computer: designComputer(calm: true));
      expect(key('chat-asks'), findsNothing);
      await leavePhone(tester);
    });

    testWidgets('código e tabela largos rolam para o lado', (tester) async {
      final computer = designComputer();
      computer.topics[topic] = fileNow(
        'docs/pedidos.md',
        text: [
          '```',
          'uma linha de código comprida demais para a largura de um celular',
          '```',
          '',
          '| Rota | O que responde | Quem pode |',
          '|---|---|---|',
          '| `GET /pedidos` | A lista dos pedidos, de vinte em vinte '
              '| Só quem entrou na conta |',
        ].join('\n'),
      );
      await showPhone(tester, preview, computer: computer);
      final sideways = find.descendant(
        of: key('preview-scroll'),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
        ),
      );
      expect(sideways, findsNWidgets(2));
      for (final box in sideways.evaluate()) {
        final state = (box as StatefulElement).state as ScrollableState;
        expect(state.position.maxScrollExtent, greaterThan(0));
      }
      await leavePhone(tester);
    });
  });
}
