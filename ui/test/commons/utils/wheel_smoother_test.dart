import 'package:egeon_deck/commons/utils/wheel_smoother.dart';
import 'package:egeon_deck/commons/widgets/code_editor.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

/// A roda do mouse em deslize (o `EgeonBinding` a liga no app): um degrau
/// vira passos por 120 ms, degraus seguidos somam, virar a roda larga o
/// resto; trackpad e ⌘+roda passam direto.
void main() {
  PointerScrollEvent wheel(
    double dy, {
    PointerDeviceKind kind = PointerDeviceKind.mouse,
    Offset at = const Offset(100, 100),
  }) =>
      PointerScrollEvent(kind: kind, position: at, scrollDelta: Offset(0, dy));

  group('passos', () {
    late List<PointerEvent> sent;
    late List<FrameCallback> frames;
    late WheelSmoother smoother;
    var zooming = false;

    setUp(() {
      sent = [];
      frames = [];
      zooming = false;
      smoother = WheelSmoother(
        dispatch: sent.add,
        schedule: frames.add,
        zooming: () => zooming,
      );
    });

    /// Roda os quadros pedidos, de 16 em 16 ms, a partir de [from].
    Duration run({Duration from = Duration.zero, int? count}) {
      var now = from;
      var left = count ?? 1 << 20;
      while (frames.isNotEmpty && left-- > 0) {
        final pending = [...frames];
        frames.clear();
        for (final f in pending) {
          f(now);
        }
        now += const Duration(milliseconds: 16);
      }
      return now;
    }

    double total() => sent.fold(
      0,
      (sum, e) => sum + (e as PointerScrollEvent).scrollDelta.dy,
    );

    test('um degrau anda tudo em ~120 ms, desacelerando', () {
      expect(smoother.handle(wheel(100)), isTrue);
      expect(sent, isEmpty, reason: 'nada na hora: vai nos quadros');
      run();
      final steps = [
        for (final e in sent) (e as PointerScrollEvent).scrollDelta.dy,
      ];
      expect(steps.length, inInclusiveRange(6, 9));
      expect(total(), closeTo(100, 1e-9));
      expect(steps.first, greaterThan(steps.last), reason: 'ease-out');
      expect(frames, isEmpty, reason: 'parou de pedir quadro');
      expect(sent.every((e) => e.position == const Offset(100, 100)), isTrue);
    });

    test('degraus seguidos somam ao que falta', () {
      smoother.handle(wheel(100));
      final now = run(count: 3);
      smoother.handle(wheel(100));
      run(from: now);
      expect(total(), closeTo(200, 1e-9));
    });

    test('virar a roda larga o resto do degrau anterior', () {
      smoother.handle(wheel(100));
      final now = run(count: 2);
      final went = total();
      expect(went, inExclusiveRange(0, 100));
      smoother.handle(wheel(-40));
      run(from: now);
      expect(total(), closeTo(went - 40, 1e-9));
    });

    test('trackpad, pan/zoom e ⌘+roda passam direto', () {
      expect(
        smoother.handle(wheel(30, kind: PointerDeviceKind.trackpad)),
        isFalse,
      );
      expect(
        smoother.handle(const PointerPanZoomUpdateEvent(pan: Offset(0, 30))),
        isFalse,
      );
      smoother.handle(wheel(100));
      run(count: 2);
      final went = total();
      zooming = true;
      expect(smoother.handle(wheel(100)), isFalse, reason: 'o zoom do canvas');
      run();
      expect(total(), went, reason: 'o resto não vira zoom');
    });
  });

  group('na tela', () {
    WheelSmoother real(WidgetTester tester) => WheelSmoother(
      dispatch: tester.binding.handlePointerEvent,
      zooming: () => false,
    );

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    testWidgets('a lista desliza e para no mesmo lugar do salto', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        egHost(
          ListView.builder(
            controller: controller,
            itemExtent: 20,
            itemCount: 500,
            itemBuilder: (_, i) => Text('linha $i'),
          ),
        ),
      );
      final smoother = real(tester);
      final at = tester.getCenter(find.byType(ListView));
      smoother.handle(wheel(300, at: at));
      await tester.pump(const Duration(milliseconds: 16));
      final first = controller.offset;
      expect(first, inExclusiveRange(0, 300), reason: 'no meio do caminho');
      await settle(tester);
      expect(controller.offset, 300);
    });

    testWidgets('o editor (re_editor) rola uma vez só, o total do degrau', (
      tester,
    ) async {
      final controller = CodeEditorController(
        [for (var i = 0; i < 400; i++) 'linha $i'].join('\n'),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(egHost(CodeEditorView(controller: controller)));
      await tester.pump();
      Map<ScrollableState, double> offsets() => {
        for (final s in tester.stateList<ScrollableState>(
          find.byType(Scrollable),
        ))
          if (s.position.hasPixels) s: s.position.pixels,
      };
      final before = offsets();
      final smoother = real(tester);
      smoother.handle(
        wheel(200, at: tester.getCenter(find.byType(CodeEditorView))),
      );
      await settle(tester);
      final moved = {
        for (final e in offsets().entries)
          if (e.value != before[e.key]) e.key: e.value - before[e.key]!,
      };
      expect(moved.values, [200], reason: 'um rolador, o total do degrau');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });
}
