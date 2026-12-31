import 'dart:typed_data';

/// Onde ficam as partes de um rosto, na grade de 92.
class DuoRig {
  const DuoRig({
    required this.eyes,
    required this.mouths,
    required this.neck,
    required this.paw,
    this.sleeve,
    this.crown,
    this.shoulder = 19,
    this.lift = 0,
  });

  /// Um par por cabeça: x, y, largura e altura.
  final List<(int, int, int, int)> eyes;
  final List<(int, int)> mouths;

  /// A linha até onde vai a cabeça.
  final int neck;

  /// De onde sai a cor da pata e a da manga. Sem manga, o braço é da pata.
  final (int, int) paw;
  final (int, int)? sleeve;

  /// O alto da cabeça, quando o primeiro pixel é um chifre ou uma chama.
  final int? crown;

  final int shoulder;

  /// Quanto os baixinhos sobem no banquinho para aparecer atrás do balcão.
  final int lift;

  int get middle {
    final (a, b) = (eyes.first, eyes[1]);
    return (a.$1 + b.$1 + b.$3) ~/ 2;
  }
}

/// Um rosto desmontado: o corpo sem o que ele segura e sem os traços, e cada
/// parte à parte. São os pixels do retrato; juntos, refazem a imagem parada.
class DuoFace {
  DuoFace({
    required this.id,
    required this.body,
    required this.held,
    required this.eyes,
    required this.mouth,
    required this.rig,
  });

  final String id;
  final Uint8List body, held, eyes, mouth;
  final DuoRig rig;

  late final int paw = _color(rig.paw);
  late final int sleeve = rig.sleeve == null ? paw : _color(rig.sleeve!);

  late final int crown = rig.crown ?? _firstRow(rig.middle);

  /// Quanto a cabeça avança para o lado [sign] na altura dos olhos. Asa e juba
  /// passam disso: a mão ficaria longe demais do rosto.
  int cheek(int sign) {
    final (_, y, _, h) = rig.eyes.first;
    var far = 12;
    while (far < 24 &&
        body[((y + h) * 92 + rig.middle + sign * (far + 1)) * 4 + 3] != 0) {
      far++;
    }
    return far;
  }

  int _color((int, int) spot) {
    final (x, y) = spot;
    for (final part in [held, body]) {
      var (r, g, b, n) = (0, 0, 0, 0);
      for (var j = y - 1; j <= y + 1; j++) {
        for (var i = x - 1; i <= x + 1; i++) {
          final at = (j * 92 + i) * 4;
          if (part[at + 3] == 0) continue;
          r += part[at];
          g += part[at + 1];
          b += part[at + 2];
          n++;
        }
      }
      if (n > 4) return (r ~/ n) << 16 | (g ~/ n) << 8 | (b ~/ n);
    }
    return 0;
  }

  int _firstRow(int x) {
    for (var y = 0; y < 92; y++) {
      if (body[(y * 92 + x) * 4 + 3] != 0) return y;
    }
    return 0;
  }
}
