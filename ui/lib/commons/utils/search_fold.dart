const _accented = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
const _plain = 'aaaaaeeeeiiiiooooouuuucn';

/// O texto como a busca o compara: sem maiúsculas e sem acento, para
/// "analise" achar "Análise".
String searchFold(String text) {
  final out = StringBuffer();
  for (final char in text.trim().toLowerCase().split('')) {
    final at = _accented.indexOf(char);
    out.write(at < 0 ? char : _plain[at]);
  }
  return out.toString();
}
