import 'dart:ui';

import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_deck/features/template/domain/entities/template_board.dart';
import 'package:egeon_deck/features/template/domain/repository/template_canvas_repository.dart';
import 'package:egeon_deck/features/template/presentation/cubit/template_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_template_repository.dart';
import '../../support/in_memory_canvas_repository.dart';
import '../../support/inject_fakes.dart';
import '../../support/pump.dart';

const _claude = TemplateNode(
  id: 'claude',
  kind: NodeKind.agent,
  frame: Rect.fromLTWH(720, 360, 720, 460),
);
const _dev = TemplateNode(
  id: 'dev',
  kind: NodeKind.shell,
  frame: Rect.fromLTWH(1800, 360, 360, 460),
);

void main() {
  late FakeTemplateRepository repo;

  group('o template aberto', () {
    late TemplateCubit cubit;
    setUp(() {
      repo = FakeTemplateRepository();
      injectFakes(templates: repo);
      cubit = inject<TemplateCubit>();
      addTearDown(cubit.close);
    });

    test('abre, segue o core e fecha', () async {
      final opened = cubit.open(const SavedTemplate('dupla'));
      expect(cubit.state, isA<TemplateOpening>());
      await opened;
      await pump();
      expect(cubit.state, isA<TemplateEditing>());
      expect(cubit.unsaved, isFalse);
      repo.push(const TemplateBoard(name: 'x', dirty: true, nodes: [_dev]));
      await pump();
      expect((cubit.state as TemplateEditing).board.name, 'x');
      expect(cubit.unsaved, isTrue);
      cubit.leave();
      expect(cubit.state, isA<TemplateClosed>());
      await pump();
      expect(repo.calls, ['open template dupla', 'close draft-1']);
    });

    test('fechar antes de o core responder não deixa nada aberto', () async {
      final opened = cubit.open(const BlankTemplate());
      cubit.leave();
      await opened;
      await pump();
      expect(cubit.state, isA<TemplateClosed>());
      expect(repo.calls, ['open', 'close draft-1']);
    });

    test('abrir outro fecha o de antes', () async {
      await cubit.open(const BlankTemplate());
      await cubit.open(const BenchCopy('b1'));
      await pump();
      expect(repo.calls, ['open', 'close draft-1', 'open bench b1']);
      expect((cubit.state as TemplateOnScreen).draft, 'draft-2');
    });

    test('a recusa vira aviso e o modo não abre', () async {
      final failures = <Object>[];
      cubit.failures.listen(failures.add);
      repo.refuse = 'canvas vazio';
      await cubit.open(const BenchCopy('b1'));
      await pump();
      expect(cubit.state, isA<TemplateClosed>());
      expect(failures, hasLength(1));
    });

    test('salvar deixa só para leitura, e o nome de outro não', () async {
      repo
        ..board = const TemplateBoard(name: 'dupla', nodes: [_dev])
        ..taken.add('dupla');
      await cubit.open(const BlankTemplate());
      await pump();
      expect((await cubit.save())!.exists, isTrue);
      expect(cubit.state, isA<TemplateEditing>());
      expect((await cubit.save(replace: true))!.exists, isFalse);
      await pump();
      expect(cubit.state, isA<TemplateReading>());
      expect((cubit.state as TemplateReading).board.origin, 'dupla');
      cubit.edit();
      expect(cubit.state, isA<TemplateEditing>());
    });
  });

  group('a planta', () {
    test('mostra compacto e devolve o lugar de verdade', () async {
      repo = FakeTemplateRepository(
        board: const TemplateBoard(
          nodes: [_claude, _dev],
          links: [EdgeLink(a: 'claude', b: 'dev', aToB: true, bToA: false)],
        ),
      );
      final canvas = TemplateCanvasRepository(repo, InMemoryCanvasRepository());
      final shown = await canvas.watch('d').first;
      final [claude, dev] = shown.cards;
      expect(claude.frame, const Rect.fromLTWH(4280, 4140, 280, 166));
      expect(dev.frame.topLeft.dx, closeTo(4700, 0.01));
      expect(
        dev.frame.width,
        closeTo(140, 0.01),
        reason: 'terminal estreito: o card encolhe com ele',
      );
      expect(shown.links, hasLength(1));

      // Só o que andou vai ao core, com o tamanho de verdade.
      await canvas.saveFrames('d', {
        'claude': claude.frame.shift(const Offset(28, 0)),
        'dev': dev.frame,
      });
      expect(repo.calls, ['place claude 792,360 720x460']);
    });

    test('o terminal novo desce até o primeiro lugar livre', () {
      const size = Size(220, 64);
      final spot = TemplateScale.free(Offset.zero, size, const [
        Rect.fromLTWH(0, 0, 220, 64),
        Rect.fromLTWH(0, 88, 220, 64),
      ]);
      expect(spot, const Offset(0, 176));
    });
  });
}
