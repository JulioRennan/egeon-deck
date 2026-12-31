import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_flow.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_traffic.dart';
import 'package:egeon_ds/commons/widgets/eg/motion_clock.dart';
import '../cubit/canvas_cubit.dart';
import 'edge_flow_painter.dart';
import 'edge_painter.dart';

/// O documento do canvas na vista de agora: as ligações atrás e os [cards]
/// posicionados por cima, em coordenadas do documento.
class CanvasWorld extends StatelessWidget {
  const CanvasWorld({
    required this.state,
    required this.cards,
    this.hovered,
    super.key,
  });

  final CanvasState state;
  final List<Widget> cards;

  /// A ligação sob o cursor, em destaque.
  final EdgeLink? hovered;

  @override
  Widget build(BuildContext context) {
    final view = state.viewport;
    final traffic = EdgeTraffic.of(state.links, state.cards);
    final matrix = Matrix4.diagonal3Values(view.zoom, view.zoom, 1)
      ..translateByDouble(-view.origin.dx, -view.origin.dy, 0, 1);
    // O hit test de cada caixa confere o ponto contra o tamanho DELA: o
    // documento, e não a janela, tem de ser o tamanho da caixa que carrega os
    // cards, senão um card além da janela (em coordenadas de documento) nunca
    // recebe clique. Por isso o `OverflowBox` fica FORA da transformação.
    return OverflowBox(
      alignment: Alignment.topLeft,
      minWidth: 0,
      minHeight: 0,
      maxWidth: view.document.width,
      maxHeight: view.document.height,
      child: Transform(
        transform: matrix,
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: view.document.width,
          height: view.document.height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Atrás dos nós: a curva passa por baixo dos cards e some sob
              // eles em vez de riscar o terminal.
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: EdgePainter(
                      links: state.links,
                      frames: state.frames,
                      zoom: view.zoom,
                      colors: context.eg,
                      hovered: hovered,
                      pending: switch (state) {
                        CanvasLinking(:final pending) => pending,
                        CanvasIdle() ||
                        CanvasPanning() ||
                        CanvasDraggingCard() ||
                        CanvasLinkHovered() => null,
                      },
                    ),
                  ),
                ),
              ),
              if (traffic.isNotEmpty)
                Positioned.fill(
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: EdgeFlowPainter(
                          traffic: traffic,
                          frames: state.frames,
                          screenPoint: EdgePainter.pointAt(view.zoom),
                          color: context.eg.running,
                          progress: MediaQuery.disableAnimationsOf(context)
                              ? kAlwaysDismissedAnimation
                              : MotionClock.cycle(EdgeFlow.period),
                        ),
                      ),
                    ),
                  ),
                ),
              ...cards,
            ],
          ),
        ),
      ),
    );
  }
}
