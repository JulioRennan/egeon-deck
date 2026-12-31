import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/entities/workbench_node.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../canvas/domain/entities/canvas_card.dart';

import 'package:egeon_client/features/canvas/domain/entities/canvas_tool.dart';
import 'package:egeon_client/features/canvas/domain/errors/canvas_error.dart';
import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import 'package:egeon_client/features/canvas/domain/usecase/place_node.dart';
import 'package:egeon_client/features/canvas/domain/usecase/watch_canvas.dart';

import '../../../canvas/presentation/cubit/canvas_memory.dart';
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
    required this._place,
    required this._memory,
    required this._canvas,
  }) : super(
         const TerminalDockClosed(
           terminals: [],
           closedAgents: [],
           height: defaultHeight,
         ),
       ) {
    final kept = _memory.view(workbenchId);
    _open = kept?.open ?? false;
    _height = kept?.height ?? defaultHeight;
    _selected = kept?.selected;
    _agents = {...?kept?.agents};
    _subscription = watch(workbenchId).listen(_onCanvas);
    _emit();
  }

  final String workbenchId;
  final PlaceNode _place;
  final TerminalDockMemory _memory;
  final CanvasMemory _canvas;
  StreamSubscription<CanvasSnapshot>? _subscription;
  final _focus = StreamController<void>.broadcast();
  final _failures = StreamController<CanvasError>.broadcast();

  static const _newSize = Size(720, 460);
  static const _gap = 40.0;

  var _cards = const <CanvasCard>[];

  /// O retângulo que envolve os cards do canvas.
  var _bounds = Rect.zero;
  var _agents = <String>{};
  var _maximized = false;
  var _creating = false;
  var _open = false;
  var _height = defaultHeight;
  String? _selected;

  static const defaultHeight = EgeonEditorSize.panel;
  static const minHeight = EgeonEditorSize.panelMin;

  /// O usuário pediu o painel (o atalho, a faixa, uma aba dela): o teclado vai
  /// ao terminal.
  Stream<void> get focusRequests => _focus.stream;

  /// O terminal novo que o core recusou.
  Stream<CanvasError> get failures => _failures.stream;

  void _onCanvas(CanvasSnapshot snapshot) {
    final known = {for (final card in _cards) card.id};
    _bounds = snapshot.cards.isEmpty
        ? Rect.zero
        : snapshot.cards
              .map((card) => card.frame)
              .reduce((a, b) => a.expandToInclude(b));
    _cards = [
      for (final card in snapshot.cards)
        if ((card.kind == NodeKind.shell || card.kind == NodeKind.agent) &&
            !card.isAcp)
          card,
    ];
    if (_creating) {
      final created = _cards
          .where((c) => c.kind == NodeKind.shell && !known.contains(c.id))
          .firstOrNull;
      if (created != null) {
        _creating = false;
        _open = true;
        _selected = created.id;
        _focus.add(null);
      }
    }
    _emit();
  }

  void toggle() {
    _open = !_open;
    _maximized = false;
    _emit();
    if (_open) _focus.add(null);
  }

  /// O × do painel.
  void hide() {
    if (!_open) return;
    _open = false;
    _maximized = false;
    _emit();
  }

  /// Uma aba: abre o painel nela, e a escolha fica para a próxima vez.
  void pick(String nodeId) {
    _open = true;
    _selected = nodeId;
    _emit();
    _focus.add(null);
  }

  /// O terminal de um agente ganha uma aba, e o painel abre nela.
  void openAgent(String nodeId) {
    _agents.add(nodeId);
    pick(nodeId);
  }

  /// Tira a aba de um agente: o terminal dele segue rodando.
  void closeAgent(String nodeId) {
    if (_agents.remove(nodeId)) _emit();
  }

  /// O "+": um terminal comum na bancada, à direita do que já há no canvas.
  Future<void> create() async {
    if (_creating) return;
    _creating = true;
    try {
      await _place(
        workbenchId,
        CanvasTool.shell,
        Offset(_bounds.right + _gap, _bounds.top) & _newSize,
      );
    } on CanvasError catch (error) {
      _creating = false;
      if (!_failures.isClosed) _failures.add(error);
    }
  }

  /// Ocupa a área toda, ou volta à altura de antes.
  void toggleMaximized() {
    _maximized = !_maximized;
    _emit();
    _focus.add(null);
  }

  /// Volta à altura de antes, se estava ocupando tudo: falar com um agente é
  /// querer ver a conversa.
  void restore() {
    if (!_maximized) return;
    _maximized = false;
    _emit();
  }

  /// Os arquivos mostram o do último nó com o foco no canvas, se ele tem aba.
  void followCanvasFocus() {
    final focused = _canvas.focused(workbenchId);
    if (focused == null || _selected == focused) return;
    if (!state.terminals.any((card) => card.id == focused)) return;
    _selected = focused;
    _emit();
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
      agents: {..._agents},
    ));
    final terminals = [
      for (final card in _cards)
        if (card.kind == NodeKind.shell || _agents.contains(card.id)) card,
    ];
    final closed = [
      for (final card in _cards)
        if (!terminals.contains(card)) card,
    ];
    if (!_open) {
      emit(
        TerminalDockClosed(
          terminals: terminals,
          closedAgents: closed,
          height: _height,
        ),
      );
      return;
    }
    if (terminals.isEmpty) {
      emit(
        TerminalDockEmpty(
          terminals: terminals,
          closedAgents: closed,
          height: _height,
        ),
      );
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
      _maximized
          ? TerminalDockMaximized(
              terminal: terminal,
              terminals: terminals,
              closedAgents: closed,
              height: _height,
            )
          : TerminalDockShowing(
              terminal: terminal,
              terminals: terminals,
              closedAgents: closed,
              height: _height,
            ),
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _focus.close();
    await _failures.close();
    return super.close();
  }
}
