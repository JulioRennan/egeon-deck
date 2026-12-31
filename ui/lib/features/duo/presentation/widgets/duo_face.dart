import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/duo_faces.dart';
import '../../../../commons/utils/pixel_motion/duo/duo_states.dart';
import '../../../../commons/widgets/duo_avatar.dart';
import '../../../../theme/egeon_duo_art.dart';
import '../../domain/entities/duo.dart';
import '../cubit/duo_presence_cubit.dart';

/// As sete cenas do rosto (decisão 156), pelo que ele está fazendo.
enum DuoScenery {
  still('parado'),
  listening('ouvindo'),
  thinking('pensando'),
  speaking('falando'),
  working('trabalhando'),
  waiting('esperando'),
  trouble('problema');

  const DuoScenery(this._id);

  final String _id;

  DuoState get state => duoStates.firstWhere((s) => s.id == _id);

  /// O que você faz com ele agora passa na frente do que ele faz sozinho.
  static DuoScenery of(Duo duo, DuoPresenceState presence) =>
      switch (presence) {
        DuoListening(duo: final id) when id == duo.id => listening,
        _ when duo.thinking => thinking,
        DuoSpeaking(duo: final id) when id == duo.id => speaking,
        _ when duo.held => still,
        _ => switch (duo.doing) {
          DuoDoing.idle => still,
          DuoDoing.listing ||
          DuoDoing.calling ||
          DuoDoing.following ||
          DuoDoing.checking ||
          DuoDoing.sendingBack => working,
          DuoDoing.waitingYou || DuoDoing.delivered => waiting,
          DuoDoing.stuck => trouble,
        },
      };
}

/// A cor dele em toda tela: a do rosto.
Color duoColor(String face) => EgeonDuoArt.faceColors[duoFace(face)]!;

/// O rosto do Duo mostrando o que ele faz agora.
class DuoFace extends StatelessWidget {
  const DuoFace(this.duo, {this.size = 28, super.key});

  final Duo duo;
  final double size;

  @override
  Widget build(BuildContext context) => DuoAvatar(
    duo.profile.face,
    duo: duo.id,
    state: DuoScenery.of(duo, context.watch<DuoPresenceCubit>().state).state,
    size: size,
  );
}

/// O dragão da seção e o ovo de quem ainda não tem um Duo: os únicos ícones
/// coloridos do menu (decisão 148).
class DuoEmblem extends StatelessWidget {
  const DuoEmblem.section({this.size = 22, super.key})
    : _asset = 'assets/menu/duos.png';

  const DuoEmblem.egg({this.size = 28, super.key})
    : _asset = 'assets/menu/ovo.png';

  final double size;
  final String _asset;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Image.asset(
      _asset,
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
    ),
  );
}
