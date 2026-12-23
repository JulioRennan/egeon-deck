part of 'terminal_dock_cubit.dart';

/// O painel do terminal embaixo do chat e dos arquivos. [terminals] são os
/// terminais da bancada, na ordem do core; [height] é a altura pedida (quem
/// mostra a limita ao espaço que há).
sealed class TerminalDockState {
  const TerminalDockState({required this.terminals, required this.height});

  final List<CanvasCard> terminals;
  final double height;
}

final class TerminalDockClosed extends TerminalDockState {
  const TerminalDockClosed({required super.terminals, required super.height});
}

/// Aberto numa bancada sem terminal.
final class TerminalDockEmpty extends TerminalDockState {
  const TerminalDockEmpty({required super.terminals, required super.height});
}

/// Aberto, mostrando [terminal].
final class TerminalDockShowing extends TerminalDockState {
  const TerminalDockShowing({
    required this.terminal,
    required super.terminals,
    required super.height,
  });

  final CanvasCard terminal;

  /// A tela que se assina: a do `screen` do nó ou, sem ele, o próprio id.
  String get screen => terminal.screen ?? terminal.id;
}
