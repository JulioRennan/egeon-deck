part of 'document_cubit.dart';

/// Um arquivo da bancada na prévia.
sealed class DocumentState {
  const DocumentState(this.file);

  /// O arquivo como veio, com quem mexeu nele; nulo até chegar.
  final PreviewFile? file;
}

final class DocumentOpening extends DocumentState {
  const DocumentOpening() : super(null);
}

/// Foi apagado no computador.
final class DocumentGone extends DocumentState {
  const DocumentGone(super.file);
}

/// Binário ou grande demais: não há texto para mostrar.
final class DocumentUnreadable extends DocumentState {
  const DocumentUnreadable(super.file);
}

final class DocumentProse extends DocumentState {
  const DocumentProse(super.file, this.document);

  final MarkdownDocument document;
}

final class DocumentCode extends DocumentState {
  const DocumentCode(super.file, this.lines);

  final List<String> lines;
}
