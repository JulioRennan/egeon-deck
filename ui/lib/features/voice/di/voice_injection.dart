import '../../../core/adapters/injector.dart';
import '../domain/repository/socket_voice_repository.dart';
import '../domain/repository/voice_repository.dart';
import '../domain/usecase/drive_voice.dart';
import '../domain/usecase/watch_voice.dart';
import '../presentation/cubit/voice_cubit.dart';

void registerVoiceRepositories() {
  Injector.factory<VoiceRepository>(() => SocketVoiceRepository(inject()));
}

void registerVoiceDomain() {
  Injector.factory(() => WatchVoice(inject()));
  Injector.factory(() => DriveVoice(inject()));
  Injector.factory(() => VoiceCubit(watch: inject(), drive: inject()));
}
