import 'dart:async';

import 'package:egeon_client/features/skills/domain/entities/skill_document.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_look.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import 'package:egeon_client/features/skills/domain/errors/skills_error.dart';
import 'package:egeon_client/features/skills/domain/repository/skills_repository.dart';

/// As skills em memória: entrega o [board] dado ao assinar (nenhum, se nulo),
/// guarda cada comando em [calls] e recusa com [refuse] quando dado.
class FakeSkillsRepository implements SkillsRepository {
  FakeSkillsRepository({this.board, Map<String, SkillDocument>? documents})
    : documents = documents ?? {};

  SkillsBoard? board;
  final Map<String, SkillDocument> documents;
  final calls = <String>[];
  final reads = <String>[];
  final saved = <({SkillDocument skill, String? previous})>[];
  String? refuse;
  final _boards = StreamController<SkillsBoard>.broadcast();

  /// O core manda um quadro novo.
  void push(SkillsBoard next) {
    board = next;
    _boards.add(next);
  }

  Future<void> _command(String call) async {
    calls.add(call);
    if (refuse case final message?) throw SkillsRefused(message);
  }

  @override
  Stream<SkillsBoard> watch(String workbenchId) async* {
    if (board case final current?) yield current;
    yield* _boards.stream;
  }

  @override
  Future<SkillDocument> read(String name) async {
    reads.add(name);
    final document = documents[name];
    if (document == null) throw SkillsRefused("skill desconhecida '$name'");
    return document;
  }

  @override
  Future<void> save({
    required String name,
    required String description,
    required bool global,
    required List<SkillFile> files,
    String? previous,
    SkillLook? look,
  }) async {
    await _command('save $name');
    saved.add((
      skill: SkillDocument(
        name: name,
        description: description,
        global: global,
        files: files,
        look: look,
      ),
      previous: previous,
    ));
  }

  @override
  Future<void> setLook(String name, SkillLook look) =>
      _command('look $name ${look.item} ${look.color}');

  @override
  Future<void> delete(String name) => _command('delete $name');

  @override
  Future<void> link(String workbenchId, String name, {String? node}) =>
      _command('link $workbenchId $name ${node ?? '*'}');

  @override
  Future<void> unlink(String workbenchId, String name, {String? node}) =>
      _command('unlink $workbenchId $name ${node ?? '*'}');

  @override
  Future<void> toggle(
    String workbenchId,
    String name, {
    required bool on,
    String? node,
  }) => _command('toggle $workbenchId $name ${node ?? '*'} $on');
}
