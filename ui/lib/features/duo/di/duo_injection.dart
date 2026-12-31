import '../../../core/adapters/injector.dart';
import '../domain/repository/duo_repository.dart';
import '../domain/repository/socket_duo_repository.dart';
import '../domain/usecase/keep_routine.dart';
import '../domain/usecase/shape_duo.dart';
import '../domain/usecase/talk_to_duo.dart';
import '../domain/usecase/watch_duos.dart';
import '../presentation/cubit/duo_form_cubit.dart';
import '../presentation/cubit/duo_presence_cubit.dart';
import '../presentation/cubit/duo_screen_cubit.dart';
import '../presentation/cubit/duos_cubit.dart';
import '../presentation/cubit/routine_form_cubit.dart';

void registerDuoRepositories() {
  Injector.factory<DuoRepository>(
    () => SocketDuoRepository(inject(), inject()),
  );
}

void registerDuoDomain() {
  Injector.factory(() => WatchDuos(inject()));
  Injector.factory(() => TalkToDuo(inject()));
  Injector.factory(() => ShapeDuo(inject(), inject()));
  Injector.factory(() => KeepRoutine(inject()));
  // A casca cria um de cada e os reparte (BlocProvider na raiz da casca).
  Injector.factory(
    () => DuosCubit(watch: inject(), talk: inject(), routines: inject()),
  );
  Injector.factory(DuoScreenCubit.new);
  Injector.factory(DuoPresenceCubit.new);
  Injector.factory(() => DuoFormCubit(inject()));
  Injector.factoryParam<RoutineFormCubit, RoutineTarget>(
    (target) => RoutineFormCubit(target, inject()),
  );
}
