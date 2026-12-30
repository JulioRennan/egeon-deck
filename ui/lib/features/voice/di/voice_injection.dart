import '../../../core/adapters/injector.dart';
import '../domain/repository/socket_voice_repository.dart';
import '../domain/repository/socket_voice_words_repository.dart';
import '../domain/repository/voice_repository.dart';
import '../domain/repository/voice_words_repository.dart';
import '../domain/usecase/drive_voice.dart';
import '../domain/usecase/edit_voice_words.dart';
import '../domain/usecase/watch_voice.dart';
import '../presentation/cubit/voice_cubit.dart';
import '../presentation/cubit/voice_words_cubit.dart';

void registerVoiceRepositories() {
  Injector.factory<VoiceRepository>(() => SocketVoiceRepository(inject()));
  Injector.factory<VoiceWordsRepository>(
    () => SocketVoiceWordsRepository(inject()),
  );
}

void registerVoiceDomain() {
  Injector.factory(() => WatchVoice(inject()));
  Injector.factory(() => DriveVoice(inject()));
  Injector.factory(() => EditVoiceWords(inject()));
  Injector.factory(() => VoiceWordsCubit(inject()));
  Injector.factory(() => VoiceCubit(watch: inject(), drive: inject()));
}
