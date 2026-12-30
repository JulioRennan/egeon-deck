import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import 'package:egeon_client/features/node/terminal/domain/entities/terminal_line.dart';

import 'terminal_line_painter.dart';
import 'terminal_metrics.dart';

/// As linhas do terminal já desenhadas: cada uma vira uma figura quando muda,
/// e as que não mudaram só são repostas, sem medir texto de novo.
class TerminalLinePictures {
  final _cache = <int, (TerminalLine, ui.Picture)>{};

  ui.Picture of(
    int row,
    TerminalLine line,
    TerminalMetrics metrics,
    Size size,
  ) {
    final hit = _cache[row];
    if (hit != null && identical(hit.$1, line)) return hit.$2;
    hit?.$2.dispose();
    final recorder = ui.PictureRecorder();
    TerminalLinePainter(
      line: line,
      metrics: metrics,
    ).paint(Canvas(recorder), size);
    final picture = recorder.endRecording();
    _cache[row] = (line, picture);
    return picture;
  }

  /// A figura guardada da linha [row], para o teste ver quem foi regravado.
  @visibleForTesting
  ui.Picture? pictureAt(int row) => _cache[row]?.$2;

  /// A grade encolheu: as linhas de baixo saem.
  void trim(int rows) {
    final gone = _cache.keys.where((row) => row >= rows).toList();
    for (final row in gone) {
      _cache.remove(row)?.$2.dispose();
    }
  }

  void dispose() {
    for (final (_, picture) in _cache.values) {
      picture.dispose();
    }
    _cache.clear();
  }
}

/// O terminal inteiro numa camada só. Uma camada por linha (o
/// `RepaintBoundary` de cada uma) deixava o motor guardar uma imagem por linha
/// na memória de vídeo — com o zoom do canvas, uma por escala; no Mac, uns
/// 9 MB por terminal. Agora a linha que muda regrava só a figura dela, e a
/// camada repõe as figuras. Quem manda repintar é o `TerminalRepaint`, não
/// cada linha: fora da vista ou com o zoom afastado, a tela espera (decisão 57).
class TerminalGridPainter extends CustomPainter {
  TerminalGridPainter({
    required this.lines,
    required Listenable repaint,
    required this.metrics,
    required this.pictures,
    required this.columns,
  }) : super(repaint: repaint);

  final List<ValueListenable<TerminalLine>> lines;
  final TerminalMetrics metrics;
  final TerminalLinePictures pictures;
  final int columns;

  @override
  void paint(Canvas canvas, Size size) {
    pictures.trim(lines.length);
    final row = Size(columns * metrics.cellWidth, metrics.cellHeight);
    for (var i = 0; i < lines.length; i++) {
      canvas
        ..save()
        ..translate(0, i * metrics.cellHeight)
        ..drawPicture(pictures.of(i, lines[i].value, metrics, row))
        ..restore();
    }
  }

  @override
  bool shouldRepaint(TerminalGridPainter old) =>
      !identical(old.lines, lines) ||
      old.metrics != metrics ||
      old.columns != columns;
}
