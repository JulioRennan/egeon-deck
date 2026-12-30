import '../../../core/adapters/injector.dart';
import '../../../core/adapters/png_file.dart';
import '../domain/entities/chat_thread.dart';
import '../domain/entities/chat_voice.dart';
import '../domain/repository/chat_repository.dart';
import '../domain/repository/dictation_repository.dart';
import '../domain/repository/socket_chat_repository.dart';
import '../domain/repository/socket_dictation_repository.dart';
import '../domain/usecase/chat_actions.dart';
import '../domain/usecase/dictate.dart';
import '../domain/usecase/watch_chat.dart';
import '../presentation/cubit/chat_attachments_cubit.dart';
import '../presentation/cubit/chat_composer_cubit.dart';
import '../presentation/cubit/chat_conversation_cubit.dart';
import '../presentation/cubit/chat_dictation_cubit.dart';
import '../presentation/cubit/chat_file_quotes_cubit.dart';
import '../presentation/cubit/chat_pending_reviews_cubit.dart';
import '../presentation/cubit/chat_queue_cubit.dart';
import '../presentation/cubit/chat_send_mode_cubit.dart';
import '../presentation/cubit/chat_voice_cubit.dart';

void registerChatRepositories() {
  Injector.factory<ChatRepository>(() => SocketChatRepository(inject()));
  Injector.factory<DictationRepository>(
    () => SocketDictationRepository(inject()),
  );
}

void registerChatDomain() {
  Injector.factory(() => WatchChat(inject()));
  Injector.factory(() => Dictate(inject()));
  Injector.factory(() => ChatDictationCubit(dictate: inject()));
  Injector.factory(() => ChatActions(inject(), inject()));
  Injector.factoryParam<ChatPendingReviewsCubit, String>(
    (workbenchId) =>
        ChatPendingReviewsCubit(workbenchId: workbenchId, reviews: inject()),
  );
  Injector.factoryParam<ChatFileQuotesCubit, String>(
    (workbenchId) =>
        ChatFileQuotesCubit(workbenchId: workbenchId, quotes: inject()),
  );
  Injector.factoryParam<ChatConversationCubit, String>(
    (workbenchId) => ChatConversationCubit(
      workbenchId: workbenchId,
      watch: inject(),
      actions: inject(),
      reveals: inject(),
    ),
  );
  Injector.factoryParam<NodeChatCubit, ({String workbenchId, String nodeId})>(
    (node) => NodeChatCubit(
      workbenchId: node.workbenchId,
      node: node.nodeId,
      watch: inject(),
      actions: inject(),
    ),
  );
  // O composer segue a thread da conversa da mesma bancada.
  Injector.factoryParam<ChatComposerCubit, ChatFeed>(
    (feed) => ChatComposerCubit(
      workbenchId: feed.workbenchId,
      threads: feed.threads,
      actions: inject(),
      requests: inject(),
      focus: inject(),
    ),
  );
  // A voz ouve os eventos que a conversa da mesma bancada recebe.
  Injector.factoryParam<ChatVoiceCubit, ChatVoiceFeed>(
    (feed) => ChatVoiceCubit(
      workbenchId: feed.workbenchId,
      events: feed.events,
      actions: inject(),
    ),
  );
  // A fila da bancada segue a mesma thread; os usecases são os da fila.
  Injector.factoryParam<ChatQueueCubit, ChatFeed>(
    (feed) => ChatQueueCubit(
      workbenchId: feed.workbenchId,
      threads: feed.threads,
      watch: inject(feed.workbenchId),
      edit: inject(feed.workbenchId),
      actions: inject(),
    ),
  );
  Injector.factory(ChatSendModeCubit.new);
  Injector.factory(() => ChatAttachmentsCubit(savePng: saveDroppedPng));
}

/// A thread de uma bancada para quem a segue sem assiná-la de novo.
typedef ChatFeed = ({String workbenchId, Stream<ChatThread> threads});

/// Os eventos de voz de uma bancada.
typedef ChatVoiceFeed = ({String workbenchId, Stream<VoiceEvent> events});
