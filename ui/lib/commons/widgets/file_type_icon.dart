import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/egeon_tokens.dart';
import '../utils/file_icon_theme.dart';

/// O ícone colorido de um arquivo ou pasta pelo nome (decisão 97), no estilo
/// da extensão Material Icon Theme do VS Code. Só este arquivo importa o
/// `flutter_svg`.
class FileTypeIcon extends StatelessWidget {
  const FileTypeIcon(
    this.path, {
    this.folder = false,
    this.open = false,
    this.size = EgeonSize.iconSm,
    super.key,
  });

  /// O caminho ou só o nome; vale o último segmento.
  final String path;
  final bool folder;

  /// Pasta aberta na árvore.
  final bool open;
  final double size;

  static const _manifest = 'assets/file_icons/manifest.json';
  static FileIconTheme? _theme;
  static Future<FileIconTheme>? _loading;

  /// Lê o manifesto uma vez; chamar ao abrir o app evita o primeiro quadro
  /// sem ícone.
  static Future<FileIconTheme> load([AssetBundle? bundle]) =>
      _loading ??= () async {
        // O cache de SVG já lido do flutter_svg guarda 100; a árvore de um
        // projeto passa disso em tipos de arquivo e pasta.
        svg.cache.maximumSize = 400;
        final raw = await (bundle ?? rootBundle).loadString(_manifest);
        return _theme = FileIconTheme.fromMap(
          jsonDecode(raw) as Map<String, Object?>,
        );
      }();

  /// O nome do SVG que este ícone desenha; nulo até o manifesto chegar.
  String? get icon => _theme?.iconFor(path, folder: folder, open: open);

  @override
  Widget build(BuildContext context) {
    if (_theme == null) {
      return FutureBuilder(
        future: load(),
        builder: (context, _) =>
            _theme == null ? SizedBox.square(dimension: size) : _picture(),
      );
    }
    return _picture();
  }

  Widget _picture() => SvgPicture.asset(
    'assets/file_icons/icons/$icon.svg',
    key: ValueKey('file-icon-$icon'),
    width: size,
    height: size,
    excludeFromSemantics: true,
    placeholderBuilder: (_) => SizedBox.square(
      key: const ValueKey('file-icon-loading'),
      dimension: size,
    ),
  );
}
