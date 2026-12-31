import '../../../core/adapters/injector.dart';
import 'package:egeon_client/features/canvas/domain/usecase/edit_links.dart';
import 'package:egeon_client/features/canvas/domain/usecase/remove_node.dart';
import 'package:egeon_client/features/canvas/domain/usecase/save_frames.dart';
import 'package:egeon_client/features/canvas/domain/usecase/set_ui_focus.dart';
import 'package:egeon_client/features/canvas/domain/usecase/watch_canvas.dart';
import '../domain/repository/socket_template_repository.dart';
import '../domain/repository/template_canvas_repository.dart';
import '../domain/repository/template_repository.dart';
import '../domain/usecase/edit_template.dart';
import '../domain/usecase/open_template.dart';
import '../domain/usecase/save_template.dart';
import '../domain/usecase/watch_template.dart';
import '../presentation/cubit/template_canvas_cubit.dart';
import '../presentation/cubit/template_cubit.dart';

void registerTemplateRepositories() {
  Injector.factory<TemplateRepository>(
    () => SocketTemplateRepository(inject()),
  );
}

void registerTemplateDomain() {
  Injector.factory(() => OpenTemplate(inject()));
  Injector.factory(() => WatchTemplate(inject()));
  Injector.factory(() => EditTemplate(inject()));
  Injector.factory(() => SaveTemplate(inject()));
  // A casca cria um só e o reparte (BlocProvider na raiz da casca).
  Injector.factory(
    () => TemplateCubit(
      open: inject(),
      watch: inject(),
      edit: inject(),
      save: inject(),
    ),
  );
  // Os usecases do canvas sobre o template, e não sobre a bancada: os cinco
  // repartem um repositório, que guarda o lugar de verdade de cada nó.
  Injector.factoryParam<TemplateCanvasCubit, String>((draft) {
    final canvas = TemplateCanvasRepository(inject(), inject());
    return TemplateCanvasCubit(
      workbenchId: draft,
      watch: WatchCanvas(canvas),
      saveFrames: SaveFrames(canvas),
      links: EditLinks(canvas),
      removeNode: RemoveNode(canvas),
      setFocus: SetUiFocus(canvas),
    );
  });
}
