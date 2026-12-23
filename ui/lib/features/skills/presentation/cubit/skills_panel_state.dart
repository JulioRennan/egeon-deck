part of 'skills_panel_cubit.dart';

sealed class SkillsPanelState {
  const SkillsPanelState();
}

final class SkillsPanelClosed extends SkillsPanelState {
  const SkillsPanelClosed();
}

/// A biblioteca, com a porta para as skills da bancada.
final class SkillsPanelLibrary extends SkillsPanelState {
  const SkillsPanelLibrary();
}

/// Uma skill aberta a partir do card ou do chat: os cards em que ela vale
/// ficam em destaque no canvas.
final class SkillsPanelDetail extends SkillsPanelState {
  const SkillsPanelDetail(this.name);

  final String name;
}
