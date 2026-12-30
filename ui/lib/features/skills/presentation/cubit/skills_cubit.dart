import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:egeon_client/features/skills/domain/entities/node_skills.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_look.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import 'package:egeon_client/features/skills/domain/errors/skills_error.dart';
import 'package:egeon_client/features/skills/domain/usecase/edit_skill_links.dart';
import 'package:egeon_client/features/skills/domain/usecase/skill_library.dart';
import 'package:egeon_client/features/skills/domain/usecase/watch_skills.dart';

part 'skills_state.dart';

/// O quadro de skills de uma bancada: dono da assinatura de `skills/<bancada>`
/// e dos comandos de vínculo. O core manda o quadro inteiro depois de cada
/// comando; a recusa sai por [failures], para a tela avisar.
class SkillsCubit extends Cubit<SkillsState> {
  SkillsCubit({
    required this.workbenchId,
    required WatchSkills watch,
    required this._links,
    required this._library,
  }) : super(const SkillsWaiting()) {
    _subscription = watch(
      workbenchId,
    ).listen((board) => emit(SkillsShown(board)));
  }

  final String workbenchId;
  final EditSkillLinks _links;
  final SkillLibrary _library;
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

  Future<bool> toggleAll(List<String> names, {required bool on}) =>
      _run(() => _links.toggleAll(names, on: on));

  Future<bool> setLook(String name, SkillLook look) =>
      _run(() => _library.setLook(name, look));

  Future<bool> delete(String name) => _run(() => _library.delete(name));

  Future<bool> shareWithAll(String name) =>
      _onBoard((board) => _links.shareWithAll(board, name));

  Future<bool> move(String name, {required String from, required String to}) =>
      _run(() => _links.move(name, from: from, to: to));

  Future<bool> keepOnly(String name, String node) =>
      _onBoard((board) => _links.keepOnly(board, name, node));

  /// Várias da biblioteca de uma vez, para os [nodes] ou, sem eles, para a
  /// bancada inteira. Para na primeira recusa.
  Future<bool> addAll(List<String> names, {List<String>? nodes}) =>
      _onBoard((board) async {
        for (final name in names) {
          if (nodes == null) {
            await _links.shareWithAll(board, name);
            continue;
          }
          for (final node in nodes) {
            await _links.link(name, node: node);
          }
        }
      });

  Future<bool> _onBoard(Future<void> Function(SkillsBoard board) command) {
    final board = state.board;
    return board == null ? Future.value(false) : _run(() => command(board));
  }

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
