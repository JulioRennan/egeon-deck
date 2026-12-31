import '../../../core/adapters/injector.dart';
import 'package:egeon_client/features/processes/domain/repository/processes_repository.dart';
import 'package:egeon_client/features/processes/domain/repository/socket_processes_repository.dart';
import 'package:egeon_client/features/processes/domain/usecase/manage_processes.dart';
import '../presentation/cubit/processes_cubit.dart';

void registerProcessesRepositories() {
  Injector.factory<ProcessesRepository>(
    () => SocketProcessesRepository(inject()),
  );
}

void registerProcessesDomain() {
  Injector.factory(() => ManageProcesses(inject()));
  Injector.factory(() => ProcessesCubit(manage: inject()));
}
