import 'dart:async';

import 'package:egeon_deck/commons/utils/app_shortcut.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/domain/entities/activity_summary.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_update.dart';
import 'package:egeon_deck/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_deck/features/chat/domain/errors/chat_error.dart';
import 'package:egeon_deck/features/chat/domain/repository/conversation_requests.dart';
import 'package:egeon_deck/features/goto/domain/entities/goto_bench.dart';
import 'package:egeon_deck/features/goto/presentation/page/goto_page.dart';
import 'package:egeon_deck/features/goto/presentation/widgets/goto_palette.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_chat_repository.dart';
import '../../support/fake_goto_repository.dart';
import '../../support/inject_fakes.dart';

const _benches = [
  GotoBench(
    id: 'mig',
    name: 'migracao-flutter',
    project: 'egeon-deck',
    live: true,
    current: true,
    key: 1,
    activity: ActivitySummary(working: 1),
  ),
  GotoBench(
    id: 'perf',
    name: 'perf-canal-pro',
    project: 'canal-pro',
    live: true,
    key: 2,
    activity: ActivitySummary(attention: 1),
  ),
  GotoBench(id: 'land', name: 'Análise', project: 'egeon-deck', key: 3),
];

ChatParticipantInfo _agent(
  String id, {
  String activity = 'working',
  bool needs = false,
  String status = '',
}) => ChatParticipantInfo(
  id: id,
  address: 'x/$id',
  isAgent: true,
  activity: activity,
  needsAttention: needs,
  status: status,
);

/// O chat falso com uma thread por bancada.
class _Chats extends FakeChatRepository {
  final _by = <String, StreamController<ChatUpdate>>{};
  final open = <String>{};

  StreamController<ChatUpdate> _of(String id) =>
      _by[id] ??= StreamController<ChatUpdate>.broadcast(
        onListen: () => open.add(id),
        onCancel: () => open.remove(id),
      );

  @override
  Stream<ChatUpdate> watch(String workbenchId, {String? node}) =>
      _of(workbenchId).stream;

  void fail(String id, Object error) => _of(id).addError(error);

  void people(
    String id,
    List<ChatParticipantInfo> list, {
    List<PermissionRequest> permissions = const [],
  }) => _of(id).add(
    ChatUpdate(
      workbench: id,
      rev: 1,
      ops: [
        const ResetOp([]),
        ParticipantsOp(list),
        PermissionsOp(permissions),
      ],
    ),
  );
}

class _Palette {
  final repository = FakeGotoRepository()..push(_benches);
  final chats = _Chats();
  final requests = <ConversationRequest>[];
  var closed = false;

