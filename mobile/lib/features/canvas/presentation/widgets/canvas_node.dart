import 'dart:math' as math;

import 'package:egeon_client/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_ds/commons/utils/card_status.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/stage.dart';

/// Um card do canvas: o personagem no palco e, embaixo, o que ele diz. O texto
/// não acompanha o zoom até o card ficar menor que ele.
class CanvasNode extends StatelessWidget {
  const CanvasNode({
    required this.card,
    required this.persona,
    required this.says,
    required this.picked,
    required this.onPressed,
    required this.lifted,
    required this.onLift,
    required this.onDrag,
    required this.onDrop,
    required this.onDragCancel,
    super.key,
  });

  final CanvasCard card;
  final Persona persona;
  final String says;
  final bool picked;
  final VoidCallback onPressed;

  /// Segurado pelo dedo, para mudar de lugar.
  final bool lifted;
  final VoidCallback onLift;

  /// Quanto o dedo andou desde que o levantou, e onde está na tela.
  final void Function(Offset by, Offset at) onDrag;
  final VoidCallback onDrop;
  final VoidCallback onDragCancel;

  /// Abaixo disto o conteúdo encolhe junto.
  static const _narrowest = 178.0;

  @override
  Widget build(BuildContext context) => Listener(
    // O sistema pode tomar o dedo no meio, e o gesto não conta isso.
    onPointerCancel: (_) {
      if (lifted) onDragCancel();
    },
    child: LayoutBuilder(builder: _build),
  );

  Widget _build(BuildContext context, BoxConstraints box) {
    final width = math.max(box.maxWidth, _narrowest);
    final scale = box.maxWidth / width;
    return GestureDetector(
      onLongPressStart: (_) => onLift(),
      onLongPressMoveUpdate: (d) =>
          onDrag(d.offsetFromOrigin, d.globalPosition),
      onLongPressEnd: (_) => onDrop(),
      child: Pressable(
        semanticLabel: '${card.title}. $_state',
        onPressed: onPressed,
        builder: (context, s) => FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: width,
            height: box.maxHeight / scale,
            child: _card(context, pressed: s.pressed),
          ),
        ),
      ),
    );
  }

  String get _state => switch (card.kind) {
    NodeKind.agent =>
      !card.alive
          ? 'fechado'
          : card.activity.waitingOn.isNotEmpty
          ? 'aguardando ${card.activity.waitingOn.map(_short).join(', ')}'
          : card.activity.label ?? 'pronto',
    NodeKind.shell => card.alive ? 'terminal' : 'fechado',
    NodeKind.web => 'página',
    NodeKind.queue => 'fila',
  };

  static String _short(String address) => address.split('/').last;

  Widget _card(BuildContext context, {required bool pressed}) {
    final c = context.eg;
    final agent = card.kind == NodeKind.agent;
    final status = cardStatus(card.activity);
    final asks =
        card.activity.needsAttention && card.activity.state != 'waiting';
    return Container(
      decoration: BoxDecoration(
        color: c.obsidian,
        borderRadius: BorderRadius.circular(EgeonRadius.xl),
        border: Border.all(
          color: picked || lifted
              ? c.accent
              : asks
              ? c.attention.withValues(alpha: 0.55)
              : c.lineStrong,
          width: picked || lifted ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(EgeonRadius.xl - 1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stage(
              ground: pressed ? c.steel : c.carbon,
              glow: agent ? persona.tint(c) : null,
              at: const Offset(0.2, 0.9),
              strength: 0.3,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  8,
                  agent ? 6 : 8,
                  10,
                  agent ? 0 : 8,
                ),
                child: Row(
                  children: [
                    if (agent)
                      Figure(
                        persona,
                        size: 64,
                        activity: card.alive ? card.activity.state : 'dead',
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.all(6),
                        child: EgIcon(
                          switch (card.kind) {
                            NodeKind.web => EgIcons.globe,
                            NodeKind.queue => EgIcons.queue,
                            _ => EgIcons.terminal,
                          },
                          size: EgIconSize.lg,
                          color: c.textSecondary,
                        ),
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  card.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TouchType.name.copyWith(
                                    color: agent
                                        ? persona.tint(c)
                                        : c.textPrimary,
                                  ),
                                ),
                              ),
                              if (card.maestro) ...[
                                const SizedBox(width: 6),
                                EgIcon(
                                  EgIcons.crown,
                                  size: EgIconSize.sm,
                                  color: persona.tint(c),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            _state,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TouchType.small.copyWith(
                              height: 17 / 13,
                              color: agent && card.activity.state != 'ready'
                                  ? cardStatusColor(c, status)
                                  : c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    // Só linhas inteiras.
                    final line = MediaQuery.textScalerOf(context).scale(17);
                    final lines = box.maxHeight ~/ line;
                    if (lines == 0) return const SizedBox.shrink();
                    return Text(
                      says,
                      maxLines: lines,
                      overflow: TextOverflow.ellipsis,
                      style: TouchType.mono(12, 17).copyWith(color: c.synText),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
