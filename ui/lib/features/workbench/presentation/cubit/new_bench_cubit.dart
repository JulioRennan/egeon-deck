import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:egeon_client/features/workbench/domain/entities/new_bench.dart';
import 'package:egeon_client/features/workbench/domain/entities/project_choice.dart';
import 'package:egeon_client/features/workbench/domain/errors/workbench_error.dart';
import 'package:egeon_client/features/workbench/domain/usecase/bench_creation.dart';

part 'new_bench_state.dart';

/// Dono da janela "Nova bancada": em que passo está, o que o core leu do
/// projeto e como a criação foi. A branch escrita é do [NewBenchBranchCubit].
class NewBenchCubit extends Cubit<NewBenchState> {
  /// Com [project], abre já no passo dele.
  NewBenchCubit(this._actions, {String? project})
    : super(const NewBenchChoosing(groups: [])) {
    unawaited(_open(project));
  }

  final NewBenchActions _actions;

  Future<void> _open(String? id) async {
    final groups = await _actions.groups();
    if (isClosed) return;
    emit(NewBenchChoosing(groups: groups));
    for (final group in groups) {
      for (final project in group.projects) {
        if (project.id == id && project.exists) return choose(project);
      }
    }
  }

  /// O projeto do passo 1: segue para o passo 2 e lê os repositórios dele.
  Future<void> choose(ProjectChoice project) async {
    final reading = NewBenchReading(groups: state.groups, project: project);
    emit(reading);
    final templates = _templates();
    try {
      final info = await _actions.info(project.id);
      final list = await templates;
      if (isClosed || state != reading) return;
      emit(
        NewBenchFilling(
          groups: reading.groups,
          project: project,
          info: info,
          templates: list,
        ),
      );
    } on WorkbenchError catch (error) {
      if (isClosed || state != reading) return;
      emit(
        NewBenchUnread(groups: reading.groups, project: project, error: error),
      );
    }
  }

  /// O template é opcional: sem a lista, a bancada ainda nasce vazia.
  Future<List<BenchTemplate>> _templates() async {
    try {
      return await _actions.templates();
    } on WorkbenchError {
      return const [];
    }
  }

  /// "Trocar" e "Voltar": o passo 1, com o projeto de antes marcado.
  void back() {
    if (state case NewBenchSetup(:final groups, :final project)) {
      emit(NewBenchChoosing(groups: groups, selected: project));
    }
  }

  /// Cria na pasta do projeto; [branch] cria numa worktree nova.
  Future<void> create({
    String? branch,
    String? base,
    String? name,
    String? template,
  }) async {
    final ready = state;
    if (ready is! NewBenchReady || ready is NewBenchCreating) return;
    emit(NewBenchCreating.from(ready));
    try {
      await (branch == null
          ? _actions.inFolder(ready.project, name: name, template: template)
          : _actions.inWorktree(
              NewBenchRequest(
                project: ready.project.id,
                branch: branch,
                base: base,
                name: name,
                template: template,
              ),
            ));
      if (!isClosed) emit(NewBenchDone(groups: ready.groups));
    } on WorkbenchError catch (error) {
      if (!isClosed) emit(NewBenchFailed.from(ready, error));
    }
  }
}
