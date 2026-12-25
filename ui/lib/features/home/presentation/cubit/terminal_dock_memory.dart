/// O painel do terminal de uma bancada: aberto ou não, a altura, o terminal
/// escolhido e os agentes que ganharam aba.
typedef TerminalDockView = ({
  bool open,
  double height,
  String? selected,
  Set<String> agents,
});

/// O painel de cada bancada enquanto o app vive (decisão 94). O cubit nasce e
/// morre com a aba; ao voltar a ela, o painel está como ficou. Não vai ao core:
/// é estado de tela.
class TerminalDockMemory {
  final _views = <String, TerminalDockView>{};

  TerminalDockView? view(String workbenchId) => _views[workbenchId];

  void keep(String workbenchId, TerminalDockView view) =>
      _views[workbenchId] = view;
}
