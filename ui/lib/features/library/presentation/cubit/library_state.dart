part of 'library_cubit.dart';

/// A biblioteca: esperando o core, com o que ele mandou, ou com um item que
/// acabou de ser salvo em destaque.
sealed class LibraryState {
  const LibraryState();

  Library? get library => switch (this) {
    LibraryWaiting() => null,
    LibraryListed(:final library) ||
    LibraryJustSaved(:final library) => library,
  };

  bool isNew(LibrarySection section, String name) => switch (this) {
    LibraryJustSaved(section: final s, name: final n) =>
      s == section && n == name,
    LibraryWaiting() || LibraryListed() => false,
  };
}

final class LibraryWaiting extends LibraryState {
  const LibraryWaiting();
}

final class LibraryListed extends LibraryState {
  const LibraryListed(this.library);

  @override
  final Library library;
}

final class LibraryJustSaved extends LibraryState {
  const LibraryJustSaved(this.library, this.section, this.name);

  @override
  final Library library;
  final LibrarySection section;
  final String name;
}
