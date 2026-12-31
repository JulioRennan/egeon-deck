import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_job.dart';
import '../../domain/entities/duo_routine.dart';
import '../../domain/errors/duo_error.dart';
import '../../domain/usecase/keep_routine.dart';
import '../../domain/usecase/talk_to_duo.dart';
import '../../domain/usecase/watch_duos.dart';

part 'duos_state.dart';

/// Os Duos, para o menu, a tela deles e a faixa nas bancadas. Um só para a
/// casca. O core manda o estado inteiro depois de cada comando; a recusa sai
/// por [failures], para a tela avisar.
class DuosCubit extends Cubit<DuosState> {
  DuosCubit({
    required WatchDuos watch,
    required this._talk,
    required this._routines,
  }) : super(const DuosWaiting()) {
    _subscription = watch().listen((board) => emit(DuosListed(board)));
    _reconnections = _talk.reconnections().listen((_) {
      if (_seen != null) _tellSeen();
    });
  }

  final TalkToDuo _talk;
  final KeepRoutine _routines;
  final _failures = StreamController<DuoError>.broadcast();
  StreamSubscription<DuoBoard>? _subscription;
  StreamSubscription<void>? _reconnections;

  /// A conversa que está à vista, com o app na frente.
  String? _seen;

  Stream<DuoError> get failures => _failures.stream;

  /// O Duo de nome [name], assim que o core o mostrar: o que acabou de nascer.
  Future<Duo?> named(String name) async {
    Duo? find(DuosState state) =>
        state.board.duos.where((d) => d.name == name).firstOrNull;
    if (find(state) case final duo?) return duo;
    return find(
      await stream.firstWhere(
        (next) => find(next) != null,
        orElse: () => const DuosWaiting(),
      ),
    );
  }

  /// Falso, o core não recebeu: quem escreveu guarda o texto.
  Future<bool> say(String duo, String text, {List<String> images = const []}) =>
      _run(() => _talk.say(duo, text, images: images));

  Future<bool> answer(String duo, String job, String text) =>
      _run(() => _talk.answer(duo, job, text));

  Future<bool> move(String duo, String job, DuoMove move) =>
      _run(() => _talk.move(duo, job, move));

  Future<bool> forget(String duo, int fact, {bool back = false}) =>
      _run(() => _talk.forget(duo, fact, back: back));

  Future<bool> showResult(String duo, String? job) =>
      _run(() => _talk.show(duo, job));

  Future<bool> check(String duo, String job, int check, {required bool seen}) =>
      _run(() => _talk.check(duo, job, check, seen: seen));

  Future<bool> adopt(String duo, String workbench) =>
      _run(() => _talk.adopt(duo, workbench));

  /// O que aconteceu na tarefa; nulo, o core não respondeu.
  Future<List<DuoHappened>?> history(String duo, String job) async {
    List<DuoHappened>? happened;
    await _run(() async => happened = await _talk.history(duo, job));
    return happened;
  }

  /// A conversa de [duo] entrou na sua frente.
  void see(String duo) {
    if (_seen == duo) return;
    _seen = duo;
    _tellSeen();
  }

  /// Saiu da frente. Na troca de um Duo por outro, a tela nova entra antes de a
  /// antiga sair: a saída atrasada não vale.
  void unsee(String duo) {
    if (_seen != duo) return;
    _seen = null;
    _tellSeen();
  }

  /// Sem resposta ou com recusa não há o que mostrar: na volta da conexão vai
  /// de novo.
  void _tellSeen() => unawaited(
    _talk.look(_seen).catchError((_) {}, test: (error) => error is DuoError),
  );

  Future<bool> openLink(String url) => _run(() => _talk.openLink(url));

  Future<bool> actOnRoutine(
    String duo,
    String routine,
    DuoRoutineAction action,
  ) => _run(() => _routines.act(duo, routine, action));

  Future<bool> _run(Future<void> Function() command) async {
    try {
      await command();
      return true;
    } on DuoError catch (error) {
      if (!_failures.isClosed) _failures.add(error);
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _reconnections?.cancel();
    await _failures.close();
    return super.close();
  }
}
