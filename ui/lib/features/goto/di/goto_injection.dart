import '../../../core/adapters/injector.dart';
import '../domain/repository/goto_repository.dart';
import '../domain/repository/socket_goto_repository.dart';
import '../domain/usecase/open_goto_entry.dart';
import '../domain/usecase/watch_goto.dart';
import '../presentation/cubit/goto_cubit.dart';

void registerGotoRepositories() {
  Injector.factory<GotoRepository>(() => SocketGotoRepository(inject()));
}

void registerGotoDomain() {
  Injector.factory(() => WatchGoto(inject(), inject()));
  Injector.factory(() => OpenGotoEntry(inject(), inject()));
  Injector.factory(() => GotoCubit(watch: inject(), open: inject()));
}
