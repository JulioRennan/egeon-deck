import 'package:flutter_bloc/flutter_bloc.dart';

part 'skills_panel_state.dart';

/// O painel de skills sobre o canvas: fechado, na biblioteca ou no detalhe de uma
/// skill. Um só para a casca: o botão da barra, o painel, o chip do card
/// e o destaque dos cards leem o mesmo.
class SkillsPanelCubit extends Cubit<SkillsPanelState> {
  SkillsPanelCubit() : super(const SkillsPanelClosed());

  /// O botão do trilho: abre na biblioteca, ou fecha o que estiver aberto.
  void toggle() => emit(
    state is SkillsPanelClosed
        ? const SkillsPanelLibrary()
        : const SkillsPanelClosed(),
  );

  void showLibrary() => emit(const SkillsPanelLibrary());

  void showDetail(String name) => emit(SkillsPanelDetail(name));

  void hide() => emit(const SkillsPanelClosed());
}
