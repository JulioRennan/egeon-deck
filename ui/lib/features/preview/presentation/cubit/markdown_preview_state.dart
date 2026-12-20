part of 'markdown_preview_cubit.dart';

/// O markdown na prévia.
sealed class MarkdownPreviewState {
  const MarkdownPreviewState();
}

/// Antes do primeiro quadro do tópico.
final class PreviewLoading extends MarkdownPreviewState {
  const PreviewLoading();
}

/// O arquivo não existe (foi apagado).
final class PreviewMissing extends MarkdownPreviewState {
  const PreviewMissing();
}

/// Binário ou grande demais: não há texto para desenhar.
final class PreviewUnreadable extends MarkdownPreviewState {
  const PreviewUnreadable();
}

final class PreviewShown extends MarkdownPreviewState {
  const PreviewShown({required this.document, required this.last});

  /// Os blocos e os títulos, que o leitor mostra.
  final MarkdownDocument document;

  /// Quem mexeu por último: o destino padrão da revisão.
  final PreviewTouch? last;

  String get text => document.text;
  List<MdSourceBlock> get blocks => document.blocks;
  List<MarkdownSection> get sections => document.sections;
}
