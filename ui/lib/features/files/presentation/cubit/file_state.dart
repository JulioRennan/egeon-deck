part of 'file_cubit.dart';

/// Um arquivo aberto: esperando o core, ilegível aqui, igual ao disco, com
/// edição não salva, gravando ou em conflito com o disco.
sealed class FileState {
  const FileState();

  /// O que o core mandou por último (nulo enquanto espera).
  FileDocument? get document => switch (this) {
    FileLoading() => null,
    FileMissing(:final document) ||
    FileBinary(:final document) ||
    FileTooLarge(:final document) ||
    FileClean(:final document) ||
    FileDirty(:final document) ||
    FileSaving(:final document) ||
    FileConflicted(:final document) => document,
  };

  /// O texto que a tela mostra.
  String? get text => switch (this) {
    FileDirty(:final text) ||
    FileSaving(:final text) ||
    FileConflicted(:final text) => text,
    _ => document?.text,
  };

  /// O ponto na aba.
  bool get unsaved =>
      this is FileDirty || this is FileSaving || this is FileConflicted;

  /// Só leitura enquanto um agente edita este arquivo no turno em curso.
  bool get locked => document?.lockedBy != null;
}

final class FileLoading extends FileState {
  const FileLoading();
}

/// Apagado no disco: a aba oferece fechar.
final class FileMissing extends FileState {
  const FileMissing(this.document);

  @override
  final FileDocument document;
}

final class FileBinary extends FileState {
  const FileBinary(this.document);

  @override
  final FileDocument document;
}

final class FileTooLarge extends FileState {
  const FileTooLarge(this.document);

  @override
  final FileDocument document;
}

final class FileClean extends FileState {
  const FileClean(this.document);

  @override
  final FileDocument document;
}

final class FileDirty extends FileState {
  const FileDirty(this.document, this.text);

  @override
  final FileDocument document;

  @override
  final String text;
}

final class FileSaving extends FileState {
  const FileSaving(this.document, this.text);

  @override
  final FileDocument document;

  @override
  final String text;
}

/// O disco mudou com edição local: faixa com Recarregar e Manter o meu.
final class FileConflicted extends FileState {
  const FileConflicted(this.document, this.text);

  @override
  final FileDocument document;

  @override
  final String text;
}
