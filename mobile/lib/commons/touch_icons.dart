import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';

/// Os ícones que o computador não tem no `EgIcons`. O desenho deles, como o de
/// todos, está no `icons.json` do design system.
abstract final class TouchIcons {
  /// A cabana.
  static const home = EgIconData('home', []);

  /// O grimório: componentes, templates e skills juntos.
  static const library = EgIconData('library', []);

  /// A mesa com o martelo.
  static const benches = EgIconData('benches', []);

  /// O modo Canvas: dois cartões e a ligação entre eles.
  static const nodes = EgIconData('view-canvas', []);
  static const laptop = EgIconData('laptop', []);
}
