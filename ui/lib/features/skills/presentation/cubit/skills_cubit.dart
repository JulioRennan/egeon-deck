import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/node_skills.dart';
import '../../domain/entities/skills_board.dart';
import '../../domain/errors/skills_error.dart';
import '../../domain/usecase/edit_skill_links.dart';
import '../../domain/usecase/watch_skills.dart';

part 'skills_state.dart';

/// O quadro de skills de uma bancada: dono da assinatura de `skills/<bancada>`
/// e dos comandos de vínculo. O core manda o quadro inteiro depois de cada
/// comando; a recusa sai por [failures], para a tela avisar.
class SkillsCubit extends Cubit<SkillsState> {
  SkillsCubit({
    required this.workbenchId,
    required WatchSkills watch,
    required this._links,
  }) : super(const SkillsWaiting()) {
    _subscription = watch(workbenchId)
        .listen((board) => emit(SkillsShown(board)));
  }

  final String workbenchId;
  final EditSkillLinks _links;
  final _failures = StreamController<SkillsError>.broadcast();
  StreamSubscription<SkillsBoard>? _subscription;

  /// Cada comando recusado, uma vez.
  Stream<SkillsError> get failures => _failures.stream;

  /// `true` quando o core aceitou: a tela oferece o desfazer.
  Future<bool> link(String name, {String? node}) =>
      _run(() => _links.link(name, node: node));

  Future<bool> unlink(String name, {String? node}) =>
      _run(() => _links.unlink(name, node: node));

  Future<bool> toggle(String name, {required bool on, String? node}) =>
      _run(() => _links.toggle(name, on: on, node: node));

  /// "Tirar desta bancada": da bancada e de cada agente que a vincula.
  Future<bool> unlinkEverywhere(String name) {
    final board = state.board;
    final nodes = <String>[
      for (final n in board?.nodes ?? const <NodeSkills>[])
        if (n.links.linked.contains(name)) n.node,
    ];
    return _run(() => _links.unlinkEverywhere(name, nodes));
  }

  Future<bool> _run(Future<void> Function() command) async {
    try {
      await command();
      return true;
    } on SkillsError catch (error) {
      if (!_failures.isClosed) _failures.add(error);
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _failures.close();
    return super.close();
  }
}
