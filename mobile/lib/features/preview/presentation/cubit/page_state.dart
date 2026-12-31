part of 'page_cubit.dart';

/// Uma página web da prévia.
sealed class PageState {
  const PageState({this.last, this.wide = false});

  /// Quem gravou por último na bancada: é por ele que a página recarrega.
  final PreviewTouch? last;

  /// Mostra a página na largura do computador.
  final bool wide;
}

/// A página ainda não nasceu, ou o computador ainda não disse onde ela está.
final class PageOpening extends PageState {
  const PageOpening({super.last, super.wide});
}

/// Não há como abrir, e por quê.
final class PageRefused extends PageState {
  const PageRefused(this.why, {super.last, super.wide});

  final String why;
}

/// O endereço não respondeu; [local] é um servidor do computador.
final class PageFailed extends PageState {
  const PageFailed(this.address, {required this.local, super.last, super.wide});

  final String address;
  final bool local;
}

final class PageShown extends PageState {
  const PageShown(this.surface, this.page, {super.last, super.wide});

  final WebSurfaceController surface;
  final WebPreviewValue page;
}
