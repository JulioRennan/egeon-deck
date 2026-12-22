import '../entities/library.dart';
import '../repository/library_repository.dart';

/// O que se faz com um item salvo sem abrir o formulário dele.
class EditLibrary {
  const EditLibrary(this._repository);

  final LibraryRepository _repository;

  Future<String> duplicate(LibrarySection section, String name) =>
      _repository.duplicate(section, name);

  Future<void> remove(LibrarySection section, String name) =>
      _repository.remove(section, name);
}
