import 'package:flutter/widgets.dart';

import '../../../../commons/utils/duo_faces.dart';
import '../../../../commons/utils/pixel_motion/duo/duo_tale.dart';
import '../../../../commons/utils/pixel_motion/duo/duo_tales.dart';
import '../../../../commons/widgets/duo_avatar.dart';
import '../../../../theme/egeon_duo_art.dart';
import '../../domain/entities/duo.dart';

final _tasks = {for (final task in duoTasks) task.id: task};

/// As histórias de cada estado (decisão 149).
DuoTask duoTaskOf(DuoDoing doing) =>
    _tasks[switch (doing) {
      DuoDoing.idle => 'folga',
      DuoDoing.listing => 'montando',
      DuoDoing.calling => 'chamando',
      DuoDoing.following => 'acompanhando',
      DuoDoing.checking => 'conferindo',
      DuoDoing.sendingBack => 'devolvendo',
      DuoDoing.waitingYou => 'esperando',
      DuoDoing.delivered => 'entregou',
      DuoDoing.stuck => 'travou',
    }]!;

/// A cor dele em toda tela: a do rosto.
Color duoColor(String face) => EgeonDuoArt.faceColors[duoFace(face)]!;

/// O rosto do Duo contando o que ele faz agora.
class DuoFace extends StatelessWidget {
  const DuoFace(this.duo, {this.size = 28, super.key});

  final Duo duo;
  final double size;

  @override
  Widget build(BuildContext context) => DuoAvatar(
    duo.profile.face,
    duo: duo.id,
    task: duoTaskOf(duo.held ? DuoDoing.idle : duo.doing),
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
