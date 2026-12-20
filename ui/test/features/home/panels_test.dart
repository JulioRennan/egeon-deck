import 'package:egeon_deck/core/domain/entities/bench_panels.dart';
import 'package:egeon_deck/features/home/domain/usecase/edit_panels.dart';
import 'package:egeon_deck/features/home/presentation/widgets/panel_row.dart';
import 'package:flutter_test/flutter_test.dart';

const canvas = PanelKind.canvas;
const chat = PanelKind.chat;
const files = PanelKind.files;

void main() {
  group('ligar e desligar (decisão 102)', () {
    test('o fechado abre sozinho: ao lado é só pelo arrasto', () {
      final p = EditPanels.toggled(const BenchPanels(open: [chat]), canvas);
      expect(p.open, [canvas]);
    });

    test('o aberto fecha e deixa os outros', () {
      final p = EditPanels.toggled(
        const BenchPanels(open: [canvas, chat]),
        chat,
      );
      expect(p.open, [canvas]);
    });

    test('abrir de fora entra na ordem da bancada, ao lado', () {
      final p = EditPanels.opened(const BenchPanels(open: [chat]), canvas);
      expect(p.open, [canvas, chat]);
    });

    test('o último aberto não fecha', () {
      const p = BenchPanels(open: [chat]);
      expect(EditPanels.toggled(p, chat), p);
    });

    test('⌥ deixa só aquele', () {
      final p = EditPanels.toggled(
        const BenchPanels(open: [canvas, chat, files]),
        files,
        solo: true,
      );
      expect(p.open, [files]);
    });
  });

  test('trocar de lugar mexe só nos dois', () {
    final p = EditPanels.swapped(const BenchPanels(), chat, files);
    expect(p.order, [canvas, files, chat]);
  });

  group('soltar numa borda', () {
    const two = BenchPanels(open: [canvas, chat]);

    test('à esquerda do primeiro', () {
      final p = EditPanels.placed(two, files, 0);
      expect(p.order.take(3), [files, canvas, chat]);
      expect(p.open, [files, canvas, chat]);
    });

    test('entre os dois', () {
      final p = EditPanels.placed(two, files, 1);
      expect(p.shown, [canvas, files, chat]);
    });

    test('à direita do último', () {
      final p = EditPanels.placed(two, files, 2);
      expect(p.shown, [canvas, chat, files]);
    });
  });

  group('larguras', () {
    test('o canvas leva a sobra; os outros ficam com o que querem', () {
      final w = PanelRow.widths([canvas, chat], 1201, {chat: 460});
      expect(w[chat], 460);
      expect(w[canvas], 740);
    });

    test(
      'sem espaço, os fixos encolhem até o mínimo e o canvas segura o dele',
      () {
        final w = PanelRow.widths(
          [canvas, chat, files],
          1200,
          {chat: 420, files: 560},
        );
        expect(w[canvas], greaterThanOrEqualTo(PanelRow.minCanvas));
        expect(w[chat]! >= PanelRow.minChat, isTrue);
        expect(w[files]! >= PanelRow.minFiles, isTrue);
        expect(w.values.fold(0.0, (a, b) => a + b), closeTo(1198, 0.01));
      },
    );

    test('sem canvas, os arquivos levam a sobra', () {
      expect(PanelRow.elastic([chat, files]), files);
      final w = PanelRow.widths([chat, files], 1001, {chat: 460});
      expect(w[chat], 460);
      expect(w[files], 540);
    });

    test('nem os mínimos cabem: cada um na proporção do seu', () {
      final w = PanelRow.widths([canvas, chat], 401, {chat: 460});
      expect(w.values.fold(0.0, (a, b) => a + b), closeTo(400, 0.01));
      expect(w[canvas]! / w[chat]!, closeTo(340 / 360, 0.001));
    });
  });

  test('o que não cabe com o mínimo fica de fora; o primeiro sempre', () {
    expect(PanelRow.fitting([canvas, chat, files], 560), [canvas]);
    expect(PanelRow.fitting([canvas, chat, files], 701), [canvas, chat]);
    expect(PanelRow.fitting([canvas, chat, files], 1122), [
      canvas,
      chat,
      files,
    ]);
    expect(PanelRow.fitting([files], 200), [files]);
  });
}
