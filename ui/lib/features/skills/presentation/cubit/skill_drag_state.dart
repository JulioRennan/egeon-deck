part of 'skill_drag_cubit.dart';

sealed class SkillDragState {
  const SkillDragState();
}

final class SkillDragIdle extends SkillDragState {
  const SkillDragIdle();
}

final class SkillDragging extends SkillDragState {
  const SkillDragging(this.name);

  final String name;
}
