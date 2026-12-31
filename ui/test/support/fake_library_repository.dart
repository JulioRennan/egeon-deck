import 'dart:async';

import 'package:egeon_client/features/library/domain/entities/library.dart';
import 'package:egeon_client/features/library/domain/errors/library_error.dart';
import 'package:egeon_client/features/library/domain/repository/library_repository.dart';

/// A biblioteca em memória: entrega a [library] dada ao assinar (nenhuma, se
/// nula), guarda cada comando em [calls] e recusa com [refuse] quando dado.
class FakeLibraryRepository implements LibraryRepository {
  FakeLibraryRepository({this.library});

  Library? library;
  final calls = <String>[];
  String? refuse;
  final _changes = StreamController<Library>.broadcast();

  void push(Library next) {
    library = next;
    _changes.add(next);
  }

  @override
  Stream<Library> watch() async* {
    if (library case final current?) yield current;
    yield* _changes.stream;
  }

  Future<void> _command(String call) async {
    calls.add(call);
    if (refuse case final message?) throw LibraryRefused(message);
  }

  @override
  Future<String> duplicate(LibrarySection section, String name) async {
    await _command('duplicate ${section.name} $name');
    return '$name-2';
  }

  @override
  Future<void> remove(LibrarySection section, String name) =>
      _command('remove ${section.name} $name');
}
