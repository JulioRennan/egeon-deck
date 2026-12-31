import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../../../commons/utils/path_names.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/image_viewer.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import 'duo_parts.dart';

/// Os formatos que o core aceita.
const _kinds = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'heic'};

bool isDuoPhoto(String path) =>
    _kinds.contains(path.split('.').last.toLowerCase());

/// As fotos de uma fala sua.
class DuoPhotos extends StatelessWidget {
  const DuoPhotos(this.paths, {super.key});

  final List<String> paths;

  static const side = 132.0;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    spacing: EgeonSpace.s2,
    runSpacing: EgeonSpace.s2,
    children: [
      for (final (i, path) in paths.indexed)
        _Photo(key: ValueKey('duo-photo-$i'), path: path, side: side),
    ],
  );
}

/// As que vão com a próxima fala; o × tira.
class DuoPhotoDrafts extends StatelessWidget {
  const DuoPhotoDrafts({
    required this.paths,
    required this.onRemove,
    super.key,
  });

  final List<String> paths;
  final ValueChanged<String> onRemove;

  static const side = 64.0;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: EgeonSpace.s2,
    runSpacing: EgeonSpace.s2,
    children: [
      for (final path in paths)
        Stack(
          key: ValueKey('duo-photo-draft-$path'),
          children: [
            _Photo(path: path, side: side),
            Positioned(
              top: EgeonSpace.s1,
              right: EgeonSpace.s1,
              child: Pressable(
                key: ValueKey('duo-photo-remove-$path'),
                onPressed: () => onRemove(path),
                semanticLabel: 'Tirar ${lastPathComponent(path)}',
                builder: (context, s) => Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: s.hovered
                        ? context.eg.steelActive
                        : context.eg.scrim,
                  ),
                  child: EgIcon.scaled(
                    EgIcons.x,
                    dimension: 10,
                    color: context.eg.textPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
    ],
  );
}

class _Photo extends StatelessWidget {
  const _Photo({required this.path, required this.side, super.key});

  final String path;
  final double side;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final shape = BorderRadius.circular(EgeonRadius.md);
    final name = lastPathComponent(path);
    return Pressable(
      onPressed: () => showImageViewer(context, path),
      semanticLabel: 'Abrir a foto $name',
      builder: (context, s) => Container(
        width: side,
        height: side,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: c.obsidian, borderRadius: shape),
        foregroundDecoration: BoxDecoration(
          borderRadius: shape,
          border: Border.all(color: s.hovered ? c.lineHover : c.line),
        ),
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          cacheWidth: (side * MediaQuery.devicePixelRatioOf(context)).ceil(),
          gaplessPlayback: true,
          // Apagada, ou num formato que o Flutter não lê: fica o nome.
          errorBuilder: (context, _, _) => Padding(
            padding: const EdgeInsets.all(6),
            child: Text(
              name,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: duoSmall(context),
            ),
          ),
        ),
      ),
    );
  }
}
