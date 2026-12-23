import '../../../core/adapters/injector.dart';
import '../domain/repository/skills_repository.dart';
import '../domain/repository/socket_skills_repository.dart';
import '../domain/usecase/edit_skill_links.dart';
import '../domain/usecase/skill_library.dart';
import '../domain/usecase/watch_skills.dart';
import '../presentation/cubit/skill_document_cubit.dart';
import '../presentation/cubit/skill_drag_cubit.dart';
import '../presentation/cubit/skills_cubit.dart';
import '../presentation/cubit/skills_panel_cubit.dart';

void registerSkillsRepositories() {
  Injector.factory<SkillsRepository>(() => SocketSkillsRepository(inject()));
}

void registerSkillsDomain() {
  Injector.factory(() => WatchSkills(inject()));
  Injector.factory(() => SkillLibrary(inject()));
  Injector.factoryParam<EditSkillLinks, String>(
    (workbenchId) => EditSkillLinks(inject(), workbenchId),
  );
  Injector.factoryParam<SkillsCubit, String>(
    (workbenchId) => SkillsCubit(
      workbenchId: workbenchId,
      watch: inject(),
      links: inject(workbenchId),
      library: inject(),
    ),
  );
  // A casca cria um só e o reparte (BlocProvider na raiz da casca).
  Injector.factory(SkillsPanelCubit.new);
  Injector.factory(SkillDragCubit.new);
  Injector.factoryParam<SkillDocumentCubit, String?>(
    (name) => SkillDocumentCubit(name: name, library: inject()),
  );
}
