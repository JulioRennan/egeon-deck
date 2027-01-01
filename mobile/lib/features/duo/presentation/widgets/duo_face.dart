import 'package:egeon_client/features/duo/domain/duo_scenery.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_ds/commons/utils/pixel_motion/duo/duo_states.dart';
import 'package:egeon_ds/commons/widgets/duo_avatar.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/screen.dart';

DuoState _state(Duo duo) => duoStateOf(DuoScenery.of(duo).id);

/// O rosto redondo do Duo, mostrando o que ele faz agora.
class DuoFace extends StatelessWidget {
  const DuoFace(this.duo, {this.size = 40, this.still = false, super.key});

  final Duo duo;
  final double size;

  /// O retrato parado: numa lista de falas, um rosto por linha distrai.
  final bool still;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: DuoAvatar(
      duo.profile.face,
      duo: still ? null : duo.id,
      state: still ? null : _state(duo),
      size: size,
    ),
  );
}

/// O Duo de pé num palco.
class DuoStanding extends StatelessWidget {
  const DuoStanding(this.duo, {required this.size, super.key});

  final Duo duo;
  final double size;

  @override
  Widget build(BuildContext context) =>
      DuoFigure(duo.profile.face, duo: duo.id, state: _state(duo), size: size);
}

/// O nome na cor dele, no meio de um texto.
TextSpan duoSpan(Duo duo) => named(duo.name, duoColor(duo.profile.face));

/// A cor do estado de uma tarefa. Aqui a pronta também chama: falta você.
Color jobTone(EgeonColors c, DuoJob job) => switch (job.state) {
  _ when job.pause != null => switch (job.pause!) {
    DuoPause.asking || DuoPause.failed => c.attention,
    DuoPause.stopped || DuoPause.deciding => c.textPrimary,
  },
  _ when job.state.waitsYou => c.attention,
  _ when job.state.isRunning => c.running,
  DuoJobState.merged || DuoJobState.done => c.success,
  _ => c.textSecondary,
};
