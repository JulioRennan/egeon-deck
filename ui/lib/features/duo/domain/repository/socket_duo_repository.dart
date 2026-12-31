import '../../../../commons/utils/wire.dart';
import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/event_parsing.dart';
import '../../../../core/adapters/organization_feed.dart';
import '../../../../core/domain/entities/organization.dart';
import '../entities/duo.dart';
import '../entities/duo_job.dart';
import '../entities/duo_profile.dart';
import '../entities/duo_routine.dart';
import '../errors/duo_error.dart';
import 'duo_repository.dart';

/// O tópico `duos` e os comandos `duo_*`.
class SocketDuoRepository implements DuoRepository {
  const SocketDuoRepository(this._client, this._organization);

  final EgeonSocketClient _client;
  final OrganizationFeed _organization;

  Future<EgeonMessage> _request(String cmd, Map<String, Object?> args) =>
      _client
          .request(cmd, args)
          .failingAs(refused: DuoRefused.new, offline: DuoOffline.new);

  @override
  Stream<List<Duo>> watch() => _client
      .subscribe('duos')
      .parsed('duos', (event) => mapList(event['duos'], Duo.fromMap));

  @override
  Stream<Organization> watchOrganization() => _organization.watch();

  @override
  Future<void> create(DuoProfile profile) =>
      _request('duo_create', {'profile': profile.toMap()});

  @override
  Future<void> update(DuoProfile profile) =>
      _request('duo_set', {'profile': profile.toMap()});

  @override
  Future<void> dismiss(String duo) => _request('duo_remove', {'duo': duo});

  @override
  Future<void> say(String duo, String text) =>
      _request('duo_say', {'duo': duo, 'text': text});

  @override
  Future<void> answer(String duo, String job, String text) =>
      _request('duo_answer', {'duo': duo, 'task': job, 'text': text});

  @override
  Future<void> move(String duo, String job, DuoMove move) =>
      _request('duo_task', {'duo': duo, 'task': job, 'action': move.wire});

  @override
  Future<void> forget(String duo, int fact) =>
      _request('duo_forget', {'duo': duo, 'fact': fact});

  @override
  Future<void> look(String? duo) => _request('ui_duo', {'duo': ?duo});

  @override
  Stream<void> reconnections() =>
      _client.links.where((link) => link == EgeonLink.connected);

  @override
  Future<void> openLink(String url) => _request('open_url', {'url': url});

  @override
  Future<void> saveRoutine(
    String duo,
    DuoRoutineForm form, {
    String? routine,
  }) => _request('duo_routine_save', {
    'duo': duo,
    'routine': ?routine,
    'form': form.toMap(),
  });

  @override
  Future<DuoRoutineTried> tryRoutine(
    String duo,
    DuoRoutineForm form, {
    String? routine,
  }) async => DuoRoutineTried.fromMap(
    await _request('duo_routine_try', {
      'duo': duo,
      'routine': ?routine,
      'form': form.toMap(),
    }),
  );

  @override
  Future<void> actOnRoutine(
    String duo,
    String routine,
    DuoRoutineAction action,
  ) => _request('duo_routine', {
    'duo': duo,
    'routine': routine,
    'action': action.name,
  });
}
