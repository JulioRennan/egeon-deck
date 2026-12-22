/// Um painel da bancada (decisão 102).
enum PanelKind {
  canvas('canvas', 'Canvas'),
  chat('chat', 'Chat'),
  files('files', 'Arquivos');

  const PanelKind(this.wire, this.label);

  final String wire;
  final String label;

  static PanelKind? fromWire(Object? raw) {
    for (final p in values) {
      if (p.wire == raw) return p;
    }
    return null;
  }
}

/// Os painéis de uma bancada como o core os resolve: a ordem inteira, os
/// abertos nela (nunca vazio) e a largura guardada do chat. A do arquivos é
/// a do editor (`sideWidth`).
class BenchPanels {
  const BenchPanels({
    this.order = PanelKind.values,
    this.open = const [PanelKind.canvas],
    this.chatWidth,
  });

  final List<PanelKind> order;
  final List<PanelKind> open;
  final double? chatWidth;

  bool isOpen(PanelKind panel) => open.contains(panel);

  /// Os abertos, na ordem.
  List<PanelKind> get shown => [
    for (final p in order)
      if (open.contains(p)) p,
  ];

  factory BenchPanels.fromMap(Map<String, Object?>? map) {
    if (map == null) return const BenchPanels();
    List<PanelKind> kinds(Object? raw) => [
      for (final p in (raw as List<Object?>? ?? const []))
        ?PanelKind.fromWire(p),
    ];
    final order = kinds(map['order']);
    final open = kinds(map['open']);
    return BenchPanels(
      order: order.length == PanelKind.values.length ? order : PanelKind.values,
      open: open.isEmpty ? const [PanelKind.canvas] : open,
      chatWidth: (map['chat_width'] as num?)?.toDouble(),
    );
  }

  Map<String, Object?> toMap() => {
    'order': [for (final p in order) p.wire],
    'open': [for (final p in open) p.wire],
    'chat_width': ?chatWidth,
  };

  @override
  bool operator ==(Object other) =>
      other is BenchPanels &&
      _same(other.order, order) &&
      _same(other.open, open) &&
      other.chatWidth == chatWidth;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(order), Object.hashAll(open), chatWidth);

  static bool _same(List<PanelKind> a, List<PanelKind> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
