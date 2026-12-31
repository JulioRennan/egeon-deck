import 'dart:io';

import 'package:egeon_deck/commons/widgets/eg/icon_set.dart';

/// Os ícones do app, que o `main` carrega antes do primeiro quadro.
void useAppIcons() => EgIconSet.use(File(iconsFile).readAsStringSync());

/// O `icons.json` do design system, a partir de `ui/`.
const iconsFile = '../${EgIconSet.asset}';
