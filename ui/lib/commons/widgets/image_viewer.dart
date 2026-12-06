import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_tokens.dart';
import '../../theme/egeon_type.dart';
import '../utils/path_names.dart';
import 'eg/eg_icon.dart';
import 'eg/icon_button.dart';
import 'eg/layer.dart';

/// A imagem inteira sobre a tela, dentro do app: Esc, o ✕ e o clique fora dela
/// fecham.
Layer showImageViewer(BuildContext context, String path) => showLayer(
  context,
  barrierColor: context.eg.scrim,
  builder: (context, layer) => LayerEntrance(
    duration: EgeonMotion.base,
    child: _ImageViewer(path: path, onClose: layer.close),
  ),
);

class _ImageViewer extends StatelessWidget {
  const _ImageViewer({required this.path, required this.onClose});

  final String path;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final window = MediaQuery.sizeOf(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final name = lastPathComponent(path);
    // Sem fundo próprio: o que não é a imagem nem o ✕ deixa o clique chegar à
    // barreira da camada, que fecha.
    return SizedBox.expand(
      child: Stack(
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.all(EgeonSpace.s12),
              child: Image(
                key: const ValueKey('image-viewer'),
                // Nunca decodifica mais que a janela mostra.
                image: ResizeImage(
                  FileImage(File(path)),
                  width: (window.width * ratio).ceil(),
                  height: (window.height * ratio).ceil(),
                  policy: ResizeImagePolicy.fit,
                ),
                fit: BoxFit.contain,
                semanticLabel: name,
                errorBuilder: (_, _, _) => Text(
                  name,
                  style: EgeonType.body.copyWith(
                    color: c.textSecondary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: EgeonSpace.s3,
            right: EgeonSpace.s3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.carbon,
                borderRadius: BorderRadius.circular(EgeonRadius.md),
              ),
              child: IconButton(
                key: const ValueKey('image-viewer-close'),
                icon: EgIcons.x,
                tooltip: 'Fechar',
                shortcut: 'Esc',
                onPressed: onClose,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
