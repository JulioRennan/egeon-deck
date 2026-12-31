import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_face.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_rigs.dart';

/// Um rosto do Duo direto do PNG dos assets.
Future<DuoFace> readDuoFace(String id) async {
  final file = await File('../packages/egeon_ds/assets/duos/$id.png')
      .readAsBytes();
  final codec = await ui.instantiateImageCodec(file);
  final image = (await codec.getNextFrame()).image;
  if (image.width != 92 || image.height != 92 * 4) {
    throw StateError('$id tem ${image.width}×${image.height}, não 92×368');
  }
  final data = Uint8List.sublistView((await image.toByteData())!);
  image.dispose();
  codec.dispose();
  const size = 92 * 92 * 4;
  Uint8List layer(int n) =>
      Uint8List.sublistView(data, size * n, size * (n + 1));
  return DuoFace(
    id: id,
    body: layer(0),
    held: layer(1),
    eyes: layer(2),
    mouth: layer(3),
    rig: duoRigs[id]!,
  );
}

/// As partes uma sobre a outra: o que o retrato parado mostra.
Uint8List duoPortrait(DuoFace face) {
  final out = Uint8List(92 * 92 * 4);
  for (final part in [face.body, face.held, face.eyes, face.mouth]) {
    for (var at = 0; at < out.length; at += 4) {
      if (part[at + 3] != 0) out.setRange(at, at + 4, part, at);
    }
  }
  return out;
}
