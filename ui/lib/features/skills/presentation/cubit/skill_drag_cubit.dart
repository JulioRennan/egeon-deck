import 'package:flutter_bloc/flutter_bloc.dart';

part 'skill_drag_state.dart';

/// Uma skill a caminho de um card ou do canvas: enquanto ela anda, os cards de
/// agente mostram onde dá para soltar, o shell apaga e o canvas mostra a faixa
/// da bancada. Um só para a casca, como o [SkillsPanelCubit] — o painel e o
/// canvas leem o mesmo.
class SkillDragCubit extends Cubit<SkillDragState> {
  SkillDragCubit() : super(const SkillDragIdle());

  void start(String name, {required String workbenchId}) =>
      emit(SkillDragging(name, workbenchId: workbenchId));

  void end() => emit(const SkillDragIdle());
}
