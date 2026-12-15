part of 'markdown_preview_cubit.dart';

/// Um título do documento: o índice do bloco dele, o texto e o nível.
typedef PreviewSection = ({int block, String title, int level, bool question});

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
  const PreviewShown({
    required this.text,
    required this.blocks,
    required this.sections,
    required this.last,
  });

  final String text;
  final List<MdSourceBlock> blocks;
  final List<PreviewSection> sections;

  /// Quem mexeu por último: o destino padrão da revisão.
  final FileTouch? last;

  /// A seção do bloco [index]: o título mais próximo antes dele (ou o
  /// próprio), ou nulo antes do primeiro título.
  PreviewSection? sectionOf(int index) {
    PreviewSection? found;
    for (final s in sections) {
      if (s.block > index) break;
      found = s;
    }
    return found;
  }
}
