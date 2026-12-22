import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

part 'panel_reveal_state.dart';

/// Os cabeçalhos dos painéis de uma bancada à vista (decisão 102): aparecem
/// com o ponteiro no cabeçalho da janela (na janela dividida, na barra da
/// divisão) e ficam enquanto ele estiver ali ou sobre eles. Entre a barra e
/// os cabeçalhos há um instante sem nenhum dos dois; a saída espera [grace]
/// para eles não piscarem nessa passagem. Só da tela.
class PanelRevealCubit extends Cubit<PanelRevealState> {
  PanelRevealCubit() : super(const PanelsHidden());

  static const grace = Duration(milliseconds: 150);

  bool _bar = false;
  bool _headers = false;
  Timer? _hide;

  void enterBar(String benchId) {
    _bar = true;
    _show(benchId);
  }

  void leaveBar() {
    _bar = false;
    _later();
  }

  void enterHeaders(String benchId) {
    _headers = true;
    _show(benchId);
  }

  void leaveHeaders() {
    _headers = false;
    _later();
  }

  /// Um arrasto começou: os cabeçalhos saem do caminho na hora.
  void hide() {
    _hide?.cancel();
    _bar = _headers = false;
    if (state is! PanelsHidden) emit(const PanelsHidden());
  }

  void _show(String benchId) {
    _hide?.cancel();
    final s = state;
    if (s is PanelsRevealed && s.benchId == benchId) return;
    emit(PanelsRevealed(benchId));
  }

  void _later() {
    _hide?.cancel();
    _hide = Timer(grace, () {
      if (!_bar && !_headers && !isClosed) hide();
    });
  }

  @override
  Future<void> close() {
    _hide?.cancel();
    return super.close();
  }
}
