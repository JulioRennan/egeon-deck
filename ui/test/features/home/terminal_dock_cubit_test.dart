import 'dart:ui';

import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_deck/features/canvas/domain/usecase/watch_canvas.dart';
import 'package:egeon_deck/features/canvas/presentation/cubit/canvas_memory.dart';
import 'package:egeon_deck/features/home/presentation/cubit/terminal_dock_cubit.dart';
import 'package:egeon_deck/features/home/presentation/cubit/terminal_dock_memory.dart';
import 'package:egeon_deck/features/node/agent/domain/entities/acp_status.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_canvas_repository.dart';

const _frame = Rect.fromLTWH(0, 0, 720, 460);

const _cards = [
  CanvasCard(id: 'sh1', kind: NodeKind.shell, title: 'sh1', frame: _frame),
  CanvasCard(
    id: 'claude',
    kind: NodeKind.agent,
    title: 'claude',
    screen: 'deck.claude',
    frame: _frame,
  ),
  CanvasCard(id: 'web1', kind: NodeKind.web, title: 'web1', frame: _frame),
  CanvasCard(
    id: 'acp',
    kind: NodeKind.agent,
    title: 'acp',
    acp: AcpStatus(),
    frame: _frame,
  ),
];

void main() {
  late InMemoryCanvasRepository canvas;
  late TerminalDockMemory memory;
  late CanvasMemory canvasMemory;

  setUp(() {
    canvas = InMemoryCanvasRepository(cards: [..._cards], links: const []);
    memory = TerminalDockMemory();
    canvasMemory = CanvasMemory();
  });

  Future<TerminalDockCubit> dock([String workbenchId = 'b1']) async {
    final cubit = TerminalDockCubit(
      workbenchId: workbenchId,
      watch: WatchCanvas(canvas),
      memory: memory,
      canvas: canvasMemory,
    );
    addTearDown(cubit.close);
    await pumpEventQueue();
    return cubit;
  }

  test(
    'nasce fechado; abrir mostra o primeiro terminal e pede o foco',
    () async {
      final cubit = await dock();
      expect(cubit.state, isA<TerminalDockClosed>());
      expect(cubit.state.terminals.map((c) => c.id), [
        'sh1',
        'claude',
      ], reason: 'web e agente ACP não têm terminal');
      final focus = expectLater(cubit.focusRequests, emits(null));
      cubit.toggle();
      expect((cubit.state as TerminalDockShowing).terminal.id, 'sh1');
      await focus;
      cubit.toggle();
      expect(cubit.state, isA<TerminalDockClosed>());
    },
  );

  test('a tela é a do screen do nó, e sem ele o id', () async {
    final cubit = await dock();
    cubit
      ..toggle()
      ..follow('claude');
    expect((cubit.state as TerminalDockShowing).screen, 'deck.claude');
    cubit.follow('sh1');
    expect((cubit.state as TerminalDockShowing).screen, 'sh1');
  });

  test('seguir a conversa não pede o foco; a aba pede', () async {
    final cubit = await dock();
    cubit.toggle();
    final requests = <void>[];
    final sub = cubit.focusRequests.listen(requests.add);
    addTearDown(sub.cancel);
    cubit.follow('claude');
    await pumpEventQueue();
    expect(requests, isEmpty);
    cubit.pick('sh1');
    await pumpEventQueue();
    expect(requests, hasLength(1));
    expect((cubit.state as TerminalDockShowing).terminal.id, 'sh1');
  });

  test('os arquivos abrem no último nó com foco no canvas', () async {
    canvasMemory.keepFocus('b1', 'claude');
    final cubit = await dock();
    cubit
      ..toggle()
      ..followCanvasFocus();
    expect((cubit.state as TerminalDockShowing).terminal.id, 'claude');
  });

  test('o escolhido que sai da bancada cai no foco do canvas, depois no '
      'primeiro', () async {
    final cubit = await dock();
    cubit
      ..toggle()
      ..follow('fantasma');
    expect((cubit.state as TerminalDockShowing).terminal.id, 'sh1');
    canvasMemory.keepFocus('b1', 'claude');
    cubit.follow('outro');
    expect((cubit.state as TerminalDockShowing).terminal.id, 'claude');
  });

  test('bancada sem terminal: aberto e vazio', () async {
    canvas = InMemoryCanvasRepository(cards: const [], links: const []);
    final cubit = await dock();
    cubit.toggle();
    expect(cubit.state, isA<TerminalDockEmpty>());
  });

  test(
    'aberto, altura e escolhido voltam com a bancada, cada uma a sua',
    () async {
      final first = await dock();
      first
        ..toggle()
        ..pick('claude')
        ..resize(420);
      await first.close();

      final back = await dock();
      expect(back.state, isA<TerminalDockShowing>());
      expect((back.state as TerminalDockShowing).terminal.id, 'claude');
      expect(back.state.height, 420);

      final other = await dock('b2');
      expect(other.state, isA<TerminalDockClosed>());
      expect(other.state.height, TerminalDockCubit.defaultHeight);
    },
  );

  test('a altura não desce do mínimo', () async {
    final cubit = await dock();
    cubit.resize(10);
    expect(cubit.state.height, TerminalDockCubit.minHeight);
  });
}
