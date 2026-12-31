import 'dart:async';

import 'package:egeon_deck/core/domain/entities/organization.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_drawing.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_profile.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_routine.dart';
import 'package:egeon_deck/features/duo/domain/errors/duo_error.dart';
import 'package:egeon_deck/features/duo/domain/repository/duo_repository.dart';

/// Os Duos em memória: entrega os [duos] ao assinar, guarda cada comando em
/// [calls] e recusa com [refuse] quando dado.
class FakeDuoRepository implements DuoRepository {
  FakeDuoRepository({
    this.duos = const [],
    this.drawings = const [],
    this.organization = const Organization(),
  });

  List<Duo> duos;
  List<DuoDrawing> drawings;

  /// O registro que toda tarefa devolve.
  List<DuoHappened> happened = const [];
  Organization organization;
  final calls = <String>[];
  String? refuse;

  /// O último formulário mandado.
  DuoProfile? profile;
  DuoRoutineForm? form;

  /// O que o teste de uma rotina acha.
  DuoRoutineTried tried = const DuoRoutineTried(found: true, text: 'Achou.');

  /// Dado, o próximo comando espera por ele.
  Completer<void>? gate;

  final _duos = StreamController<DuosSeen>.broadcast();
  final _organizations = StreamController<Organization>.broadcast();

  void push(List<Duo> next) {
    duos = next;
    _duos.add((duos: next, drawings: drawings));
  }

  void pushOrganization(Organization next) {
    organization = next;
    _organizations.add(next);
  }

  @override
  Stream<DuosSeen> watch() async* {
    yield (duos: duos, drawings: drawings);
    yield* _duos.stream;
  }

  @override
  Stream<Organization> watchOrganization() async* {
    yield organization;
    yield* _organizations.stream;
  }

  Future<void> _command(String call) async {
    calls.add(call);
    await gate?.future;
    if (refuse case final message?) throw DuoRefused(message);
  }

  @override
  Future<void> create(DuoProfile profile) {
    this.profile = profile;
    return _command('create ${profile.name}');
  }

  @override
  Future<void> update(DuoProfile profile) {
    this.profile = profile;
    return _command('update ${profile.id}');
  }

  @override
  Future<void> dismiss(String duo) => _command('dismiss $duo');

  @override
  Future<void> say(String duo, String text, {List<String> images = const []}) =>
      _command('say $duo: ${[text, ...images].join(' + ')}');

  @override
  Future<void> adopt(String duo, String workbench) =>
      _command('adopt $duo/$workbench');

  @override
  Future<void> answer(String duo, String job, String text) =>
      _command('answer $duo/$job: $text');

  @override
  Future<void> move(String duo, String job, DuoMove move) =>
      _command('${move.name} $duo/$job');

  @override
  Future<void> show(String duo, String? job) =>
      _command('show $duo/${job ?? 'nada'}');

  @override
  Future<void> check(String duo, String job, int check, {required bool seen}) =>
      _command('check $duo/$job: $check $seen');

  @override
  Future<List<DuoHappened>> history(String duo, String job) async {
    await _command('history $duo/$job');
    return happened;
  }

  @override
  Future<void> forget(String duo, int fact, {bool back = false}) =>
      _command('${back ? 'remember' : 'forget'} $duo/$fact');

  /// A conversa à vista, a cada mudança.
  final seen = <String?>[];
  final _reconnections = StreamController<void>.broadcast();

  void reconnect() => _reconnections.add(null);

  @override
  Future<void> look(String? duo) async {
    seen.add(duo);
    if (refuse case final message?) throw DuoRefused(message);
  }

  @override
  Stream<void> reconnections() => _reconnections.stream;

  @override
  Future<void> openLink(String url) => _command('open $url');

  @override
  Future<void> saveRoutine(String duo, DuoRoutineForm form, {String? routine}) {
    this.form = form;
    return _command('routine $duo/${routine ?? 'nova'}');
  }

  @override
  Future<DuoRoutineTried> tryRoutine(
    String duo,
    DuoRoutineForm form, {
    String? routine,
  }) async {
    this.form = form;
    await _command('try $duo/${routine ?? 'nova'}');
    return tried;
  }

  @override
  Future<void> actOnRoutine(
    String duo,
    String routine,
    DuoRoutineAction action,
  ) => _command('${action.name} $duo/$routine');
}
