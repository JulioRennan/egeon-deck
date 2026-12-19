import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/entities/bench_panels.dart';
import '../../domain/entities/shell_snapshot.dart';
import '../../domain/errors/home_error.dart';
import '../../domain/usecase/copy_dispatch_targets.dart';
import '../../domain/usecase/resolve_access_lock.dart';
import '../../domain/usecase/edit_panels.dart';
import '../../domain/usecase/show_badge.dart';
import '../../domain/usecase/split_window.dart';
import '../../domain/usecase/watch_shell.dart';

part 'shell_state.dart';

/// Dono da assinatura da casca: abre ao nascer e cancela no `close()`.
class ShellCubit extends Cubit<ShellState> {
  ShellCubit({
    required WatchShell watch,
    required this._panels,
    required this._split,
    required this._access,
    required this._copyTargets,
    required this._showBadge,
  }) : super(const ShellCollapsed()) {
    _subscription = watch().listen((snapshot) {
      // O número do ícone só vai ao Dock quando muda: a árvore chega a cada
      // mudança de qualquer bancada.
      if (snapshot.badge != _badge) {
        _badge = snapshot.badge;
        unawaited(_showBadge(snapshot.badge));
      }
      if (snapshot == state.snapshot) return;
      emit(_withSnapshot(snapshot));
    });
  }

  final EditPanels _panels;
  final SplitWindow _split;
  final ShowBadge _showBadge;
  int _badge = 0;
  final ResolveAccessLock _access;
  final CopyDispatchTargets _copyTargets;
  StreamSubscription<ShellSnapshot>? _subscription;

  /// A gaveta de bancadas está fechada.
  bool get collapsed => state is ShellCollapsed;

  /// O estado novo do core, com a gaveta como estava: escolher outra bancada
  /// por ela não a fecha (o usuário quer seguir navegando). Quem a fecha é o
  /// clique fora, o Esc, o ⌘/ ou o mouse que sai.
  ShellState _withSnapshot(ShellSnapshot snapshot) => switch (state) {
    ShellCollapsed() => ShellCollapsed(snapshot),
    ShellExpanded() => ShellExpanded(snapshot),
    ShellPeeking() => ShellPeeking(snapshot),
  };

  /// ⌘/: abre a gaveta ou, com ela à vista, fecha. Aberta pelo mouse, o
  /// clique a deixa aberta: quem passou o mouse e clicou quer ela ali.
  void toggleCollapsed() {
    if (state is ShellPeeking) {
      emit(ShellExpanded(state.snapshot));
    } else {
      setCollapsed(!collapsed);
    }
  }

  /// O mouse entrou no botão da gaveta: abre enquanto ele estiver por ali.
  void peek() {
    if (state is ShellCollapsed) emit(ShellPeeking(state.snapshot));
  }

  /// O mouse saiu: fecha só a que ele abriu.
  void endPeek() {
    if (state is ShellPeeking) emit(ShellCollapsed(state.snapshot));
  }

  void setCollapsed(bool collapsed) {
    if (collapsed == this.collapsed) return;
    if (collapsed) {
      emit(ShellCollapsed(state.snapshot));
    } else {
      emit(ShellExpanded(state.snapshot));
    }
  }

  /// A divisão da bancada [benchId]; sem ele, a em foco.
  ShellDivision? _division(String? benchId) {
    final snapshot = state.snapshot;
    if (benchId == null) return snapshot.focused;
    for (final d in snapshot.divisions) {
      if (d.bench.id == benchId) return d;
    }
    return null;
  }

  /// O ícone do painel (⌥⌘1/2/3): liga ou desliga; com ⌥, só ele.
  void togglePanel(PanelKind panel, {String? benchId, bool solo = false}) {
    final bench = _division(benchId)?.bench;
    if (bench == null) return;
    _fire(_panels.toggle(bench.id, bench.panels, panel, solo: solo));
  }

  /// O painel fica aberto (abrir um arquivo de fora, por exemplo).
  void showPanel(PanelKind panel, {String? benchId}) {
    final bench = _division(benchId)?.bench;
    if (bench == null || bench.panels.isOpen(panel)) return;
    _fire(_panels.toggle(bench.id, bench.panels, panel));
  }

  void swapPanels(String benchId, PanelKind a, PanelKind b) {
    final bench = _division(benchId)?.bench;
    if (bench == null) return;
    _fire(_panels.swap(bench.id, bench.panels, a, b));
  }

  void placePanel(String benchId, PanelKind panel, int slot) {
    final bench = _division(benchId)?.bench;
    if (bench == null) return;
    _fire(_panels.place(bench.id, bench.panels, panel, slot));
  }

  void resizePanels(String benchId, {double? chat, double? files}) {
    final bench = _division(benchId)?.bench;
    if (bench == null) return;
    _fire(_panels.resize(bench.id, bench.panels, chat: chat, files: files));
  }

  /// ⌥⌘\: mais uma divisão com a próxima bancada aberta.
  void splitOpen([String? benchId]) => _fire(_split.open(benchId));

  void splitClose(String benchId) => _fire(_split.close(benchId));

  /// O tile solto numa divisão: a bancada abre lá.
  void splitPlace(String benchId, int slot) =>
      _fire(_split.place(benchId, slot));

  /// Clicar numa divisão a põe em foco.
  void focus(String benchId) {
    if (state.snapshot.focusId == benchId) return;
    _fire(_split.focus(benchId));
  }

  void openSettings() => _fire(_access.openSettings());

  void askAccessAgain() => _fire(_access.askAgain());

  /// ⇧⌘T: sem core, não há o que copiar e a área de transferência fica.
  void copyTargets() => _fire(_copyTargets());

  /// Gesto é "mande e siga": o que vale é o estado que o core devolve.
  void _fire(Future<void> future) =>
      unawaited(future.catchError((_) {}, test: (error) => error is HomeError));

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
