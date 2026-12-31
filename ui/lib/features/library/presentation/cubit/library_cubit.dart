import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:egeon_client/features/library/domain/entities/library.dart';
import 'package:egeon_client/features/library/domain/errors/library_error.dart';
import 'package:egeon_client/features/library/domain/usecase/edit_library.dart';
import 'package:egeon_client/features/library/domain/usecase/watch_library.dart';

part 'library_state.dart';

/// Os componentes e os templates salvos, enquanto o painel está aberto: dono
/// da assinatura de `library`. O core manda a biblioteca inteira depois de
/// cada comando; a recusa sai por [failures], para a tela avisar.
class LibraryCubit extends Cubit<LibraryState> {
  LibraryCubit({required WatchLibrary watch, required this._edit})
    : super(const LibraryWaiting()) {
    _subscription = watch().listen(_onLibrary);
  }

  final EditLibrary _edit;
  final _failures = StreamController<LibraryError>.broadcast();
  StreamSubscription<Library>? _subscription;

  Stream<LibraryError> get failures => _failures.stream;

  void _onLibrary(Library library) => emit(switch (state) {
    LibraryJustSaved(:final section, :final name) => LibraryJustSaved(
      library,
      section,
      name,
    ),
    LibraryWaiting() || LibraryListed() => LibraryListed(library),
  });

  /// O formulário gravou [name]: a lista o destaca.
  void saved(LibrarySection section, String name) {
    final library = state.library;
    if (library != null) emit(LibraryJustSaved(library, section, name));
  }

  Future<void> duplicate(LibrarySection section, String name) =>
      _run(() async => saved(section, await _edit.duplicate(section, name)));

  Future<void> remove(LibrarySection section, String name) =>
      _run(() => _edit.remove(section, name));

  Future<void> _run(Future<void> Function() command) async {
    try {
      await command();
    } on LibraryError catch (error) {
      if (!_failures.isClosed) _failures.add(error);
    }
  }

  @override
  void emit(LibraryState state) {
    // Fechar o painel no meio de um comando não desfaz o comando.
    if (!isClosed) super.emit(state);
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _failures.close();
    return super.close();
  }
}
