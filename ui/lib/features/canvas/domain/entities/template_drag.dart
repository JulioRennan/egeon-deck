import 'dart:ui';

/// Um template no ar, da barra para o canvas.
class TemplateDrag {
  const TemplateDrag({
    required this.name,
    required this.nodes,
    required this.preview,
    this.linked = false,
  });

  final String name;

  /// Os nomes dos nós que entram, se a bancada não tiver outros iguais.
  final List<String> nodes;

  /// Os nós se falam entre si no template.
  final bool linked;

  /// O tamanho da prévia que segue o ponteiro.
  final Size preview;
}
