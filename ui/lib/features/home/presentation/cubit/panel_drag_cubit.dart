import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/entities/bench_panels.dart';

part 'panel_drag_state.dart';

/// Um painel sendo arrastado (decisão 102): o ícone do cabeçalho da janela,
/// que cai numa borda da bancada, ou o cabeçalho do próprio painel, que cai
/// sobre outro painel e troca os dois. Enquanto dura, a bancada mostra onde
/// ele pode cair. Só da tela.
class PanelDragCubit extends Cubit<PanelDragState> {
  PanelDragCubit() : super(const PanelDragIdle());

  void start(String benchId, PanelKind panel) =>
      emit(PanelDragging(benchId: benchId, panel: panel));

  void startSwap(String benchId, PanelKind panel) =>
      emit(PanelSwapping(benchId: benchId, panel: panel));

  /// O ponteiro sobre uma das posições marcadas; nulo, fora delas.
  void hover(int? slot) {
    final s = state;
    if (s is PanelDragging && s.slot != slot) {
      emit(PanelDragging(benchId: s.benchId, panel: s.panel, slot: slot));
    }
  }

  /// O ponteiro sobre o painel com que a troca seria feita; nulo, fora.
  void hoverPanel(PanelKind? target) {
    final s = state;
    if (s is PanelSwapping && s.target != target) {
      emit(PanelSwapping(benchId: s.benchId, panel: s.panel, target: target));
    }
  }

  /// Soltou, Esc ou largou fora: as posições somem.
  void end() {
    if (state is! PanelDragIdle) emit(const PanelDragIdle());
  }
}
