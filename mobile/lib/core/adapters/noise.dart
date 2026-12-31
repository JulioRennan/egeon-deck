import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

/// O Noise do lado do celular, que sempre começa a conversa: `IKpsk2` no
/// pareamento e `KK` nas sessões (decisão 138). Do outro lado está o `snow`, no
/// core; os vetores de `fixtures/remote/noise.json`, gerados por ele, são a
/// prova de que os dois batem.
class NoiseHandshake {
  NoiseHandshake._(
    String name, {
    required this._private,
    required this._remote,
    required Uint8List prologue,
    required this._ephemeral,
    this._secret,
  }) : _hash = _digest(ascii.encode(name)) {
    _chain = _hash;
    _mixHash(prologue);
  }

  /// O celular já leu a chave do computador no QR; o segredo do QR entra como
  /// chave pré-compartilhada.
  static Future<NoiseHandshake> pairing({
    required Uint8List private,
    required Uint8List remote,
    required Uint8List prologue,
    required Uint8List secret,
    Uint8List? ephemeral,
  }) async {
    final it = NoiseHandshake._(
      'Noise_IKpsk2_25519_ChaChaPoly_BLAKE2s',
      private: private,
      remote: remote,
      prologue: prologue,
      ephemeral: ephemeral ?? randomKey(),
      secret: secret,
    );
    it._mixHash(remote);
    return it;
  }

  /// As duas pontas já se conhecem.
  static Future<NoiseHandshake> session({
    required Uint8List private,
    required Uint8List remote,
    required Uint8List prologue,
    Uint8List? ephemeral,
  }) async {
    final it = NoiseHandshake._(
      'Noise_KK_25519_ChaChaPoly_BLAKE2s',
      private: private,
      remote: remote,
      prologue: prologue,
      ephemeral: ephemeral ?? randomKey(),
    );
    it
      .._mixHash(await noisePublic(private))
      .._mixHash(remote);
    return it;
  }

  final Uint8List _private;
  final Uint8List _remote;
  final Uint8List _ephemeral;

  /// Só no pareamento.
  final Uint8List? _secret;

  Uint8List _hash;
  late Uint8List _chain;
  NoiseCipher? _cipher;

  /// A primeira mensagem: `e, es, s, ss` no pareamento; `e, es, ss` na sessão.
  Future<Uint8List> first() async {
    final out = BytesBuilder();
    final public = await noisePublic(_ephemeral);
    out.add(public);
    _mixHash(public);
    // Com chave pré-compartilhada, o Noise mistura também a efêmera.
    if (_secret != null) _mixKey(public);
    _mixKey(await _exchange(_ephemeral, _remote));
    if (_secret != null) out.add(_seal(await noisePublic(_private)));
    _mixKey(await _exchange(_private, _remote));
    out.add(_seal(Uint8List(0)));
    return out.takeBytes();
  }

  /// A resposta do computador: `e, ee, se` (e a `psk` no pareamento). Lança
  /// [NoiseBroken] se quem responde não é ele.
  Future<NoiseTunnel> finish(Uint8List answer) async {
    if (answer.length != 48) throw const NoiseBroken();
    final public = Uint8List.sublistView(answer, 0, 32);
    _mixHash(public);
    final secret = _secret;
    if (secret != null) _mixKey(public);
    _mixKey(await _exchange(_ephemeral, public));
    _mixKey(await _exchange(_private, public));
    if (secret != null) {
      final [chain, hash, key] = _expand(secret, 3);
      _chain = chain;
      _mixHash(hash);
      _cipher = NoiseCipher(key);
    }
    _open(Uint8List.sublistView(answer, 32));
    final [up, down] = _expand(Uint8List(0), 2);
    return NoiseTunnel(NoiseCipher(up), NoiseCipher(down));
  }

  void _mixHash(List<int> data) => _hash = _digest([..._hash, ...data]);

  void _mixKey(Uint8List input) {
    final [chain, key] = _expand(input, 2);
    _chain = chain;
    _cipher = NoiseCipher(key);
  }

  Uint8List _seal(Uint8List plain) {
    final sealed = _cipher!.seal(plain, aad: _hash);
    _mixHash(sealed);
    return sealed;
  }

