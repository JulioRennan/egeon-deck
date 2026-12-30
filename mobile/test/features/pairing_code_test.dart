import 'package:egeon_mobile/core/domain/entities/pairing_code.dart';
import 'package:flutter_test/flutter_test.dart';

final _key = 'A' * 43;

String _link({
  String relay = 'wss://relay.teste',
  String version = '1',
  String? secret,
}) =>
    'egeon://pair?v=$version&r=${Uri.encodeComponent(relay)}&h=$_key&k=$_key'
    '&s=${secret ?? _key}&n=Mac%20do%20ateli%C3%AA';

void main() {
  test('lê o código, com espaço em volta e acento no nome', () {
    final code = PairingCode.tryParse('  ${_link()}\n')!;
    expect(code.relay, 'wss://relay.teste');
    expect(code.computer, 'Mac do ateliê');
  });

  test('recusa o que não é um código que esta versão lê', () {
    for (final text in [
      '',
      'https://exemplo.com',
      'egeon://outra?v=1',
      _link(version: '2'),
      _link(secret: 'curto'),
    ]) {
      expect(PairingCode.tryParse(text), isNull, reason: text);
    }
  });

  test('sem TLS, só o relay desta máquina', () {
    expect(PairingCode.tryParse(_link(relay: 'ws://relay.teste')), isNull);
    expect(
      PairingCode.tryParse(_link(relay: 'ws://127.0.0.1:8787')),
      isNotNull,
    );
  });
}
