import 'bench_panels.dart';
import 'view_mode.dart';

/// A bancada na tela, como o core Rust a conta. Lida pela casca, pela faixa de
/// abas, pelo canvas e pelo chat.
class Workbench {
  const Workbench({
    required this.id,
    required this.name,
    required this.path,
    this.project,
    this.color,
    this.view = ViewMode.canvas,
    this.template,
    this.panels = const BenchPanels(),
    this.autoName = false,
  });

  final String id;
  final String name;

  /// O caminho como o usuário o vê (com `~`).
  final String path;

  /// O nome do projeto dela; solta, nenhum.
  final String? project;

  /// Nome da cor (`blue`, `sand`…); quem a resolve é o tema.
  final String? color;
  final ViewMode view;

  /// O template de bancada de que ela nasceu; ausente, nenhum.
  final String? template;

  /// O nome é automático: a bancada se nomeia e o revê.
  final bool autoName;

  /// Os painéis abertos e a ordem deles (decisão 102).
  final BenchPanels panels;

  // Por valor: a casca devolve o mesmo painel enquanto a bancada for igual,
  // e a árvore chega inteira a cada mudança de qualquer bancada.
  @override
  bool operator ==(Object other) =>
      other is Workbench &&
      other.id == id &&
      other.name == name &&
      other.path == path &&
      other.project == project &&
      other.color == color &&
      other.view == view &&
      other.template == template &&
      other.autoName == autoName &&
      other.panels == panels;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    path,
    project,
    color,
    view,
    template,
    autoName,
    panels,
  );
}
