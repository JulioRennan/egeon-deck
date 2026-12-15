part of 'web_preview_cubit.dart';

enum ConsoleLevel { warn, error }

/// Um aviso ou erro do console da página.
class ConsoleEntry {
  const ConsoleEntry({
    required this.level,
    required this.text,
    required this.at,
  });

  final ConsoleLevel level;
  final String text;
  final DateTime at;
}

/// O elemento escolhido na página: `div.free-shipping`, o seletor, o
/// `outerHTML` cortado e, quando a página diz, o arquivo e a linha de onde
/// ele veio (relativo à raiz da bancada).
class PickedElement {
  const PickedElement({
    required this.label,
    required this.selector,
    required this.html,
    this.file,
    this.line,
  });

  factory PickedElement.fromMessage(
    Map<String, Object?> message, {
    String root = '',
  }) {
    final raw = message['file'] as String?;
    return PickedElement(
      label: message['label'] as String? ?? message['tag'] as String? ?? '?',
      selector: message['selector'] as String? ?? '',
      html: message['html'] as String? ?? '',
      file: raw == null ? null : _inBench(raw, root),
      line: (message['line'] as num?)?.toInt(),
    );
  }

  final String label;
  final String selector;
  final String html;
  final String? file;
  final int? line;

  /// `Banner.tsx:12`, ou nulo sem arquivo.
  String? get source {
    final file = this.file;
    if (file == null) return null;
    final name = file.split('/').last;
    return line == null ? name : '$name:$line';
  }

  /// `div.free-shipping · Banner.tsx:12`.
  String get title => source == null ? label : '$label · $source';

  /// A citação do elemento no `chat_send`: as linhas do arquivo com o HTML
  /// junto, ou, sem arquivo, o seletor e o HTML.
  MessageQuote get quote => switch (file) {
    final path? => MessageQuote(
      path: path,
      from: line,
      to: line,
      label: source,
      snippet: html,
      language: 'html',
    ),
    null => MessageQuote(
      label: '$label · html',
      snippet: '$selector\n$html',
      language: 'html',
    ),
  };

  /// O caminho que o React e os plugins dão é absoluto (ou com `./`): vale o
  /// relativo à bancada; fora dela, nenhum (não há o que abrir).
  static String? _inBench(String raw, String root) {
    var path = raw.startsWith('file://') ? Uri.parse(raw).path : raw;
    if (path.startsWith('./')) path = path.substring(2);
    if (!path.startsWith('/')) return path;
    if (root.isEmpty) return null;
    final base = root.endsWith('/') ? root : '$root/';
    return path.startsWith(base) ? path.substring(base.length) : null;
  }
}

enum _Situation { browsing, picking }

/// A prévia web: a página ([page], nula antes de ela dizer onde está), o
/// console desde a última carga, a última recarga automática e o agente que
/// a barra promete seguir.
sealed class WebPreviewState {
  const WebPreviewState({
    required this.url,
    this.page,
    this.console = const [],
    this.reloaded,
    this.agent,
  });

  final String url;
  final WebPageState? page;
  final List<ConsoleEntry> console;
  final ({DateTime at, String? file})? reloaded;
  final String? agent;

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
  });

  final PickedElement element;
}