  Future<void> mount(WidgetTester tester) async {
    await Injector.reset();
    injectFakes(goto: repository, chat: chats);
    final box = inject<ConversationRequests>();
    final asked = box.asked.listen((_) {
      for (final id in ['mig', 'perf']) {
        if (box.take(id) case final request?) requests.add(request);
      }
    });
    addTearDown(asked.cancel);
    late BuildContext host;
    await tester.pumpWidget(
      egHost(
        fill: true,
        Builder(
          builder: (context) {
            host = context;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    showGotoPalette(host, onClosed: () => closed = true);
    await _settle(tester);
    chats.people('mig', [
      _agent('claude'),
      _agent('revisor', activity: 'done', status: 'revisa'),
    ]);
    chats.people(
      'perf',
      [_agent('medidor', activity: 'asking', needs: true)],
      permissions: const [
        PermissionRequest(
          id: 'p1',
          tool: 'Bash',
          summary: 'git push origin perf',
          agent: 'medidor',
        ),
      ],
    );
    await _settle(tester);
  }
}

/// O pulso de quem espera não para: `pumpAndSettle` não serve.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await _settle(tester);
}

Future<void> _with(
  WidgetTester tester,
  LogicalKeyboardKey modifier,
  LogicalKeyboardKey key,
) async {
  await tester.sendKeyDownEvent(modifier);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(modifier);
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String text) async {
  tester.testTextInput.enterText(text);
  await _settle(tester);
}

Finder _row(String id) => find.byKey(ValueKey('goto-$id'));

double _top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

void main() {
  testEg('sem busca: quem espera, as bancadas de pé e as conversas da atual', (
    tester,
  ) async {
    final p = _Palette();
    await p.mount(tester);
    expect(find.text('Esperando você'), findsOneWidget);
    expect(find.text('Bancadas'), findsOneWidget);
    expect(find.text('Conversas em migracao-flutter'), findsOneWidget);
    expect(find.text('Conversas em perf-canal-pro'), findsNothing);
    expect(_row('waiting:perf/medidor'), findsOneWidget);
    expect(find.text('git push origin perf'), findsOneWidget);
    expect(_row('bench:mig'), findsOneWidget);
    expect(_row('bench:perf'), findsOneWidget);
    expect(_row('bench:land'), findsNothing, reason: 'parada só na busca');
    expect(_row('room:mig/'), findsOneWidget);
    expect(_row('room:mig/claude'), findsOneWidget);
    expect(_row('room:mig/revisor'), findsOneWidget);
    expect(find.text('em trabalho'), findsOneWidget);
    expect(find.text('esperando você'), findsOneWidget);
    expect(find.text('⌘1'), findsOneWidget);
    expect(find.text('⌘2'), findsOneWidget);
    for (final hint in ['↑↓', '↵', '⌘1–9', '⌥↑↓', 'esc']) {
      expect(find.text(hint), findsOneWidget, reason: hint);
    }
    // A ordem dos grupos.
    expect(
      _top(tester, find.text('Esperando você')),
      lessThan(_top(tester, find.text('Bancadas'))),
    );
    expect(
      _top(tester, find.text('Bancadas')),
      lessThan(_top(tester, find.text('Conversas em migracao-flutter'))),
    );
    expect(tester.getSize(find.byType(GotoPalette)).width, GotoPalette.width);
    expect(_top(tester, find.byType(GotoPalette)), GotoPalette.top);
    expect(p.chats.open, {'mig', 'perf'}, reason: 'só as de pé se assinam');
  });

  testEg('sem busca só se assina a atual e quem pede; buscando, as de pé', (
    tester,
  ) async {
    final p = _Palette();
    await p.mount(tester);
    p.repository.push(const [
      ..._benches,
      GotoBench(id: 'calma', name: 'ociosa', live: true),
    ]);
    await _settle(tester);
    expect(p.chats.open, {'mig', 'perf'});
    await _type(tester, 'vig');
    expect(p.chats.open, {'mig', 'perf', 'calma'});
    p.chats.people('calma', [_agent('vigia')]);
    await _settle(tester);
    expect(_row('room:calma/vigia'), findsOneWidget);
    await _type(tester, '');
    expect(p.chats.open, {'mig', 'perf', 'calma'}, reason: 'já veio, fica');
    expect(_row('room:calma/vigia'), findsNothing);
  });

  testEg('a que deixa de pedir solta a thread e sai do Esperando', (
    tester,
  ) async {
    final p = _Palette();
    await p.mount(tester);
    p.repository.push([
      _benches[0],
      const GotoBench(id: 'perf', name: 'perf-canal-pro', live: true, key: 2),
    ]);
    await _settle(tester);
    expect(p.chats.open, {'mig'});
    expect(find.text('Esperando você'), findsNothing);
  });

  testEg('falha de um chat não derruba a paleta', (tester) async {
    final p = _Palette();
    await p.mount(tester);
    p.chats.fail('mig', const ChatOffline());
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(GotoPalette), findsOneWidget);
  });

  testEg('composição vazia depois de confirmar não prende as teclas', (
    tester,
  ) async {
    final p = _Palette();
    await p.mount(tester);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'claude',
        selection: TextSelection.collapsed(offset: 6),
        composing: TextRange.collapsed(6),
      ),
    );
    await _settle(tester);
    await _key(tester, LogicalKeyboardKey.enter);
    expect(p.requests.single.agent, 'claude');
  });

  testEg('o estado e o número ficam encostados à direita da linha', (
    tester,
  ) async {
    final p = _Palette();
    await p.mount(tester);
    for (final id in ['bench:mig', 'bench:perf']) {
      final row = _row(id);
      final key = find.descendant(of: row, matching: find.textContaining('⌘'));
      expect(
        tester.getRect(row).right - tester.getRect(key).right,
        lessThan(20),
        reason: id,
      );
    }
  });

