import '../../../../core/domain/entities/organization.dart';
import 'duo.dart';
import 'duo_job.dart';

/// Os Duos e a organização, para a tela dizer o nome do projeto e da bancada
/// de cada tarefa.
class DuoBoard {
  const DuoBoard({
    this.duos = const [],
    this.organization = const Organization(),
  });

  final List<Duo> duos;
  final Organization organization;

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

  OrgBench? benchOf(DuoJob job) => switch (job.workbench) {
    final id? => organization.bench(id),
    null => null,
  };

  String projectName(String id) => organization.project(id)?.name ?? '';
}
