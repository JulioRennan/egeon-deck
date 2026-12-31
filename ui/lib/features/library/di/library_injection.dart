import '../../../core/adapters/injector.dart';
import 'package:egeon_client/features/library/domain/repository/library_repository.dart';
import 'package:egeon_client/features/library/domain/repository/socket_library_repository.dart';
import 'package:egeon_client/features/library/domain/usecase/edit_library.dart';
import 'package:egeon_client/features/library/domain/usecase/watch_library.dart';
import '../presentation/cubit/library_cubit.dart';
import '../presentation/cubit/library_panel_cubit.dart';

void registerLibraryRepositories() {
  Injector.factory<LibraryRepository>(() => SocketLibraryRepository(inject()));
}

void registerLibraryDomain() {
  Injector.factory(() => WatchLibrary(inject()));
  Injector.factory(() => EditLibrary(inject()));
  Injector.factory(() => LibraryCubit(watch: inject(), edit: inject()));
  // A casca cria um só e o reparte (BlocProvider na raiz da casca).
  Injector.factory(LibraryPanelCubit.new);
}
