/// O que o QR (ou o link dele) do computador diz.
class PairingCode {
  const PairingCode({
    required this.relay,
    required this.room,
    required this.key,
    required this.secret,
    required this.computer,
  });

  final String relay;

  /// A chave pública do computador no relay.
  final String room;

  /// A chave pública dele no Noise.
  final String key;

  /// De uso único, vale 2 minutos.
  final String secret;
  final String computer;

  /// O relay de desenvolvimento, dentro do computador.
  bool get isRelayInside => !relay.startsWith('wss:');

  /// Nulo quando o texto não é um código do Egeon que esta versão lê.
  static PairingCode? tryParse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != 'egeon' || uri.host != 'pair') return null;
    final field = uri.queryParameters;
    final relay = field['r'] ?? '';
    if (field['v'] != '1' || !_isRelay(relay)) return null;
    for (final name in ['h', 'k', 's']) {
      if (!_key.hasMatch(field[name] ?? '')) return null;
    }
    return PairingCode(
      relay: relay,
      room: field['h']!,
      key: field['k']!,
      secret: field['s']!,
      computer: field['n'] ?? '',
    );
  }

  /// 32 bytes em base64url.
  static final _key = RegExp(r'^[A-Za-z0-9_-]{43}$');

  /// Sem TLS, só nesta máquina: é o relay de desenvolvimento.
  static bool _isRelay(String text) {
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) return false;
    return switch (uri.scheme) {
      'wss' => true,
      'ws' => uri.host == '127.0.0.1' || uri.host == 'localhost',
      _ => false,
    };
  }
}
