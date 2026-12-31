import '../../../core/adapters/egeon_paths.dart';
import '../../../core/adapters/injector.dart';
import '../domain/repository/files_repository.dart';
import '../domain/repository/socket_files_repository.dart';
import '../domain/usecase/edit_files.dart';
import '../domain/usecase/query_files.dart';
import '../domain/usecase/show_turn.dart';
import '../domain/usecase/talk_to_agent.dart';
import '../domain/usecase/review_changes.dart';
import '../domain/usecase/open_in_browser.dart';
import '../domain/usecase/web_preview_requests.dart';
import '../domain/usecase/watch_files.dart';
import '../presentation/cubit/changes_cubit.dart';
import '../presentation/cubit/commits_cubit.dart';
import '../presentation/cubit/file_cubit.dart';
import '../presentation/cubit/file_syntax_cubit.dart';
import '../presentation/cubit/files_cubit.dart';
import '../presentation/cubit/files_palette_cubit.dart';
import '../presentation/cubit/files_search_cubit.dart';
import '../presentation/cubit/files_session.dart';
import '../presentation/cubit/files_tree_cubit.dart';
import '../presentation/cubit/turns_cubit.dart';

void registerFilesRepositories() {
  Injector.factory<FilesRepository>(
    () => SocketFilesRepository(
      inject(),
      inject(),
      home: inject<EgeonPaths>().userDir,
    ),
  );
}

void registerFilesDomain() {
  // Os buffers não salvos sobrevivem à troca de modo.
  Injector.lazySingleton(FilesSession.new);
  Injector.factory(() => WatchFilesBoard(inject()));
  Injector.factory(() => WatchEditorLayout(inject()));
  Injector.factory(() => WatchFile(inject()));
  Injector.factoryParam<EditFiles, String>(
    (workbenchId) => EditFiles(inject(), workbenchId),
  );
  Injector.factoryParam<TalkToAgent, String>(
    (workbenchId) => TalkToAgent(inject(), workbenchId),
  );
  Injector.factoryParam<ShowTurn, String>(
    (workbenchId) => ShowTurn(inject(), workbenchId),
  );
  Injector.factoryParam<QueryFiles, String>(
    (workbenchId) => QueryFiles(inject(), workbenchId),
  );
  Injector.factoryParam<ReviewChanges, String>(
    (workbenchId) => ReviewChanges(inject(), workbenchId),
  );
  Injector.factoryParam<ChangesCubit, String>(
    (workbenchId) => ChangesCubit(review: inject(workbenchId)),
  );
  Injector.factoryParam<CommitsCubit, String>(
    (workbenchId) => CommitsCubit(review: inject(workbenchId)),
  );
  Injector.factoryParam<TurnsCubit, String>(
    (workbenchId) => TurnsCubit(review: inject(workbenchId)),
  );
  Injector.factoryParam<FilesCubit, String>(
    (workbenchId) => FilesCubit(
      workbenchId: workbenchId,
      watch: inject(),
      watchEditor: inject(),
      edit: inject(workbenchId),
      turn: inject(workbenchId),
      talk: inject(workbenchId),
      session: inject(),
      previews: inject(workbenchId),
      browser: inject(),
    ),
  );
  Injector.factory(() => OpenInBrowser(inject()));
  Injector.factoryParam<WebPreviewRequests, String>(
    (workbenchId) => WebPreviewRequests(inject(), workbenchId),
  );
  Injector.factoryParam<FileCubit, ({String workbenchId, String path})>(
    (key) => FileCubit(
      workbenchId: key.workbenchId,
      path: key.path,
      watch: inject(),
      edit: inject(key.workbenchId),
      session: inject(),
    ),
  );
  Injector.factoryParam<FileSyntaxCubit, ({String workbenchId, String path})>(
    (key) => FileSyntaxCubit(path: key.path, edit: inject(key.workbenchId)),
  );
  Injector.factoryParam<FilesTreeCubit, String>(
    (workbenchId) => FilesTreeCubit(
      workbenchId: workbenchId,
      query: inject(workbenchId),
      session: inject(),
    ),
  );
  Injector.factoryParam<
    FilesPaletteCubit,
    ({String workbenchId, String? activePath})
  >(
    (key) => FilesPaletteCubit(
      query: inject(key.workbenchId),
      activePath: key.activePath,
    ),
  );
  Injector.factoryParam<FilesSearchCubit, String>(
    (workbenchId) => FilesSearchCubit(query: inject(workbenchId)),
  );
}
