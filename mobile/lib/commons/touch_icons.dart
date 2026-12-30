import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';

/// Os ícones que só o celular usa.
abstract final class TouchIcons {
  static const home = EgIconData('home', [
    EgPath('M2.5 7.5L8 2.75l5.5 4.75M4 6.5v6.75h8V6.5'),
  ]);
  static const library = EgIconData('library', [
    EgPath(
      'M2 3h2.75v10.25H2zM6 3h2.75v10.25H6zM10.2 4.1l2.4-.65 2.4 9.2-2.4.65z'
      'M1.5 13.25h8',
    ),
  ]);
  static const nodes = EgIconData('nodes', [
    EgRect(1.75, 2.75, 5.5, 4.5, 1),
    EgRect(8.75, 8.75, 5.5, 4.5, 1),
    EgPath('M7.25 5h1.5a2 2 0 0 1 2 2v1.75'),
  ]);
  static const laptop = EgIconData('laptop', [
    EgRect(2.75, 3, 10.5, 7.5, 1.25),
    EgPath('M1.5 13h13'),
  ]);
}
