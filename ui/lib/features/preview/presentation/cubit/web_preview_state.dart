part of 'web_preview_cubit.dart';

/// A prévia web de uma aba: o que a página conta ([WebPreviewValue]) e o
/// agente que a barra promete seguir.
sealed class WebPreviewState {
  const WebPreviewState({
    required this.url,
    this.page,
    this.console = const [],
    this.reloaded,
    this.agent,
    this.profileId,
  });

  final String url;
  final WebPageState? page;
  final List<ConsoleEntry> console;
  final ({DateTime at, String? file})? reloaded;
  final String? agent;

  /// O perfil do navegador em que a página abriu; nulo antes dela.
  final String? profileId;

  int get warnings => console.where((e) => e.level == ConsoleLevel.warn).length;
  int get errors => console.where((e) => e.level == ConsoleLevel.error).length;

  /// O endereço que a barra mostra: onde a página está, senão o da aba.
  String get shownUrl => switch (page?.url) {
    final at? when at.isNotEmpty => at,
    _ => url,
  };
}

/// Navegando.
final class WebBrowsing extends WebPreviewState {
  const WebBrowsing({
    required super.url,
    super.page,
    super.console,
    super.reloaded,
    super.agent,
    super.profileId,
  });
}

/// "Escolher elemento" ligado: o realce segue o mouse na página.
final class WebPicking extends WebPreviewState {
  const WebPicking({
    required super.url,
    super.page,
    super.console,
    super.reloaded,
    super.agent,
    super.profileId,
  });
}

/// Um elemento escolhido, com o menu Citar / Mandar / Abrir.
final class WebPicked extends WebPreviewState {
  const WebPicked(
    this.element, {
    required super.url,
    super.page,
    super.console,
    super.reloaded,
    super.agent,
    super.profileId,
  });

  final PickedElement element;
}
