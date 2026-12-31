import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../commons/widgets/eg/icon_set.dart';
import 'egeon_paths.dart';

/// Lê os ícones do app antes do primeiro quadro, com o `icons.json` da pasta
/// de dados por cima, quando existe: é como trocar os ícones sem recompilar
/// (decisão 139).
Future<void> loadIcons(EgeonPaths paths) async {
  final file = File('${paths.home}${Platform.pathSeparator}icons.json');
  void refused(Object error) =>
      debugPrint('ícones: ${file.path} não vale, fica o de fábrica ($error)');
  String? custom;
  try {
    if (file.existsSync()) custom = file.readAsStringSync();
  } on Object catch (error) {
    refused(error);
  }
  await EgIconSet.load(custom: custom, onInvalid: refused);
}
