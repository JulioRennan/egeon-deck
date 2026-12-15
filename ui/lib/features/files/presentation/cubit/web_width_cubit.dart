import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../theme/egeon_preview.dart';

/// A largura em que a prévia web mostra a página: a do painel, a de tablet
/// ou a de celular.
enum WebWidth {
  desktop(null, 'Computador'),
  tablet(EgeonPreviewSize.tablet, 'Tablet 768'),
  phone(EgeonPreviewSize.phone, 'Celular 390');

  const WebWidth(this.pixels, this.label);

  /// Nulo é a largura toda.
  final double? pixels;
  final String label;
}

class WebWidthCubit extends Cubit<WebWidth> {
  WebWidthCubit() : super(WebWidth.desktop);

  void pick(WebWidth width) => emit(width);
}
