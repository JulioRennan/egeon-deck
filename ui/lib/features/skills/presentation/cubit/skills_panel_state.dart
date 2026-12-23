part of 'skills_panel_cubit.dart';

sealed class SkillsPanelState {
  const SkillsPanelState();
}

final class SkillsPanelClosed extends SkillsPanelState {
  const SkillsPanelClosed();
}

/// A aba "Biblioteca".
final class SkillsPanelLibrary extends SkillsPanelState {
  const SkillsPanelLibrary();
}

/// A aba "Nesta bancada".
final class SkillsPanelBench extends SkillsPanelState {
  const SkillsPanelBench();
}

/// Uma skill aberta a partir de "Nesta bancada": os cards que a vinculam
/// ficam em destaque no canvas.
final class SkillsPanelDetail extends SkillsPanelState {
  const SkillsPanelDetail(this.name);

  final String name;
}
