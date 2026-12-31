import '../../../../core/domain/entities/organization.dart';
import 'duo.dart';
import 'duo_drawing.dart';
import 'duo_job.dart';

/// Os Duos e a organização, para a tela dizer o nome do projeto e da bancada
/// de cada tarefa.
class DuoBoard {
  const DuoBoard({
    this.duos = const [],
    this.organization = const Organization(),
    this.drawings = const [],
  });

  final List<Duo> duos;
  final Organization organization;
  final List<DuoDrawing> drawings;

  Duo? duo(String? id) {
    for (final duo in duos) {
      if (duo.id == id) return duo;
    }
    return null;
  }

  /// As bancadas em que os Duos trabalham agora: elas moram na seção deles, não
  /// em "Suas bancadas".
  Set<String> get benches => {
    for (final duo in duos)
      for (final job in duo.jobs)
        if (!job.state.isOver) ?job.workbench,
  };

  /// As que um Duo toca de verdade: quem responde aos terminais delas é ele, e
  /// um pedido parado ali não é para você. A que leva a tarefa ao servidor pode
  /// pedir a sua permissão, e a que está com você ou travou é sua.
  Set<String> get quietBenches => {
    for (final duo in duos)
      for (final job in duo.jobs)
        if (switch (job.state) {
          DuoJobState.landing => false,
          DuoJobState.asking || DuoJobState.ready => true,
          _ => job.state.isRunning,
        })
          ?job.workbench,
  };

  /// O Duo e a tarefa de uma bancada; nulos, ela é só sua.
  (Duo, DuoJob)? ofBench(String? workbench) {
    if (workbench == null) return null;
    for (final duo in duos) {
      for (final job in duo.jobs) {
        if (job.workbench == workbench && !job.state.isOver) return (duo, job);
      }
    }
    return null;
  }

  /// Nulo, a bancada é de um projeto que nenhum Duo alcança.
  DuoDrawing? drawing(String? workbench) {
    for (final drawing in drawings) {
      if (drawing.workbench == workbench) return drawing;
    }
    return null;
  }

  /// O Duo que cuida do projeto: cada um tem um só.
  Duo? keeperOf(String project) {
    for (final duo in duos) {
      if (duo.profile.projects.contains(project)) return duo;
    }
    return null;
  }

  OrgBench? benchOf(DuoJob job) => switch (job.workbench) {
    final id? => organization.bench(id),
    null => null,
  };

  /// O nome do projeto de uma bancada.
  String projectOf(String workbench) {
    for (final workspace in organization.workspaces) {
      for (final project in workspace.projects) {
        if (project.benches.contains(workbench)) return project.name;
      }
    }
    return '';
  }

  /// Os projetos que já têm outro Duo, com o nome dele: [duo] não os pega.
  Map<String, String> takenFrom(String? duo) => {
    for (final other in duos)
      if (other.id != duo)
        for (final project in other.profile.projects) project: other.name,
  };

  String projectName(String id) => organization.project(id)?.name ?? '';
}
