import 'dart:async';

import 'package:egeon_deck/core/domain/entities/bench_panels.dart';
import 'package:egeon_deck/features/home/domain/entities/shell_snapshot.dart';
import 'package:egeon_deck/features/home/domain/errors/home_error.dart';
import 'package:egeon_deck/features/home/domain/repository/shell_repository.dart';

/// A casca falsa: o teste empurra estados e lê os gestos que a UI mandou.
class FakeShellRepository implements ShellRepository {
  final _states = StreamController<ShellSnapshot>.broadcast();

  /// Os painéis que a UI mandou, por bancada, na ordem.
  final panels = <(String, BenchPanels, double?)>[];
  final splits = <String>[];
  final activated = <String>[];

  /// Faz `activate` ser recusado, como o core que não aceita a troca.
  var refuseActivate = false;
  var settingsOpened = 0;
  var askedAgain = 0;
  var watchers = 0;

  void push(ShellSnapshot state) => _states.add(state);

  @override
  Stream<ShellSnapshot> watch() {
    late StreamController<ShellSnapshot> controller;
    StreamSubscription<ShellSnapshot>? inner;
    controller = StreamController<ShellSnapshot>(
      onListen: () {
        watchers++;
        inner = _states.stream.listen(controller.add);
      },
      onCancel: () {
        watchers--;
        return inner?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Future<void> setPanels(
    String benchId,
    BenchPanels panels, {
    double? filesWidth,
  }) async => this.panels.add((benchId, panels, filesWidth));

  @override
  Future<void> splitOpen([String? benchId]) async =>
      splits.add('open:${benchId ?? ''}');

  @override
  Future<void> splitClose(String benchId) async => splits.add('close:$benchId');

  @override
  Future<void> splitPlace(String benchId, int slot) async =>
      splits.add('place:$benchId:$slot');

  @override
  Future<void> activate(String benchId) async {
    activated.add(benchId);
    if (refuseActivate) throw const HomeRefused('recusado');
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<void> askAccessAgain() async => askedAgain++;

  /// Cada número que foi ao ícone, na ordem.
  final badges = <int>[];

  @override
  Future<void> showBadge(int count) async => badges.add(count);
}
