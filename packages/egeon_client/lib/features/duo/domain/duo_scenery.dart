import 'entities/duo.dart';

/// As sete cenas do rosto (decisão 156), pelo que ele está fazendo.
enum DuoScenery {
  still('parado'),
  listening('ouvindo'),
  thinking('pensando'),
  speaking('falando'),
  working('trabalhando'),
  waiting('esperando'),
  trouble('problema');

  const DuoScenery(this.id);

  /// O nome da cena no design system.
  final String id;

  /// O que você faz com ele agora ([listens], ele ouve; [speaks], responde)
  /// passa na frente do que ele faz sozinho.
  static DuoScenery of(Duo duo, {bool listens = false, bool speaks = false}) {
    if (listens) return listening;
    if (duo.thinking) return thinking;
    if (speaks) return speaking;
    if (duo.held) return still;
    return switch (duo.doing) {
      DuoDoing.idle => still,
      DuoDoing.listing ||
      DuoDoing.calling ||
      DuoDoing.following ||
      DuoDoing.checking ||
      DuoDoing.sendingBack => working,
      DuoDoing.waitingYou || DuoDoing.delivered => waiting,
      DuoDoing.stuck => trouble,
    };
  }
}
