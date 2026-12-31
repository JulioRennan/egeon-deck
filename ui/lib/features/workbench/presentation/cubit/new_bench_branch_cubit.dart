import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:egeon_client/features/workbench/domain/entities/new_bench.dart';
import 'package:egeon_client/features/workbench/domain/errors/workbench_error.dart';
import 'package:egeon_client/features/workbench/domain/usecase/bench_creation.dart';

part 'new_bench_branch_state.dart';

/// A branch da janela "Nova bancada". Pergunta ao core se ela está livre quando
/// a pessoa para de digitar, e descarta a resposta de uma branch que já não é a
/// escrita.
class NewBenchBranchCubit extends Cubit<NewBenchBranchState> {
  NewBenchBranchCubit(
    this._actions, {
    this.debounce = const Duration(milliseconds: 250),
  }) : super(const NewBranchEmpty());

  final NewBenchActions _actions;
  final Duration debounce;
  var _project = '';
  Timer? _timer;

  /// Um projeto novo, com a branch que o core acabou de dizer que está livre.
  void start(String project, String suggested) {
    _timer?.cancel();
    _project = project;
    emit(NewBranchFree(suggested));
  }

  void setBranch(String text) {
    _timer?.cancel();
    final branch = text.trim();
    if (branch.isEmpty) return emit(const NewBranchEmpty());
    final asking = NewBranchAsking(branch);
    emit(asking);
    _timer = Timer(debounce, () => unawaited(_ask(asking)));
  }

  Future<void> _ask(NewBranchAsking asking) async {
    try {
      final verdict = await _actions.branch(_project, asking.branch);
      if (isClosed || state != asking) return;
      emit(switch (verdict) {
        NewBenchBranch(invalid: true) => NewBranchInvalid(asking.branch),
        NewBenchBranch(:final inUse, :final available) when inUse.isNotEmpty =>
          NewBranchInUse(asking.branch, repos: inUse, available: available),
        NewBenchBranch(:final clash?, :final available) => NewBranchClash(
          clash,
          available: available,
        ),
        NewBenchBranch(:final exists, :final reopens, :final available)
            when exists.isNotEmpty || reopens.isNotEmpty =>
          NewBranchExists(
            asking.branch,
            repos: exists,
            reopens: reopens,
            available: available,
          ),
        _ => NewBranchFree(asking.branch),
      });
    } on WorkbenchError {
      // Sem resposta a janela não pode travar: o core confere de novo ao criar,
      // e lá a recusa aparece.
      if (!isClosed && state == asking) emit(NewBranchFree(asking.branch));
    }
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
