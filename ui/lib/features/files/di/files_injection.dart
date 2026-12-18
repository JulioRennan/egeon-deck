import '../../../core/adapters/egeon_paths.dart';
import '../../../core/adapters/injector.dart';
import '../domain/repository/files_repository.dart';
import '../domain/repository/socket_files_repository.dart';
import '../domain/usecase/edit_files.dart';
import '../domain/usecase/query_files.dart';
import '../domain/usecase/quote_in_chat.dart';
import '../domain/usecase/serve_file.dart';
import '../domain/usecase/open_in_browser.dart';
import '../domain/usecase/review_file.dart';
import '../domain/usecase/web_preview_requests.dart';
import '../domain/usecase/watch_files.dart';
import '../presentation/cubit/file_cubit.dart';
import '../presentation/cubit/file_syntax_cubit.dart';
import '../presentation/cubit/files_cubit.dart';
import '../presentation/cubit/files_palette_cubit.dart';
import '../presentation/cubit/files_search_cubit.dart';
import '../presentation/cubit/files_session.dart';
import '../presentation/cubit/files_tree_cubit.dart';
import '../presentation/cubit/markdown_preview_cubit.dart';
import '../presentation/cubit/preview_review_cubit.dart';
import '../presentation/cubit/web_preview_cubit.dart';
import '../presentation/cubit/web_width_cubit.dart';
import '../presentation/cubit/served_file_cubit.dart';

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
  Injector.factoryParam<QuoteInChat, String>(
    (workbenchId) =>
        QuoteInChat(inject(), inject(), inject(), inject(), workbenchId),
  );
  Injector.factoryParam<ReviewFile, String>(
    (workbenchId) => ReviewFile(inject(), inject(), inject(), workbenchId),
  );
  Injector.factoryParam<QueryFiles, String>(
    (workbenchId) => QueryFiles(inject(), workbenchId),
  );
  Injector.factoryParam<FilesCubit, String>(
    (workbenchId) => FilesCubit(
      workbenchId: workbenchId,
      watch: inject(),
      watchEditor: inject(),
      edit: inject(workbenchId),
      chat: inject(workbenchId),
      session: inject(),
      previews: inject(workbenchId),
      browser: inject(),
    ),
  );
  Injector.factoryParam<
    WebPreviewCubit,
    ({
      String workbenchId,
      String url,
      String script,
      String? opener,
      String? file,
    })
  >(
    (key) => WebPreviewCubit(
      workbenchId: key.workbenchId,
      url: key.url,
      script: key.script,
      create: inject(),
      watch: inject(),
      serve: inject(),
      file: key.file,
      opener: key.opener,
    ),
  );
  Injector.factory(WebWidthCubit.new);
  Injector.factory(() => OpenInBrowser(inject()));
  Injector.factory(() => ServeFile(inject()));
  Injector.factoryParam<ServedFileCubit, ({String workbenchId, String path})>(
    (key) => ServedFileCubit(
      workbenchId: key.workbenchId,
      path: key.path,
      serve: inject(),
    ),
  );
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
  Injector.factoryParam<
    MarkdownPreviewCubit,
    ({String workbenchId, String path})
  >(
    (key) => MarkdownPreviewCubit(
      workbenchId: key.workbenchId,
      path: key.path,
      watch: inject(),
    ),
  );
  Injector.factoryParam<
    PreviewReviewCubit,
    ({String workbenchId, String path})
  >(
    (key) =>
        PreviewReviewCubit(path: key.path, review: inject(key.workbenchId)),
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
