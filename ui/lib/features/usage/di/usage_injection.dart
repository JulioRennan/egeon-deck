import '../../../core/adapters/injector.dart';
import '../domain/repository/socket_usage_repository.dart';
import '../domain/repository/usage_repository.dart';
import '../domain/usecase/dismiss_limit_alert.dart';
import '../domain/usecase/set_limit_alerts.dart';
import '../domain/usecase/watch_limits.dart';
import '../domain/usecase/watch_usage.dart';
import '../presentation/cubit/limits_cubit.dart';
import '../presentation/cubit/usage_cubit.dart';

void registerUsageRepositories() {
  Injector.factory<UsageRepository>(() => SocketUsageRepository(inject()));
}

void registerUsageDomain() {
  Injector.factory(() => WatchUsage(inject()));
  Injector.factory(() => WatchLimits(inject()));
  Injector.factory(() => DismissLimitAlert(inject()));
  Injector.factory(() => SetLimitAlerts(inject()));
  Injector.factory(
    () => LimitsCubit(watch: inject(), dismiss: inject(), alerts: inject()),
  );
  Injector.factoryParam<UsageCubit, String>(
    (workbenchId) => UsageCubit(workbenchId: workbenchId, watch: inject()),
  );
}
