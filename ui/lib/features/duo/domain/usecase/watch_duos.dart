import 'dart:async';

import '../../../../core/domain/entities/organization.dart';
import '../entities/duo_board.dart';
import '../repository/duo_repository.dart';

/// Os Duos e a organização juntos, a cada mudança de um dos dois.
class WatchDuos {
  const WatchDuos(this._repository);

  final DuoRepository _repository;

  Stream<DuoBoard> call() => Stream.multi((out) {
    DuosSeen? seen;
    var organization = const Organization();
    void push() {
      if (seen case (:final duos, :final drawings)) {
        out.add(
          DuoBoard(duos: duos, drawings: drawings, organization: organization),
        );
      }
    }

    final parts = [
      _repository.watch().listen((next) {
        seen = next;
        push();
      }, onError: out.addError),
      _repository.watchOrganization().listen((next) {
        organization = next;
        push();
      }, onError: out.addError),
    ];
    out.onCancel = () => Future.wait([for (final part in parts) part.cancel()]);
  });
}
