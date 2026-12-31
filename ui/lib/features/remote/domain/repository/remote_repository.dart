import '../entities/remote_access.dart';

abstract interface class RemoteRepository {
  Stream<RemoteAccess> watch();

  /// Muda só o que vier. [relay] vazio volta ao padrão; [accessKey] vazia tira
  /// a chave.
  Future<void> change({
    bool? enabled,
    String? relay,
    String? accessKey,
    bool? keepAwake,
  });

  /// Responde quando o relay atendeu; recusa com o motivo.
  Future<void> test(String relay, {String? accessKey});

  /// Põe um código novo na tela, ou o tira.
  Future<void> pair({required bool on});

  /// A resposta a quem leu o código.
  Future<void> confirm({required bool accept});

  /// [name] vazio volta ao nome que o aparelho se dá.
  Future<void> rename(String device, String name);

  /// O aparelho sai da lista e não volta sem outro código.
  Future<void> revoke(String device);

  /// Derruba a conexão de agora; o aparelho segue pareado.
  Future<void> disconnect(String device);
}
