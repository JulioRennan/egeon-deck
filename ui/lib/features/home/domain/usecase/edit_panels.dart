import '../../../../core/domain/entities/bench_panels.dart';
import '../repository/shell_repository.dart';

/// Os gestos nos painéis de uma bancada (decisão 102): cada um vira os
/// painéis inteiros, que o core confere e guarda.
class EditPanels {
  const EditPanels(this._repository);

  final ShellRepository _repository;

  /// O ícone do cabeçalho: o painel fechado abre sozinho no lugar dos
  /// abertos (pôr ao lado é pelo arrasto); o aberto fecha, sem fechar o
  /// último. Com ⌥ ([solo]) fica só ele.
  Future<void> toggle(
    String benchId,
    BenchPanels panels,
    PanelKind panel, {
    bool solo = false,
  }) {
    final next = toggled(panels, panel, solo: solo);
    if (next == panels) return Future.value();
    return _repository.setPanels(benchId, next);
  }

  /// Abrir de fora (um arquivo, a biblioteca): o painel entra ao lado dos
  /// abertos, sem tirar nenhum.
  Future<void> show(String benchId, BenchPanels panels, PanelKind panel) {
    if (panels.isOpen(panel)) return Future.value();
    return _repository.setPanels(benchId, opened(panels, panel));
  }

  /// O cabeçalho de um painel solto sobre outro: os dois trocam de lugar.
  Future<void> swap(
    String benchId,
    BenchPanels panels,
    PanelKind a,
    PanelKind b,
  ) => _repository.setPanels(benchId, swapped(panels, a, b));

  /// O ícone solto numa borda da bancada: abre [panel] na posição [slot]
  /// entre os abertos (0 é a borda esquerda, o número de abertos a direita).
  Future<void> place(
    String benchId,
    BenchPanels panels,
    PanelKind panel,
    int slot,
  ) => _repository.setPanels(benchId, placed(panels, panel, slot));

  /// A divisória solta: as larguras novas do chat e do arquivos.
  Future<void> resize(
    String benchId,
    BenchPanels panels, {
    double? chat,
    double? files,
  }) => _repository.setPanels(
    benchId,
    BenchPanels(
      order: panels.order,
      open: panels.open,
      chatWidth: chat ?? panels.chatWidth,
    ),
    filesWidth: files,
  );

  static BenchPanels toggled(
    BenchPanels p,
    PanelKind panel, {
    bool solo = false,
  }) {
    if (solo) return _with(p, open: [panel]);
    if (p.isOpen(panel)) {
      if (p.open.length == 1) return p;
      return _with(
        p,
        open: [
          for (final x in p.open)
            if (x != panel) x,
        ],
      );
    }
    return _with(p, open: [panel]);
  }

  static BenchPanels opened(BenchPanels p, PanelKind panel) =>
      _with(p, open: [...p.open, panel]);

  static BenchPanels swapped(BenchPanels p, PanelKind a, PanelKind b) {
    final order = [...p.order];
    final i = order.indexOf(a);
    final j = order.indexOf(b);
    if (i < 0 || j < 0) return p;
    order[i] = b;
    order[j] = a;
    return _with(p, order: order);
  }

  static BenchPanels placed(BenchPanels p, PanelKind panel, int slot) {
    final shown = [
      for (final x in p.shown)
        if (x != panel) x,
    ];
    final order = [
      for (final x in p.order)
        if (x != panel) x,
    ];
    if (slot >= shown.length) {
      final at = shown.isEmpty ? order.length : order.indexOf(shown.last) + 1;
      order.insert(at, panel);
    } else {
      order.insert(
        order.indexOf(shown[slot.clamp(0, shown.length - 1)]),
        panel,
      );
    }
    return _with(p, order: order, open: {...p.open, panel}.toList());
  }

  static BenchPanels _with(
    BenchPanels p, {
    List<PanelKind>? order,
    List<PanelKind>? open,
  }) {
    final o = order ?? p.order;
    final opened = open ?? p.open;
    return BenchPanels(
      order: o,
      open: [
        for (final x in o)
          if (opened.contains(x)) x,
      ],
      chatWidth: p.chatWidth,
    );
  }
}
