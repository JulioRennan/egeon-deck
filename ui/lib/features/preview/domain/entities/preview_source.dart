/// O que a prévia mostra, pela aba que a abriu: `preview:<caminho>` é um
/// arquivo da bancada (o `.html` vira página; o resto, markdown), e o resto é
/// um endereço.
sealed class PreviewSource {
  const PreviewSource();

  factory PreviewSource.of(String tab) {
    if (tab.startsWith(prefix)) {
      final path = tab.substring(prefix.length);
      return isHtml(path) ? PreviewHtml(path) : PreviewMarkdown(path);
    }
    return PreviewUrl(tab);
  }

  static const prefix = 'preview:';

  static bool isHtml(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.html') || lower.endsWith('.htm');
  }

  /// A aba de prévia de [path].
  static String tabOf(String path) => '$prefix$path';

  /// A aba nova do `> Abrir prévia web`: a barra abre com o foco.
  static const blankWeb = 'http://localhost/';

  /// "localhost:5173/checkout": o endereço sem o esquema.
  static String webTitle(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    final port = uri.hasPort ? ':${uri.port}' : '';
    final path = uri.path == '/' ? '' : uri.path;
    return '${uri.host}$port$path';
  }

  /// O nome curto da aba: o arquivo, ou o endereço.
  String get title => switch (this) {
    PreviewMarkdown(:final path) ||
    PreviewHtml(:final path) => path.split('/').last,
    PreviewUrl(:final url) => webTitle(url),
  };
}

final class PreviewMarkdown extends PreviewSource {
  const PreviewMarkdown(this.path);
  final String path;
}

final class PreviewHtml extends PreviewSource {
  const PreviewHtml(this.path);
  final String path;
}

final class PreviewUrl extends PreviewSource {
  const PreviewUrl(this.url);
  final String url;
}
