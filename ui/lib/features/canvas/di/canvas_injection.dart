import '../../../core/adapters/injector.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_probe.dart';
import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import 'package:egeon_client/features/canvas/domain/repository/socket_canvas_repository.dart';
import 'package:egeon_client/features/canvas/domain/usecase/add_template.dart';
import 'package:egeon_client/features/canvas/domain/usecase/edit_links.dart';
import 'package:egeon_client/features/canvas/domain/usecase/open_in_editor.dart';
import 'package:egeon_client/features/canvas/domain/usecase/open_node_folder.dart';
import 'package:egeon_client/features/canvas/domain/usecase/place_node.dart';
import 'package:egeon_client/features/canvas/domain/usecase/remove_node.dart';
import 'package:egeon_client/features/canvas/domain/usecase/save_frames.dart';
import 'package:egeon_client/features/canvas/domain/usecase/set_ui_focus.dart';
import 'package:egeon_client/features/canvas/domain/usecase/watch_canvas.dart';
import '../presentation/cubit/canvas_arrivals_cubit.dart';
import '../presentation/cubit/canvas_commands.dart';
import '../presentation/cubit/canvas_cubit.dart';
import '../presentation/cubit/canvas_memory.dart';
import '../presentation/cubit/canvas_motion_cubit.dart';
import '../presentation/cubit/canvas_tool_cubit.dart';
import '../presentation/cubit/node_status_cubit.dart';

/// Único: o [SocketCanvasRepository] guarda os frames que o core tem para só
/// mandar o que mudou — o `watch` de um cubit e o `saveFrames` precisam ver o
/// mesmo cache.
void registerCanvasRepositories() {
  Injector.lazySingleton<CanvasRepository>(
    () => SocketCanvasRepository(inject()),
  );
}

/// Únicos: os registros que a casca reparte com o canvas na tela — onde ele se
/// registra para `/geometry` e `/shot`, e as ferramentas e o zoom do menu.
void registerCanvasDomain() {
  Injector.lazySingleton(CanvasProbeRegistry.new);
  Injector.lazySingleton(CanvasCommands.new);
  // Única: a vista e a ferramenta de cada bancada sobrevivem à troca de aba.
  Injector.lazySingleton(CanvasMemory.new);

  Injector.factory(() => WatchCanvas(inject()));
  Injector.factory(() => SaveFrames(inject()));
  Injector.factory(() => PlaceNode(inject()));
  Injector.factory(() => AddTemplate(inject()));
  Injector.factory(() => EditLinks(inject()));
  Injector.factory(() => RemoveNode(inject()));
  Injector.factory(() => OpenNodeFolder(inject()));
  Injector.factory(() => OpenInEditor(inject()));
  Injector.factory(() => SetUiFocus(inject()));
  Injector.factoryParam<CanvasCubit, String>(
    (workbenchId) => CanvasCubit(
      workbenchId: workbenchId,
      watch: inject(),
      saveFrames: inject(),
      links: inject(),
      removeNode: inject(),
      setFocus: inject(),
      memory: inject(),
    ),
  );
  Injector.factoryParam<CanvasToolCubit, String>(
    (workbenchId) => CanvasToolCubit(
      workbenchId: workbenchId,
      placeNode: inject(),
      addTemplate: inject(),
      memory: inject(),
    ),
  );
  Injector.factoryParam<NodeStatusCubit, ({String workbenchId, String nodeId})>(
    (id) => NodeStatusCubit(
      workbenchId: id.workbenchId,
      nodeId: id.nodeId,
      watch: inject(),
    ),
  );
  Injector.factory(CanvasArrivalsCubit.new);
  // O movimento segue o canvas da mesma bancada: o stream é dele.
  Injector.factoryParam<CanvasMotionCubit, Stream<bool>>(CanvasMotionCubit.new);
}
