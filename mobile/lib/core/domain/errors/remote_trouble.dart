/// Por que não há conversa com o computador, no que a tela pode dizer.
enum RemoteTrouble implements Exception {
  /// Sem internet, ou o relay fora do ar.
  offline('Sem conexão com o relay', 'Confira a internet do celular.'),

  /// O relay responde, mas o computador não está lá.
  away(
    'O computador não está no ar',
    'Ele precisa estar ligado, acordado e com o Egeon aberto.',
  ),
  revoked(
    'Este celular não tem mais acesso',
    'O acesso foi revogado no computador. Para voltar, leia outro código.',
  ),

  /// O computador pediu para este aparelho sair.
  dismissed(
    'O computador encerrou a conexão',
    'Você pode conectar de novo quando quiser.',
  ),
  crowded(
    'Aparelhos demais conectados',
    'Este computador já tem o máximo de aparelhos no relay. Desconecte um deles.',
  ),
  dailyLimit(
    'O tráfego de hoje acabou',
    'O relay público tem um limite por dia. Com um relay próprio, o limite é seu.',
  ),
  relayFull(
    'O relay está cheio',
    'Tente daqui a pouco, ou use um relay próprio.',
  ),
  codeRefused(
    'O código não vale mais',
    'Ele vale por 2 minutos e uma vez só. Gere outro no computador.',
  ),

  /// O código é de um relay que só existe dentro do computador.
  relayInside(
    'O celular não alcança este relay',
    'O relay deste código só existe dentro do computador. Troque o endereço '
        'em Configurações › Acesso remoto, no computador, e gere outro código.',
  ),
  tooManyTries(
    'Tentativas demais',
    'Espere um pouco antes de tentar parear de novo.',
  ),
  declined(
    'O computador não aceitou',
    'Alguém recusou este celular na tela do computador.',
  ),

  /// Quem respondeu não tem a chave do computador.
  impostor(
    'Não deu para confirmar o computador',
    'A chave de quem respondeu não é a do seu computador.',
  ),
  outdated(
    'Versões diferentes',
    'Atualize o Egeon no computador e no celular.',
  );

  const RemoteTrouble(this.title, this.hint);

  final String title;
  final String hint;

  /// Tentar de novo sozinho não resolve: espera um gesto.
  bool get isFinal => switch (this) {
    revoked || dismissed || impostor || outdated => true,
    _ => false,
  };
}
