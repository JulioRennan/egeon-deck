part of 'preview_cubit.dart';

/// O que está aberto na prévia da bancada.
sealed class PreviewState {
  const PreviewState();

  /// Quantas o computador tem abertas.
  int get count => 0;

  /// Há um documento ou uma página à vista, que pode tomar a tela.
  bool get readable => false;
}

/// O computador ainda não contou.
final class PreviewWaiting extends PreviewState {
  const PreviewWaiting();
}

final class PreviewEmpty extends PreviewState {
  const PreviewEmpty();
}

final class PreviewOpen extends PreviewState {
  const PreviewOpen({
    required this.tabs,
    required this.shown,
    required this.count,
  });

  /// As do computador e, se ele já a fechou, a que você escolheu ver.
  final List<PreviewItem> tabs;
  final PreviewItem shown;

  @override
  final int count;

  @override
  bool get readable => true;
}

/// Uma aba: o que ela mostra e quem a abriu.
class PreviewItem {
  const PreviewItem(this.tab, {this.opener});

  /// Como a janela de prévia do computador a guarda.
  final String tab;
  final String? opener;

  EditorTab get _source => EditorTab.of(tab);

  String get title => _source.title;

  /// O arquivo que se lê aqui; nulo numa página web.
  String? get path => switch (_source.filePath) {
    final path? when !isHtmlPath(path) => path,
    _ => null,
  };

  /// Texto corrido, e não código.
  bool get prose => switch (_source) {
    PreviewTab() => true,
    FileTab(:final path) => isMarkdownPath(path),
    WebTab() => false,
  };
}
