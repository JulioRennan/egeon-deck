import 'package:flutter/widgets.dart';

/// O dragão da seção e o ovo de quem ainda não tem um Duo: os únicos ícones
/// coloridos dos menus (decisão 148).
class DuoEmblem extends StatelessWidget {
  const DuoEmblem.section({this.size = 22, super.key})
    : _asset = 'assets/menu/duos.png';

  const DuoEmblem.egg({this.size = 28, super.key})
    : _asset = 'assets/menu/ovo.png';

  final double size;
  final String _asset;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Image.asset(
      _asset,
      package: 'egeon_ds',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
    ),
  );
}
