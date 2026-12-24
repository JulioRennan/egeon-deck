import '../../../core/adapters/injector.dart';
import '../domain/repository/preview_repository.dart';
import '../domain/repository/socket_preview_repository.dart';
import '../domain/usecase/follow_reviews.dart';
import '../domain/usecase/quote_preview.dart';
import '../domain/usecase/review_preview.dart';
import '../domain/usecase/serve_preview.dart';
import '../domain/usecase/watch_preview.dart';
import '../presentation/cubit/chrome_logins_cubit.dart';
import '../presentation/cubit/markdown_preview_cubit.dart';
import '../presentation/cubit/preview_review_cubit.dart';
import '../presentation/cubit/served_file_cubit.dart';
import '../presentation/cubit/web_preview_cubit.dart';

void registerPreviewRepositories() {
  Injector.factory<PreviewRepository>(() => SocketPreviewRepository(inject()));
}

void registerPreviewDomain() {
  Injector.factory(() => WatchPreviewFile(inject()));
  Injector.factory(() => WatchPreviewBench(inject()));
  Injector.factory(() => ServePreview(inject()));
  Injector.factory(() => OpenPreviewInBrowser(inject()));
  Injector.factoryParam<QuotePreview, String>(
    (workbenchId) => QuotePreview(inject(), inject(), inject(), workbenchId),
  );
  // Único: segue os pedidos em aberto com o arquivo fechado também.
  Injector.lazySingleton(() => FollowReviews(inject(), inject()));
  Injector.factoryParam<ReviewPreview, String>(
    (workbenchId) =>
        ReviewPreview(inject(), inject(), inject(), inject(), workbenchId),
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
    ({String workbenchId, String path, bool private})
  >(
    (key) => PreviewReviewCubit(
      path: key.path,
      review: inject(key.workbenchId),
      private: key.private,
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
      quote: inject(key.workbenchId),
      file: key.file,
      opener: key.opener,
    ),
  );
  Injector.factoryParam<ChromeLoginsCubit, String>(
    (profileId) => ChromeLoginsCubit(profileId: profileId, logins: inject()),
  );
  Injector.factoryParam<
    ServedFileCubit,
    ({String workbenchId, String path, String? url})
  >(
    (key) => ServedFileCubit(
      workbenchId: key.workbenchId,
      path: key.path,
      url: key.url,
      serve: inject(),
      browser: inject(),
    ),
  );
}
