import '../entities/library.dart';
import '../repository/library_repository.dart';

class WatchLibrary {
  const WatchLibrary(this._repository);

  final LibraryRepository _repository;

  Stream<Library> call() => _repository.watch();
}
