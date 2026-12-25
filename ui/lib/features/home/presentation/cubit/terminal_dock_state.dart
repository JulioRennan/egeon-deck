part of 'terminal_dock_cubit.dart';

/// O painel do terminal embaixo do chat e dos arquivos. [terminals] são as
/// abas: os terminais comuns da bancada, na ordem do core, e os agentes que
/// alguém abriu aqui. [closedAgents] são os que ainda podem ganhar uma.
/// [height] é a altura pedida (quem mostra a limita ao espaço que há).
sealed class TerminalDockState {
  const TerminalDockState({
    required this.terminals,
    required this.closedAgents,
    required this.height,
  });

  final List<CanvasCard> terminals;
  final List<CanvasCard> closedAgents;
  final double height;

  /// O mesmo painel só com os terminais comuns: escolhido um agente, mostra o
  /// primeiro deles.
  TerminalDockState get shells {
    final only = [
      for (final t in terminals)
        if (t.kind == NodeKind.shell) t,
    ];
    CanvasCard shell(CanvasCard chosen) =>
        chosen.kind == NodeKind.shell ? chosen : only.first;
    return switch (this) {
      TerminalDockClosed() => TerminalDockClosed(
        terminals: only,
        closedAgents: const [],
        height: height,
      ),
      TerminalDockMaximized(:final terminal) when only.isNotEmpty =>
        TerminalDockMaximized(
          terminal: shell(terminal),
          terminals: only,
          closedAgents: const [],
          height: height,
        ),
      TerminalDockShowing(:final terminal) when only.isNotEmpty =>
        TerminalDockShowing(
          terminal: shell(terminal),
          terminals: only,
          closedAgents: const [],
          height: height,
        ),
      TerminalDockShowing() || TerminalDockEmpty() => TerminalDockEmpty(
        terminals: only,
        closedAgents: const [],
        height: height,
      ),
    };
  }
}

final class TerminalDockClosed extends TerminalDockState {
  const TerminalDockClosed({
    required super.terminals,
    required super.closedAgents,
    required super.height,
  });
}

/// Aberto sem nenhum terminal para mostrar.
final class TerminalDockEmpty extends TerminalDockState {
  const TerminalDockEmpty({
    required super.terminals,
    required super.closedAgents,
    required super.height,
  });
}

/// Aberto, mostrando [terminal].
final class TerminalDockShowing extends TerminalDockState {
  const TerminalDockShowing({
    required this.terminal,
    required super.terminals,
    required super.closedAgents,
    required super.height,
  });

  final CanvasCard terminal;

  /// A tela que se assina: a do `screen` do nó ou, sem ele, o próprio id.
  String get screen => terminal.screen ?? terminal.id;
}

/// O terminal ocupando a área toda, por cima do que está em cima dele.
final class TerminalDockMaximized extends TerminalDockShowing {
  const TerminalDockMaximized({
    required super.terminal,
    required super.terminals,
    required super.closedAgents,
    required super.height,
  });
}
