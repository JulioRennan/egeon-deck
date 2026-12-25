import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/entities/workbench_node.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../canvas/domain/entities/canvas_card.dart';
import '../../../canvas/domain/repository/canvas_repository.dart';
import '../../../canvas/domain/usecase/watch_canvas.dart';
import '../../../canvas/presentation/cubit/canvas_memory.dart';
import '../../../node/agent/domain/errors/agent_error.dart';
import '../../../node/agent/domain/usecase/open_shell.dart';
import 'terminal_dock_memory.dart';

part 'terminal_dock_state.dart';

/// O painel do terminal de uma bancada no chat e nos arquivos (decisão 94).
/// Os terminais vêm dos nós do canvas, que o core manda inteiros a cada
/// mudança; o resto (aberto, altura, escolhido) é estado de tela e fica na
/// [TerminalDockMemory].
class TerminalDockCubit extends Cubit<TerminalDockState> {
  TerminalDockCubit({
    required this.workbenchId,
    required WatchCanvas watch,
    required this._memory,
    required this._canvas,
    required this._openShell,
  }) : super(const TerminalDockClosed(terminals: [], height: defaultHeight)) {
    final kept = _memory.view(workbenchId);
    _open = kept?.open ?? false;
    _height = kept?.height ?? defaultHeight;
    _selected = kept?.selected;
    _subscription = watch(workbenchId).listen(_onCanvas);
    _emit();
  }

  final String workbenchId;
  final TerminalDockMemory _memory;
  final CanvasMemory _canvas;
  final OpenShell _openShell;
  StreamSubscription<CanvasSnapshot>? _subscription;
  final _focus = StreamController<void>.broadcast();

  var _terminals = const <CanvasCard>[];
  var _open = false;
  var _height = defaultHeight;
  String? _selected;

  static const defaultHeight = EgeonEditorSize.panel;
  static const minHeight = EgeonEditorSize.panelMin;

  /// O usuário pediu o painel (o atalho, o botão, uma aba dele): o teclado vai
  /// ao terminal. Seguir a conversa não pede: o teclado fica no composer.
  Stream<void> get focusRequests => _focus.stream;

  void _onCanvas(CanvasSnapshot snapshot) {
    _terminals = [
      for (final card in snapshot.cards)
        if ((card.kind == NodeKind.shell || card.kind == NodeKind.agent) &&
            !card.isAcp)
          card,
    ];
    _emit();
  }

  void toggle() {
    _open = !_open;
    _emit();
    if (_open) _focus.add(null);
  }

  /// O × do painel.
  void hide() {
    if (!_open) return;
    _open = false;
    _emit();
  }

  /// Uma aba do painel: a escolha fica para a próxima vez.
  void pick(String nodeId) {
    _selected = nodeId;
    _emit();
    _focus.add(null);
  }

  /// O "+" do painel: um terminal comum novo, que já fica à vista e com o
  /// teclado. O nó chega pelo canvas; até lá fica o que estava.
  Future<void> add() async {
    try {
      final id = await _openShell(workbenchId);
      if (!isClosed) pick(id);
    } on AgentError catch (error) {
      if (!_failures.isClosed) _failures.add(error);
    }
  }

  final _failures = StreamController<AgentError>.broadcast();

  /// O core recusou o terminal novo.
  Stream<AgentError> get failures => _failures.stream;

  /// O chat mostra o terminal do agente da conversa aberta.
  void follow(String nodeId) {
    if (_selected == nodeId) return;
    _selected = nodeId;
    _emit();
  }

  /// Os arquivos mostram o do último nó com o foco no canvas.
  void followCanvasFocus() {
    final focused = _canvas.focused(workbenchId);
    if (focused != null) follow(focused);
  }

  void resize(double height) {
    _height = math.max(height, minHeight);
    _emit();
  }

  void _emit() {
    _memory.keep(workbenchId, (
      open: _open,
      height: _height,
      selected: _selected,
    ));
    final terminals = _terminals;
    if (!_open) {
      emit(TerminalDockClosed(terminals: terminals, height: _height));
      return;
    }
    if (terminals.isEmpty) {
      emit(TerminalDockEmpty(terminals: terminals, height: _height));
      return;
    }
    // O escolhido pode ter saído da bancada (ou ser um nó sem terminal): cai
    // no último com foco no canvas e, sem ele, no primeiro.
    CanvasCard? find(String? id) {
      for (final card in terminals) {
        if (card.id == id) return card;
      }
      return null;
    }

    final terminal =
        find(_selected) ??
        find(_canvas.focused(workbenchId)) ??
        terminals.first;
    emit(
      TerminalDockShowing(
        terminal: terminal,
        terminals: terminals,
        height: _height,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _failures.close();
    await _focus.close();
    return super.close();
  }
}
