part of 'changes_cubit.dart';

/// De que é o diff aberto.
sealed class ChangesView {
  const ChangesView();

  ChangesRange get range;

  /// Muda com a pasta.
  bool get live => false;
}

final class PendingView extends ChangesView {
  const PendingView();

  @override
  ChangesRange get range => const PendingRange();

  @override
  bool get live => true;
}

final class BranchView extends ChangesView {
  const BranchView({required this.branch, required this.base});

  final String? branch;
  final String base;

  @override
  ChangesRange get range => const BranchRange();
}

final class CommitView extends ChangesView {
  const CommitView(this.commit);

  final CommitEntry commit;

  @override
  ChangesRange get range => CommitRange(commit.sha);
}

/// O turno [index] de [turns] (do mais novo ao mais velho); [upTo], tudo do
/// primeiro turno guardado até ele.
final class TurnView extends ChangesView {
  const TurnView(this.turns, this.index, {this.upTo = false});

  final List<TurnEntry> turns;
  final int index;
  final bool upTo;

  TurnEntry get turn => turns[index];

  @override
  ChangesRange get range => TurnsRange(upTo ? turns.last.id : turn.id, turn.id);

  @override
  bool get live => turn.running;

  /// O vizinho mais novo e o mais velho que mudaram alguma coisa.
  TurnView? get newer => _next(-1);
  TurnView? get older => _next(1);

  TurnView? _next(int step) {
    for (var i = index + step; i >= 0 && i < turns.length; i += step) {
      if (turns[i].files != 0) return TurnView(turns, i, upTo: upTo);
    }
    return null;
  }
}

sealed class ChangesState {
  const ChangesState();
}

final class ChangesClosed extends ChangesState {
  const ChangesClosed();
}

sealed class ChangesOpen extends ChangesState {
  const ChangesOpen(this.view, {this.focus});

  final ChangesView view;
  final String? focus;
}

final class ChangesLoading extends ChangesOpen {
  const ChangesLoading(super.view, {super.focus});
}

final class ChangesShown extends ChangesOpen {
  const ChangesShown(super.view, this.files, {super.focus});

  final List<ChangedPath> files;

  int get added => files.fold(0, (sum, f) => sum + f.added);
  int get removed => files.fold(0, (sum, f) => sum + f.removed);
}

/// O texto é do core.
final class ChangesFailed extends ChangesOpen {
  const ChangesFailed(super.view, this.message);

  final String message;
}
