import '../../../theme/egeon_colors.dart';
import '../../../theme/egeon_preview.dart';
import '../web_inspector_script.dart';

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
/// ele veio (relativo à raiz que a prévia conhece).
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
      file: raw == null ? null : _inRoot(raw, root),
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

  /// O caminho que o React e os plugins dão é absoluto (ou com `./`): vale o
  /// relativo à raiz; fora dela, nenhum (não há o que abrir).
  static String? _inRoot(String raw, String root) {
    var path = raw.startsWith('file://') ? Uri.parse(raw).path : raw;
    if (path.startsWith('./')) path = path.substring(2);
    if (!path.startsWith('/')) return path;
    if (root.isEmpty) return null;
    final base = root.endsWith('/') ? root : '$root/';
    return path.startsWith(base) ? path.substring(base.length) : null;
  }
}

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

/// O script que a prévia põe em toda página (console e "escolher elemento"),
/// nas cores do tema (decisão 98).
String webPreviewScript(EgeonColors c) => webInspectorScript(
  outline: cssColor(c.pickLabel),
  label: cssColor(c.pickLabel),
  labelText: cssColor(c.pickLabelText),
  veil: cssColor(c.pickVeil),
);

/// O que se escreveu na barra, como endereço: `localhost:5173` vira
/// `http://localhost:5173`, e `claude.ai/…` ou `figma.com/…`, `https://`
/// (o servidor da máquina e da rede local não tem certificado); texto sem cara
/// de endereço, `null`.
String? normalizeUrl(String typed) {
  final text = typed.trim();
  if (text.isEmpty || text.contains(' ')) return null;
  final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(text);
  var withScheme = hasScheme ? text : 'http://$text';
  final uri = Uri.tryParse(withScheme);
  if (uri == null || uri.host.isEmpty) return null;
  if (!(uri.isScheme('http') || uri.isScheme('https'))) return null;
  if (!hasScheme && !_isLocalHost(uri.host)) withScheme = 'https://$text';
  return withScheme;
}

/// O endereço é desta máquina: no celular, a do computador.
bool isLoopback(String url) {
  final host = (Uri.tryParse(url)?.host ?? '').toLowerCase();
  return host == 'localhost' ||
      host.endsWith('.localhost') ||
      host == '127.0.0.1' ||
      host == '0.0.0.0' ||
      host == '::1' ||
      host == '[::1]';
}

bool _isLocalHost(String host) {
  final h = host.toLowerCase();
  if (h == 'localhost' || h.endsWith('.localhost') || h.endsWith('.local')) {
    return true;
  }
  if (h == '::1' || h == '[::1]' || h == '0.0.0.0') return true;
  final ip = h.split('.').map(int.tryParse).toList();
  if (ip.length != 4 || ip.contains(null)) return false;
  final [a!, b!, _, _] = ip;
  return a == 127 ||
      a == 10 ||
      (a == 192 && b == 168) ||
      (a == 172 && b >= 16 && b <= 31);
}
