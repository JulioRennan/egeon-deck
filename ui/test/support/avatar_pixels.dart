import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:egeon_deck/commons/utils/pixel_motion/avatar_rigs.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/pixel_sprite.dart';

/// Os pixels de um PNG de 128×128 dos assets.
Future<PixelSprite> readSprite(String name, {String folder = 'avatars'}) async {
  final file = await File(
    '../packages/egeon_ds/assets/$folder/$name.png',
  ).readAsBytes();
  final codec = await ui.instantiateImageCodec(file);
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData();
  image.dispose();
  codec.dispose();
  return PixelSprite(
    Uint8List.sublistView(data!),
    rig: avatarRigs[name] ?? const SpriteRig(),
  );
}
