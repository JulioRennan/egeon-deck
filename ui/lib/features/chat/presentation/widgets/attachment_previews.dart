import '../../../../commons/widgets/file_type_icon.dart';

import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../../../commons/utils/path_names.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// Os anexos acima do campo do composer, como no WhatsApp: imagem vira
/// miniatura, o resto um chip com o nome; o ✕ do canto tira.
class AttachmentPreviews extends StatelessWidget {
  const AttachmentPreviews({
    required this.paths,
    required this.onRemove,
    super.key,
  });

  final List<String> paths;
  final ValueChanged<String> onRemove;

  static const size = 64.0;

  static const _images = {
    'png',
    'jpg',
    'jpeg',
    'gif',
    'webp',
    'heic',
    'bmp',
    'tif',
    'tiff',
  };

  static bool isImage(String path) =>
      _images.contains(path.split('.').last.toLowerCase());

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: EgeonSpace.s2),
    child: SizedBox(
      height: size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: paths.length,
        separatorBuilder: (_, _) => const SizedBox(width: EgeonSpace.s2),
        itemBuilder: (context, i) => _Preview(
          key: ValueKey('attachment-${paths[i]}'),
          path: paths[i],
          onRemove: () => onRemove(paths[i]),
        ),
      ),
    ),
  );
}

class _Preview extends StatelessWidget {
  const _Preview({required this.path, required this.onRemove, super.key});

  final String path;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final shape = BorderRadius.circular(EgeonRadius.md);
    final name = lastPathComponent(path);
    final chip = _Chip(name: name);
    return Stack(
      children: [
        Container(
          height: AttachmentPreviews.size,
          constraints: BoxConstraints(
            minWidth: AttachmentPreviews.size,
            maxWidth: AttachmentPreviews.isImage(path)
                ? AttachmentPreviews.size
                : 200,
          ),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: c.obsidian, borderRadius: shape),
          foregroundDecoration: BoxDecoration(
            borderRadius: shape,
            border: Border.all(color: c.line),
          ),
          child: AttachmentPreviews.isImage(path)
              ? Image.file(
                  File(path),
                  width: AttachmentPreviews.size,
                  height: AttachmentPreviews.size,
                  fit: BoxFit.cover,
                  semanticLabel: name,
                  // Imagem que não abre (apagada, formato que o Flutter não
                  // lê, como HEIC) ainda é anexo: mostra o nome.
                  errorBuilder: (_, _, _) => chip,
                )
              : chip,
        ),
        Positioned(
          top: EgeonSpace.s1,
          right: EgeonSpace.s1,
          child: Pressable(
            key: ValueKey('attachment-remove-$path'),
            onPressed: onRemove,
            semanticLabel: 'Tirar $name',
            builder: (context, s) => Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: s.hovered ? c.steelActive : c.scrim,
              ),
              child: EgIcon.scaled(
                EgIcons.x,
                dimension: 10,
                color: c.textPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// O arquivo que não é imagem: ícone e nome.
class _Chip extends StatelessWidget {
  const _Chip({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s3,
        EgeonSpace.s2,
        EgeonSpace.s8,
        EgeonSpace.s2,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FileTypeIcon(name, size: EgeonSize.icon),
          const SizedBox(width: EgeonSpace.s2),
          Flexible(
            child: Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.caption.copyWith(
                color: c.textSecondary,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
