import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/node/card/domain/entities/card_activity.dart';
import 'package:egeon_ds/commons/utils/agent_avatar.dart';
import 'package:egeon_ds/commons/utils/agent_identity.dart';
import 'package:egeon_ds/commons/utils/bench_identity.dart';
import 'package:egeon_ds/commons/utils/card_status.dart';
import 'package:egeon_ds/commons/widgets/agent_face.dart';
import 'package:egeon_ds/commons/widgets/eg/status.dart';
import 'package:egeon_ds/commons/widgets/moving_avatar.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

/// O personagem de um agente: o retrato e a cor, escolhidos ou tirados do id.
class Persona {
  const Persona(this.id, {this.avatar, this.color});

  Persona.of(ChatParticipantInfo agent)
    : this(agent.id, avatar: agent.avatar, color: agent.color);

  final String id;
  final String? avatar;
  final String? color;

  String get sprite => agentAvatar(id, chosen: avatar);
  Color tint(EgeonColors c) => agentIdentity(id, chosen: color).color(c);
}

Color benchColor(EgeonColors c, OrgBench bench) =>
    BenchIdentity.of(bench.color).color(c);

/// O personagem inteiro, sem moldura, no palco: mexe-se conforme o estado.
class Figure extends StatelessWidget {
  const Figure(this.who, {required this.size, this.activity, super.key});

  final Persona who;
  final double size;

  /// Nulo, só respira.
  final String? activity;

  @override
  Widget build(BuildContext context) {
    final status = activity == null
        ? Status.ready
        : cardStatus(CardActivity(state: activity!));
    return ExcludeSemantics(
      child: MovingAvatar(
        who.sprite,
        status: status,
        tint: cardStatusColor(context.eg, status),
        size: size,
      ),
    );
  }
}

/// Uma bancada pelo id, na cor dela.
TextSpan benchSpan(EgeonColors c, OrgBench bench) => TextSpan(
  text: bench.name,
  style: TextStyle(color: benchColor(c, bench), fontWeight: FontWeight.w600),
);

/// O rosto redondo, com a cor dele e, se pedirem, o selo do estado.
class RoundFace extends StatelessWidget {
  const RoundFace(
    this.who, {
    this.size = 40,
    this.activity,
    this.crown = false,
    this.surface,
    super.key,
  });

  final Persona who;
  final double size;
  final String? activity;
  final bool crown;
  final Color? surface;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AgentFace(
      who.sprite,
      color: who.tint(context.eg),
      size: size,
      activity: activity,
      crown: crown,
      crownAt: -5,
      surface: surface ?? context.eg.obsidian,
    ),
  );
}

/// Rostos encostados um no outro, com um vão só em volta do grupo.
class FaceStack extends StatelessWidget {
  const FaceStack(
    this.faces, {
    this.size = 28,
    this.surface,
    this.most = 4,
    super.key,
  });

  final List<Persona> faces;
  final double size;
  final Color? surface;
  final int most;

  @override
  Widget build(BuildContext context) {
    final cut = surface ?? context.eg.obsidian;
    final shown = faces.take(most).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      width: size + (size - 6) * (shown.length - 1),
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Os recortes todos antes dos rostos: entre eles não sobra vão.
          for (final i in Iterable<int>.generate(shown.length))
            Positioned(
              left: (size - 6) * i,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cut,
                  boxShadow: [BoxShadow(color: cut, spreadRadius: 2)],
                ),
              ),
            ),
          for (final (i, who) in shown.indexed)
            Positioned(
              left: (size - 6) * i,
              child: RoundFace(who, size: size, surface: cut),
            ),
        ],
      ),
    );
  }
}
