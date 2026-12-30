import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:flutter/widgets.dart';

/// Abre [page] por cima. A rota do iOS, para a volta com o dedo na borda.
Future<T?> push<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push(CupertinoPageRoute<T>(builder: (_) => page));

/// Troca a tela de cima por [page].
Future<void> swap(BuildContext context, Widget page) =>
    Navigator.of(context)
        .pushReplacement(CupertinoPageRoute<void>(builder: (_) => page));
