import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../../../commons/utils/path_names.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/info_pill.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/image_viewer.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/chat_block.dart';

/// As imagens de uma mensagem sua, acima do texto, como no mensageiro: uma
/// ocupa a largura do balão, várias vão em grade de duas colunas (sobrando uma,
/// a primeira pega a linha inteira). A que não abre — apagada, formato que o
/// Flutter não lê — e a que veio sem caminho ficam na pastilha.
class MessageImages extends StatefulWidget {
  const MessageImages({
    required this.paths,
    required this.count,
    required this.below,
    super.key,
  });

  final List<String> paths;

  /// Quantas imagens a mensagem tem, com ou sem caminho.
  final int count;

  /// Há texto embaixo.
  final bool below;

  /// As alturas são fixas para a conversa não pular quando a imagem carrega.
  static const singleHeight = 240.0;
  static const tileHeight = 140.0;
  static const gap = EgeonSpace.s1;

  @override
  State<MessageImages> createState() => _MessageImagesState();
}

class _MessageImagesState extends State<MessageImages> {
  /// O disco se consulta uma vez por caminho, não a cada build: a conversa
  /// reconstrói os balões enquanto o turno chega. Olhar ao montar, e não só
  /// esperar o `errorBuilder`, faz o balão que volta à tela nascer já na
  /// altura certa.
  final _exists = <String, bool>{};

  /// As que existem no disco mas não decodificaram.
  final _broken = <String>{};

  bool _shows(String path) =>
      !_broken.contains(path) &&
      _exists.putIfAbsent(path, () => File(path).existsSync());

  void _fail(String path) {
    if (_broken.contains(path)) return;
    // O `errorBuilder` roda no meio do build: a troca fica para depois dele.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _broken.add(path));
    });
  }

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final path in widget.paths)
        if (_shows(path)) path,
    ];
    final rest = widget.count - shown.length;
    if (shown.isEmpty && rest <= 0) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: widget.below ? EgeonSpace.s2 : 0),
      // A largura é a que o balão der: é por ela que se decodifica.
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: MessageImages.gap,
          children: [
            ..._grid(shown, box.maxWidth),
            if (rest > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: InfoPill(
                  PromptBlock.labelOfImages(rest)!,
                  icon: EgIcons.paperclip,
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _grid(List<String> shown, double full) {
    final half = (full - MessageImages.gap) / 2;
    // Por posição, não por caminho: a mesma imagem duas vezes é um arquivo só.
    Widget tile(int i, {required double height, required double width}) =>
        _Thumbnail(
          key: ValueKey('message-image-$i'),
          path: shown[i],
          height: height,
          width: width,
          onError: () => _fail(shown[i]),
        );
    if (shown.length == 1) {
      return [tile(0, height: MessageImages.singleHeight, width: full)];
    }
    final odd = shown.length.isOdd;
    return [
      if (odd) tile(0, height: MessageImages.tileHeight, width: full),
      for (var i = odd ? 1 : 0; i + 1 < shown.length; i += 2)
        Row(
          children: [
            Expanded(
              child: tile(i, height: MessageImages.tileHeight, width: half),
            ),
            const SizedBox(width: MessageImages.gap),
            Expanded(
              child: tile(i + 1, height: MessageImages.tileHeight, width: half),
            ),
          ],
        ),
    ];
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    required this.path,
    required this.height,
    required this.width,
    required this.onError,
    super.key,
  });

  final String path;
  final double height;
  final double width;
  final VoidCallback onError;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final shape = BorderRadius.circular(EgeonRadius.md);
    final name = lastPathComponent(path);
    return Pressable(
      onPressed: () => showImageViewer(context, path),
      semanticLabel: 'Abrir a imagem $name',
      builder: (context, s) => Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: c.graphite, borderRadius: shape),
        foregroundDecoration: BoxDecoration(
          borderRadius: shape,
          border: Border.all(color: s.hovered ? c.lineHover : c.line),
        ),
        child: Image.file(
          File(path),
          width: double.infinity,
          height: height,
          fit: BoxFit.cover,
          cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
          gaplessPlayback: true,
          errorBuilder: (_, _, _) {
            onError();
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}
