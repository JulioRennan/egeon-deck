/// O que saiu do pedido de biometria.
enum OwnerAnswer {
  yes,

  /// Cancelou ou errou: dá para tentar de novo.
  no,

  /// O celular não tem senha nenhuma: não há o que conferir.
  noPassword,
}

/// Quem está com o celular é o dono dele?
abstract interface class OwnerCheck {
  /// [reason] é o que o sistema mostra no pedido.
  Future<OwnerAnswer> ask(String reason);
}
