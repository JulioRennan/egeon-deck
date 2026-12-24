import 'dart:async';

import 'package:egeon_deck/core/adapters/chrome_logins.dart';

/// O Chrome falso: nenhum teste lê o de verdade nem o chaveiro.
class FakeChromeLogins implements ChromeLogins {
  FakeChromeLogins({this.found = const []});

  List<ChromeProfile> found;
  final asked = <String>[];
  ChromeLinkStatus status = const ChromeLinkStatus();

  /// O que a próxima importação encontra no caminho.
  ChromeFailure? failure;
  final _changes = StreamController<ChromeLinkStatus>.broadcast();

  void push(ChromeLinkStatus next) => _changes.add(status = next);

  @override
  Future<List<ChromeProfile>> profiles() async => found;

  @override
  Stream<ChromeLinkStatus> watch(String profileId) async* {
    yield status;
    yield* _changes.stream;
  }

  @override
  Future<ChromeLinkStatus> link(String profileId, String directory) async {
    asked.add('link $profileId $directory');
    return status = failure != null
        ? ChromeLinkStatus(failure: failure)
        : ChromeLinkStatus(
            directory: directory,
            name: found.firstWhere((p) => p.directory == directory).name,
            active: true,
            syncedAt: DateTime.now(),
          );
  }

  @override
  Future<ChromeLinkStatus> sync(String profileId) async {
    asked.add('sync $profileId');
    return status;
  }

  @override
  Future<ChromeLinkStatus> unlink(String profileId) async {
    asked.add('unlink $profileId');
    return status = ChromeLinkStatus(
      directory: status.directory,
      name: status.name,
    );
  }

  @override
  Future<ChromeLinkStatus> clear(String profileId) async {
    asked.add('clear $profileId');
    return status = const ChromeLinkStatus();
  }
}
