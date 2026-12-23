import 'package:flutter_bloc/flutter_bloc.dart';

part 'skills_panel_state.dart';

/// O painel de skills sobre o canvas: fechado, numa das abas ou no detalhe de
/// uma skill. Um só para a casca: o botão da barra, o painel, o chip do card
/// e o destaque dos cards leem o mesmo.
class SkillsPanelCubit extends Cubit<SkillsPanelState> {
  SkillsPanelCubit() : super(const SkillsPanelClosed());

  /// O botão do trilho: abre em "Nesta bancada", ou fecha o que estiver
  /// aberto.
  void toggle() => emit(
    state is SkillsPanelClosed
        ? const SkillsPanelBench()
        : const SkillsPanelClosed(),
  );

  void showLibrary() => emit(const SkillsPanelLibrary());

  void showBench() => emit(const SkillsPanelBench());

  void showDetail(String name) => emit(SkillsPanelDetail(name));

  void hide() => emit(const SkillsPanelClosed());
}