  testEg('buscando acha parada e conversa de outra bancada, sem acento', (
    tester,
  ) async {
    final p = _Palette();
    await p.mount(tester);
    await _type(tester, 'analise');
    expect(_row('bench:land'), findsOneWidget);
    expect(find.text('sem terminais'), findsOneWidget);
    expect(_row('bench:mig'), findsNothing);
    expect(find.text('Esperando você'), findsNothing);

    await _type(tester, 'medi');
    expect(_row('room:perf/medidor'), findsOneWidget);
    expect(_row('waiting:perf/medidor'), findsOneWidget);
    expect(find.text('Conversas em perf-canal-pro'), findsOneWidget);
    expect(_row('room:mig/claude'), findsNothing);

    await _type(tester, 'perf');
    expect(_row('bench:perf'), findsOneWidget);
    expect(
      _row('room:perf/medidor'),
      findsNothing,
      reason: 'o nome da bancada não traz os agentes dela',
    );

    await _type(tester, 'zzz');
    expect(find.text('Nada encontrado.'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.enter);
    expect(p.closed, isFalse);
  });

  testEg('Enter abre a primeira linha: a conversa de quem espera, no chat', (
    tester,
  ) async {
    final p = _Palette();
    await p.mount(tester);
    await _key(tester, LogicalKeyboardKey.enter);
    expect(p.closed, isTrue);
    expect(find.byType(GotoPalette), findsNothing);
    expect(p.repository.commands, ['abrir:perf', 'chat:perf']);
    expect(p.requests.single.workbenchId, 'perf');
    expect(p.requests.single.agent, 'medidor');
    expect(p.chats.open, isEmpty, reason: 'fechada, solta as assinaturas');
  });

  testEg('as setas escolhem, dão a volta, e a bancada abre como está', (
    tester,
  ) async {
    final p = _Palette();
    await p.mount(tester);
    await _key(tester, LogicalKeyboardKey.arrowDown);
    await _key(tester, LogicalKeyboardKey.arrowDown);
    await _key(tester, LogicalKeyboardKey.enter);
    expect(p.repository.commands, ['abrir:perf']);
    expect(p.requests, isEmpty);
  });

  testEg('↑ na primeira vai à última: a conversa do revisor', (tester) async {
    final p = _Palette();
    await p.mount(tester);
    await _key(tester, LogicalKeyboardKey.arrowUp);
    await _key(tester, LogicalKeyboardKey.enter);
    expect(p.repository.commands, ['abrir:mig', 'chat:mig']);
    expect(p.requests.single.agent, 'revisor');
  });

  testEg('⌥↓ anda só pelas conversas, pulando as bancadas', (tester) async {
    final p = _Palette();
    await p.mount(tester);
    await _with(
      tester,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.arrowDown,
    );
    await _key(tester, LogicalKeyboardKey.enter);
    expect(p.requests.single.workbenchId, 'mig');
    expect(p.requests.single.agent, isNull, reason: 'a Geral');
  });

  testEg('filtrar e clicar abre o escolhido', (tester) async {
    final p = _Palette();
    await p.mount(tester);
    await _type(tester, 'claude');
    await tester.tap(_row('room:mig/claude'));
    await _settle(tester);
    expect(p.closed, isTrue);
    expect(p.requests.single.agent, 'claude');
  });

  testEg('⌘2 abre a bancada de número 2, mesmo filtrada', (tester) async {
    final p = _Palette();
    await p.mount(tester);
    await _type(tester, 'claude');
    await _with(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.digit2);
    expect(p.closed, isTrue);
    expect(p.repository.commands, ['abrir:perf']);
  });

  testEg('Esc, o clique fora e o ⌘K fecham sem abrir nada', (tester) async {
    for (final close in <Future<void> Function()>[
      () => _key(tester, LogicalKeyboardKey.escape),
      () async {
        await tester.tapAt(const Offset(20, 700));
        await _settle(tester);
      },
      () => _with(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.keyK),
    ]) {
      final p = _Palette();
      await p.mount(tester);
      await close();
      expect(p.closed, isTrue);
      expect(find.byType(GotoPalette), findsNothing);
      expect(p.repository.commands, isEmpty);
    }
  });

  testEg('o ⌘W não passa pela paleta ao menu', (tester) async {
    final p = _Palette();
    await p.mount(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW), isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    expect(p.closed, isFalse);
  });

  testEg('recusa do core ao abrir não estoura', (tester) async {
    final p = _Palette();
    await p.mount(tester);
    p.repository.refuse = true;
    await _key(tester, LogicalKeyboardKey.enter);
    expect(p.closed, isTrue);
    expect(p.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testEg('fora do macOS: Ctrl+K fecha e as dicas são as de lá', (tester) async {
    debugUsesCommandKey = false;
    addTearDown(() => debugUsesCommandKey = true);
    final p = _Palette();
    await p.mount(tester);
    expect(find.text('Ctrl+Shift+1–9'), findsOneWidget);
    expect(find.text('Alt+↑↓'), findsOneWidget);
    expect(find.text('Ctrl+Shift+2'), findsOneWidget);
    await _with(
      tester,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.keyK,
    );
    expect(p.closed, isTrue);
  });
}
