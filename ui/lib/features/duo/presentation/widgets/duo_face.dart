import 'package:egeon_client/features/duo/domain/duo_scenery.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/pixel_motion/duo/duo_states.dart';
import '../../../../commons/widgets/duo_avatar.dart';
import '../../domain/entities/duo.dart';
import '../cubit/duo_presence_cubit.dart';

export 'package:egeon_client/features/duo/domain/duo_scenery.dart';
export 'package:egeon_ds/commons/widgets/duo_avatar.dart' show duoColor;
export 'package:egeon_ds/commons/widgets/duo_emblem.dart';

/// A cena do rosto, com o que você faz com ele nesta janela.
DuoScenery sceneryOf(Duo duo, DuoPresenceState presence) => DuoScenery.of(
  duo,
  listens: presence is DuoListening && presence.duo == duo.id,
  speaks: presence is DuoSpeaking && presence.duo == duo.id,
);

/// O rosto do Duo mostrando o que ele faz agora.
class DuoFace extends StatelessWidget {
  const DuoFace(this.duo, {this.size = 28, super.key});

  final Duo duo;
  final double size;

  @override
  Widget build(BuildContext context) => DuoAvatar(
    duo.profile.face,
    duo: duo.id,
    state: duoStateOf(
      sceneryOf(duo, context.watch<DuoPresenceCubit>().state).id,
    ),
    size: size,
  );
}
