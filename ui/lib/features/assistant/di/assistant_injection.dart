import '../../../core/adapters/injector.dart';
import '../domain/repository/assistant_repository.dart';
import '../domain/repository/socket_assistant_repository.dart';
import '../domain/usecase/edit_assistant.dart';
import '../presentation/cubit/assistant_cubit.dart';

void registerAssistantRepositories() {
  Injector.factory<AssistantRepository>(
    () => SocketAssistantRepository(inject()),
  );
}

void registerAssistantDomain() {
  Injector.factory(() => EditAssistant(inject()));
  Injector.factory(() => AssistantCubit(inject()));
}
