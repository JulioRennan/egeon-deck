import '../../../core/adapters/injector.dart';
import '../domain/repository/remote_repository.dart';
import '../domain/repository/socket_remote_repository.dart';
import '../presentation/cubit/remote_cubit.dart';

void registerRemoteRepositories() {
  Injector.factory<RemoteRepository>(() => SocketRemoteRepository(inject()));
}

void registerRemoteDomain() {
  Injector.factory(() => RemoteCubit(inject()));
}
