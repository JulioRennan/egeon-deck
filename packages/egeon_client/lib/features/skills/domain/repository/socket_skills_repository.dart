import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/event_parsing.dart';
import '../entities/skill_document.dart';
import '../entities/skill_look.dart';
import '../entities/skills_board.dart';
import '../errors/skills_error.dart';
import 'skills_repository.dart';

/// O tópico `skills/<bancada>` e os comandos `skill_*` (decisão 93).
class SocketSkillsRepository implements SkillsRepository {
  const SocketSkillsRepository(this._client);

  final EgeonSocketClient _client;

  Future<EgeonMessage> _request(String cmd, EgeonMessage args) => _client
      .request(cmd, args)
      .failingAs(refused: SkillsRefused.new, offline: SkillsOffline.new);

  @override
  Stream<SkillsBoard> watch(String workbenchId) => _client
      .subscribe('skills/$workbenchId')
      .parsed('skills/$workbenchId', SkillsBoard.fromMap);

  @override
  Future<SkillDocument> read(String name) async =>
      SkillDocument.fromMap(await _request('skill_read', {'name': name}));

  @override
  Future<void> save({
    required String name,
    required String description,
    required bool global,
    required List<SkillFile> files,
    String? previous,
    SkillLook? look,
  }) => _request('skill_save', {
    'name': name,
    'previous': ?previous,
    'description': description,
    'global': global,
    'files': [for (final f in files) f.toMap()],
    'look': ?look?.toMap(),
  });

  @override
  Future<void> setLook(String name, SkillLook look) =>
      _request('skill_look', {'name': name, ...look.toMap()});

  @override
  Future<void> delete(String name) => _request('skill_delete', {'name': name});

  @override
  Future<void> link(String workbenchId, String name, {String? node}) =>
      _request('skill_link', {
        'workbench': workbenchId,
        'name': name,
        'node': ?node,
      });

  @override
  Future<void> unlink(String workbenchId, String name, {String? node}) =>
      _request('skill_unlink', {
        'workbench': workbenchId,
        'name': name,
        'node': ?node,
      });

  @override
  Future<void> toggle(
    String workbenchId,
    String name, {
    required bool on,
    String? node,
  }) => _request('skill_toggle', {
    'workbench': workbenchId,
    'name': name,
    'node': ?node,
    'on': on,
  });
}
