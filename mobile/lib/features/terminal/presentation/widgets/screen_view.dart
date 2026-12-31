import 'package:egeon_client/features/node/terminal/domain/entities/terminal_cursor.dart';
import 'package:egeon_ds/features/node/terminal/presentation/widgets/terminal_buffer.dart';
import 'package:egeon_ds/features/node/terminal/presentation/widgets/terminal_grid_painter.dart';
import 'package:egeon_ds/features/node/terminal/presentation/widgets/terminal_metrics.dart';
import 'package:egeon_ds/theme/egeon_terminal_palette.dart';
import 'package:flutter/widgets.dart';

/// A tela do terminal no tamanho que ela tem no computador, encolhida para a
/// largura do celular. Dois dedos aproximam; um dedo rola o histórico ou, de
/// perto, anda pela tela.
class ScreenView extends StatefulWidget {
  const ScreenView({required this.buffer, required this.onScroll, super.key});

  final TerminalBuffer buffer;

  /// Linhas a rolar; negativo sobe.
  final ValueChanged<int> onScroll;

  @override
  State<ScreenView> createState() => _ScreenViewState();
}

class _ScreenViewState extends State<ScreenView> {
  static const _nearest = 2.0;

  /// Letra de 13.
  static final double _reading = 13 / TerminalMetrics.baseStyle.fontSize!;

  static final _measured = TerminalMetrics.measure();

  /// A entrelinha de 20 com a letra de 13: mais solta que a do computador.
  final _metrics = TerminalMetrics(
    cellWidth: _measured.cellWidth,
    cellHeight: 20 / _reading,
  );
  final _pictures = TerminalLinePictures();

  /// Nulo é "cabe na largura". Abre no tamanho de ler: a tela do computador
  /// inteira na largura do celular vira letra de 6.
  double? _zoom = _reading;
  var _pan = Offset.zero;
  var _zoomBefore = 1.0;
  var _rest = 0.0;

  @override
  void dispose() {
    _pictures.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ListenableBuilder(
      listenable: widget.buffer,
      builder: (context, _) {
        final grid = Size(
          widget.buffer.columns * _metrics.cellWidth,
          widget.buffer.rows * _metrics.cellHeight,
        );
        if (grid.isEmpty) return const SizedBox.expand();
        final fit = (box.maxWidth / grid.width).clamp(0.1, 1.0);
        final zoom = (_zoom ?? fit).clamp(fit, _nearest);
        final pan = _within(_pan, grid * zoom, box.biggest);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (_) {
            _zoomBefore = zoom;
            _pan = pan;
            _rest = 0;
          },
          onScaleUpdate: (d) => _move(d, grid, fit, zoom, box.biggest),
          onDoubleTap: () => setState(() {
            _zoom = zoom > fit ? null : _reading;
            _pan = Offset.zero;
          }),
          child: ClipRect(
            child: CustomPaint(
              size: box.biggest,
              painter: _Backdrop(),
              child: Transform(
                transform: Matrix4.translationValues(pan.dx, pan.dy, 0)
                  ..scaleByDouble(zoom, zoom, 1, 1),
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: 0,
                  minHeight: 0,
                  maxWidth: double.infinity,
                  maxHeight: double.infinity,
                  child: SizedBox.fromSize(size: grid, child: _grid()),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  void _move(
    ScaleUpdateDetails d,
    Size grid,
    double fit,
    double zoom,
    Size box,
  ) {
    if (d.pointerCount > 1) {
      final next = (_zoomBefore * d.scale).clamp(fit, _nearest);
      setState(() {
        // O ponto sob os dedos fica sob os dedos.
        final focal = d.localFocalPoint;
        _pan = focal - (focal - _pan) * (next / zoom) + d.focalPointDelta;
        _zoom = next <= fit ? null : next;
        _pan = _within(_pan, grid * next, box);
      });
      return;
    }
    final wanted = _pan + d.focalPointDelta;
    final reached = _within(wanted, grid * zoom, box);
    if (reached != _pan) setState(() => _pan = reached);
    // O que passou da beira da tela rola o histórico.
    _rest += wanted.dy - reached.dy;
    final rows = _rest ~/ (_metrics.cellHeight * zoom);
    if (rows == 0) return;
    _rest -= rows * _metrics.cellHeight * zoom;
    widget.onScroll(-rows);
  }

  /// A tela menor que o espaço encosta embaixo, onde o agente escreve.
  static Offset _within(Offset pan, Size grid, Size box) {
    final low = box.height - grid.height;
    return Offset(
      pan.dx.clamp(
        (box.width - grid.width).clamp(double.negativeInfinity, 0),
        0,
      ),
      low >= 0 ? low : pan.dy.clamp(low, 0),
    );
  }

  Widget _grid() {
    final buffer = widget.buffer;
    final repaint = Listenable.merge([...buffer.lines, buffer.cursor]);
    return Stack(
      children: [
        RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: TerminalGridPainter(
              lines: buffer.lines,
              repaint: repaint,
              metrics: _metrics,
              pictures: _pictures,
              columns: buffer.columns,
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: buffer.cursor,
          builder: (context, cursor, _) => _cursor(cursor),
        ),
      ],
    );
  }

  Widget _cursor(TerminalCursor cursor) {
    if (!cursor.visible) return const SizedBox.shrink();
    final thin = cursor.shape != TerminalCursorShape.block;
    return Positioned(
      left: cursor.column * _metrics.cellWidth,
      top: cursor.row * _metrics.cellHeight,
      width: cursor.shape == TerminalCursorShape.bar ? 2 : _metrics.cellWidth,
      height: _metrics.cellHeight,
      child: ColoredBox(
        color: EgeonTerminalPalette.cursor.withValues(alpha: thin ? 1 : 0.6),
      ),
    );
  }
}

class _Backdrop extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Offset.zero & size,
    Paint()..color = EgeonTerminalPalette.background,
  );

  @override
  bool shouldRepaint(_Backdrop old) => false;
}
