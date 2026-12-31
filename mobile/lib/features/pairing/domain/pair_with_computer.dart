import 'dart:convert';

import '../../../core/adapters/noise.dart';
import '../../../core/adapters/relay_link.dart';
import '../../../core/domain/entities/paired_computer.dart';
import '../../../core/domain/entities/pairing_code.dart';
import '../../../core/domain/errors/remote_trouble.dart';
import '../../../core/domain/repository/device_vault.dart';

/// Usa o código do QR: prova ao relay que o leu, mostra a chave deste celular
/// ao computador e espera alguém aceitar lá.
class PairWithComputer {
  const PairWithComputer(this._vault, {required this.deviceName});

  final DeviceVault _vault;
  final String deviceName;

  /// Mais que os 2 minutos do código: quem decide o fim é o computador.
  static const _patience = Duration(seconds: 150);

  /// Lança [RemoteTrouble]. [onAsking] avisa que agora é com o computador.
  Future<PairedComputer> call(
    PairingCode code, {
    required void Function(String computer) onAsking,
  }) async {
    final RelayLink link;
    try {
      link = await RelayLink.dial(
        relay: code.relay,
        room: code.room,
        key: code.key,
        keys: await _vault.keys(),
        deviceName: deviceName,
        code: code,
      );
    } on RemoteTrouble catch (trouble) {
      // No simulador o relay de dentro do computador atende; num celular, não.
      if (trouble == RemoteTrouble.offline && code.isRelayInside) {
        throw RemoteTrouble.relayInside;
      }
      rethrow;
    }
    try {
      onAsking(link.computer);
      final answer = await link.next().timeout(_patience);
      if (answer == null) throw RelayLink.troubleOf(link.closeCode);
      if (jsonDecode(utf8.decode(answer)) != 'paired') {
        throw RemoteTrouble.declined;
      }
    } on RemoteTrouble {
      rethrow;
    } on NoiseBroken {
      throw RemoteTrouble.impostor;
    } on Object {
      throw RemoteTrouble.codeRefused;
    } finally {
      await link.close();
    }
    final computer = PairedComputer(
      name: link.computer,
      relay: code.relay,
      room: code.room,
      key: code.key,
    );
    await _vault.remember(computer);
    return computer;
  }
}
