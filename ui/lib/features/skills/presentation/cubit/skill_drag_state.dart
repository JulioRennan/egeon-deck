part of 'skill_drag_cubit.dart';

sealed class SkillDragState {
  const SkillDragState();
}

final class SkillDragIdle extends SkillDragState {
  const SkillDragIdle();
}

/// [name] saiu do painel da bancada [workbenchId]: só ela mostra onde soltar
/// (na janela dividida, a outra divisão fica quieta).
final class SkillDragging extends SkillDragState {
  const SkillDragging(this.name, {required this.workbenchId});

  final String name;
  final String workbenchId;

  /// A skill no ar é desta bancada.
  bool from(String bench) => workbenchId == bench;
}
