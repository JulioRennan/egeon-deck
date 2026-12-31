import '../../../../commons/utils/wire.dart';
import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/event_parsing.dart';
import '../../../../core/adapters/organization_feed.dart';
import '../../../../core/domain/entities/organization.dart';
import '../entities/duo.dart';
import '../entities/duo_drawing.dart';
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
  Stream<DuosSeen> watch() => _client
      .subscribe('duos')
      .parsed(
        'duos',
        (event) => (
          duos: mapList(event['duos'], Duo.fromMap),
          drawings: mapList(event['benches'], DuoDrawing.fromMap),
        ),
      );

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
  Future<void> say(String duo, String text, {List<String> images = const []}) =>
      _request('duo_say', {
        'duo': duo,
        'text': text,
        if (images.isNotEmpty) 'images': images,
      });

  @override
  Future<void> adopt(String duo, String workbench) =>
      _request('duo_adopt', {'duo': duo, 'workbench': workbench});

  @override
  Future<void> answer(String duo, String job, String text) =>
      _request('duo_answer', {'duo': duo, 'task': job, 'text': text});

  @override
  Future<void> move(String duo, String job, DuoMove move) =>
      _request('duo_task', {'duo': duo, 'task': job, 'action': move.wire});

  @override
  Future<void> show(String duo, String? job) =>
      _request('duo_show', {'duo': duo, 'task': ?job});

  @override
  Future<void> check(String duo, String job, int check, {required bool seen}) =>
      _request('duo_check', {
        'duo': duo,
        'task': job,
        'check': check,
        'seen': seen,
      });

  @override
  Future<List<DuoHappened>> history(String duo, String job) async {
    final reply = await _request('duo_history', {'duo': duo, 'task': job});
    return mapList(reply['entries'], DuoHappened.fromMap);
  }

  @override
  Future<void> forget(String duo, int fact, {bool back = false}) => _request(
    'duo_forget',
    {'duo': duo, 'fact': fact, if (back) 'back': true},
  );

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
