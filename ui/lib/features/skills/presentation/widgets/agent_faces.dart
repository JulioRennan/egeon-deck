import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_avatar.dart';
import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/agent_portrait.dart';
import '../../../../theme/egeon_colors.dart';

/// Como os agentes da bancada aparecem nas telas de skills. O quadro só traz o
/// id deles; o retrato, o papel e o estado são do canvas, e quem compõe a tela
/// os passa. Sem isso, o retrato sai do id.
class AgentFaces {
  const AgentFaces({this.portraitOf, this.role, this.status});

  final Widget Function(String node, double size)? portraitOf;
  final Widget Function(String node)? role;
  final Widget Function(String node)? status;

  Widget portrait(BuildContext context, String node, double size) =>
      portraitOf?.call(node, size) ??
      AgentPortrait(
        agentAvatar(node),
        size: size,
        full: true,
        color: agentIdentity(node).color(context.eg),
      );
}
