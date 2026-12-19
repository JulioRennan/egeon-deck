import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/entities/bench_panels.dart';

part 'panel_drag_state.dart';

/// O ícone de um painel sendo arrastado do cabeçalho para a bancada (decisão
/// 102): enquanto dura, a bancada mostra onde ele pode cair. Só da tela.
class PanelDragCubit extends Cubit<PanelDragState> {
  PanelDragCubit() : super(const PanelDragIdle());

  void start(String benchId, PanelKind panel) =>
      emit(PanelDragging(benchId: benchId, panel: panel));

  /// O ponteiro sobre uma das posições marcadas; nulo, fora delas.
  void hover(int? slot) {
    final s = state;
    if (s is PanelDragging && s.slot != slot) {
      emit(PanelDragging(benchId: s.benchId, panel: s.panel, slot: slot));
    }
  }

  /// Soltou, Esc ou largou fora: as posições somem.
  void end() {
    if (state is! PanelDragIdle) emit(const PanelDragIdle());
  }
}
