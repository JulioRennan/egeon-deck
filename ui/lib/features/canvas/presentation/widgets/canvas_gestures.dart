import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../cubit/canvas_cubit.dart';

/// Os gestos da vista de um canvas: o pan pelo fundo, por ⌥ ou pelo botão do
/// meio, a roda, o trackpad e a pinça. Cada um vira uma chamada ao
/// [CanvasCubit], em pixels da janela.
class CanvasGestures extends StatefulWidget {
  const CanvasGestures({
    required this.builder,
    this.hovering = true,
    super.key,
  });

  /// Recebe o fundo que se arrasta, para pôr atrás dos cards.
  final Widget Function(BuildContext context, Widget background) builder;

  /// Realça a ligação sob o cursor.
  final bool hovering;

  @override
  State<CanvasGestures> createState() => _CanvasGesturesState();
}

class _CanvasGesturesState extends State<CanvasGestures> {
  int? _panPointer;
  double _pinchFrom = 1;

  CanvasCubit get _cubit => context.read<CanvasCubit>();

  void _beginPan(PointerDownEvent event) {
    if (_panPointer != null) return;
    _panPointer = event.pointer;
    _cubit.beginPan(event.localPosition);
  }

  void _endPan(PointerEvent event) {
    if (event.pointer != _panPointer) return;
    _panPointer = null;
    _cubit.endPan();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: context.select<CanvasCubit, bool>((c) => c.state is CanvasPanning)
        ? SystemMouseCursors.grabbing
        : MouseCursor.defer,
    onHover: (e) {
      if (widget.hovering) _cubit.hoverAt(e.localPosition);
    },
    onExit: (_) => _cubit.clearHover(),
    child: Listener(
      behavior: HitTestBehavior.translucent,
      // ⌥ pana de qualquer lugar, inclusive por cima de um nó, e o botão do
      // meio é o gesto de pan que não colide com nada. Modificador é lido do
      // próprio evento e não tem como grudar.
      onPointerDown: (e) {
        final middle = e.buttons == kMiddleMouseButton;
        final alt =
            e.buttons == kPrimaryButton &&
            HardwareKeyboard.instance.isAltPressed;
        if (middle || alt) _beginPan(e);
      },
      onPointerMove: (e) {
        if (e.pointer == _panPointer) _cubit.updatePan(e.localPosition);
      },
      onPointerUp: _endPan,
      onPointerCancel: _endPan,
      onPointerSignal: (event) {
        // ⌘+scroll (Ctrl+scroll fora do macOS): zoom ancorado no cursor, como
        // no Figma.
        if (event is PointerScrollEvent &&
            isPrimaryModifierPressed(HardwareKeyboard.instance)) {
          GestureBinding.instance.pointerSignalResolver.register(event, (_) {
            _cubit.wheelZoom(
              event.scrollDelta.dy,
              event.localPosition,
              // Roda entrega passos grandes e discretos; trackpad, valores
              // contínuos.
              precise: event.kind == PointerDeviceKind.trackpad,
            );
          });
        }
      },
      onPointerPanZoomStart: (_) => _pinchFrom = _cubit.state.viewport.zoom,
      onPointerPanZoomUpdate: (e) {
        if (e.scale != 1) {
          _cubit.pinchZoom(_pinchFrom, e.scale, e.localPosition);
        } else if (isPrimaryModifierPressed(HardwareKeyboard.instance)) {
          // ⌘ + dois dedos: o mesmo zoom no cursor da ⌘+roda, de qualquer
          // ponto do canvas, inclusive sobre um terminal. O trackpad manda o
          // deslocamento dos dedos, o contrário do da roda.
          _cubit.wheelZoom(-e.panDelta.dy, e.localPosition);
        }
      },
      child: ClipRect(child: widget.builder(context, _background())),
    ),
  );

  /// O fundo recebe o arrasto de pan; os nós ficam por cima e consomem o que é
  /// deles. Rolar a roda aqui também anda a vista.
  Widget _background() => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) {
      if (e.buttons == kPrimaryButton &&
          !HardwareKeyboard.instance.isAltPressed) {
        _beginPan(e);
      }
    },
    onPointerSignal: (event) {
      if (event is PointerScrollEvent &&
          !isPrimaryModifierPressed(HardwareKeyboard.instance)) {
        GestureBinding.instance.pointerSignalResolver.register(event, (_) {
          _cubit.scroll(event.scrollDelta);
        });
      }
    },
    onPointerPanZoomUpdate: (e) {
      if (e.scale == 1 &&
          !isPrimaryModifierPressed(HardwareKeyboard.instance)) {
        _cubit.trackpadPan(e.panDelta);
      }
    },
    child: const SizedBox.expand(),
  );
}
