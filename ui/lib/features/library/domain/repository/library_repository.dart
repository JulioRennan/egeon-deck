import '../entities/library.dart';
import '../errors/library_error.dart';

/// Os componentes e os templates salvos. Falha como [LibraryError].
abstract interface class LibraryRepository {
  /// A biblioteca inteira a cada mudança.
  Stream<Library> watch();

  /// Uma cópia, com o nome livre mais perto; devolve esse nome.
  Future<String> duplicate(LibrarySection section, String name);

  Future<void> remove(LibrarySection section, String name);
}