  void _open(Uint8List sealed) {
    _cipher!.open(sealed, aad: _hash);
    _mixHash(sealed);
  }

  List<Uint8List> _expand(Uint8List input, int count) {
    final seed = _mac(_chain, input);
    final out = <Uint8List>[];
    for (var i = 1; i <= count; i++) {
      out.add(_mac(seed, [...?out.lastOrNull, i]));
    }
    return out;
  }

  /// A troca que dá zero é uma chave de fachada: aceitá-la daria a quem a
  /// mandou uma sessão com chave conhecida.
  static Future<Uint8List> _exchange(
    Uint8List private,
    Uint8List remote,
  ) async {
    final shared = await const DartX25519().sharedSecretKey(
      keyPair: SimpleKeyPairData(
        private,
        publicKey: SimplePublicKey(
          await noisePublic(private),
          type: KeyPairType.x25519,
        ),
        type: KeyPairType.x25519,
      ),
      remotePublicKey: SimplePublicKey(remote, type: KeyPairType.x25519),
    );
    final bytes = Uint8List.fromList(await shared.extractBytes());
    if (bytes.every((byte) => byte == 0)) throw const NoiseBroken();
    return bytes;
  }

  static Uint8List _digest(List<int> data) => Uint8List.fromList(
    (const DartBlake2s().newHashSink()
          ..add(data)
          ..close())
        .hashSync()
        .bytes,
  );

  /// HMAC feito aqui: o `DartHmac` sobre o BLAKE2s do `cryptography` 2.9.0 não
  /// dá o valor da RFC 2104, e o computador recusaria a primeira mensagem. A
  /// chave tem sempre 32 bytes, menos que o bloco.
  static Uint8List _mac(List<int> key, List<int> data) {
    List<int> pad(int mask) => [
      for (var i = 0; i < 64; i++) i < key.length ? key[i] ^ mask : mask,
    ];
    return _digest([
      ...pad(0x5c),
      ..._digest([...pad(0x36), ...data]),
    ]);
  }
}

/// As duas direções da conversa.
class NoiseTunnel {
  const NoiseTunnel(this.up, this.down);

  final NoiseCipher up;
  final NoiseCipher down;
}

/// Uma direção: a mensagem repetida, trocada ou tirada pelo relay não abre.
class NoiseCipher {
  NoiseCipher(List<int> key) : _key = SecretKeyData(key);

  static const _chacha = DartChacha20.poly1305Aead();
  static const _tag = 16;

  final SecretKeyData _key;
  var _count = 0;

  Uint8List _nonce() {
    final nonce = Uint8List(12);
    ByteData.sublistView(nonce).setUint64(4, _count++, Endian.little);
    return nonce;
  }

  Uint8List seal(List<int> plain, {List<int> aad = const []}) {
    final state = _chacha.newState()
      ..initializeSync(
        isEncrypting: true,
        secretKey: _key,
        nonce: _nonce(),
        aad: aad,
      );
    final body = state.convertSync(plain, expectedMac: null);
    return Uint8List.fromList([...body, ...state.mac.bytes]);
  }

  Uint8List open(Uint8List sealed, {List<int> aad = const []}) {
    if (sealed.length < _tag) throw const NoiseBroken();
    final end = sealed.length - _tag;
    final state = _chacha.newState()
      ..initializeSync(
        isEncrypting: false,
        secretKey: _key,
        nonce: _nonce(),
        aad: aad,
      );
    try {
      return Uint8List.fromList(
        state.convertSync(
          Uint8List.sublistView(sealed, 0, end),
          expectedMac: Mac(Uint8List.sublistView(sealed, end)),
        ),
      );
    } on SecretBoxAuthenticationError {
      throw const NoiseBroken();
    }
  }
}

/// A mensagem não abre: não é de quem diz ser, ou foi mexida no caminho.
class NoiseBroken implements Exception {
  const NoiseBroken();

  @override
  String toString() => 'NoiseBroken';
}

Future<Uint8List> noisePublic(Uint8List private) async {
  final pair = await const DartX25519().newKeyPairFromSeed(private);
  return Uint8List.fromList((await pair.extractPublicKey()).bytes);
}

Uint8List randomKey() =>
    Uint8List.fromList(SecretKeyData.random(length: 32).bytes);
