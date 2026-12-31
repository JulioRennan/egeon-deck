import 'canvas_card.dart';
import 'edge_link.dart';

/// Para onde corre a conversa numa ligação: de quem falou para quem ainda não
/// respondeu.
enum EdgeTraffic {
  aToB,
  bToA;

  /// As ligações com conversa em curso; as outras ficam paradas. Os dois
  /// esperando um pelo outro: vale o sentido de `a`.
  static Map<EdgeLink, EdgeTraffic> of(
    List<EdgeLink> links,
    List<CanvasCard> cards,
  ) {
    final talking = {
      for (final card in cards)
        if (card.activity.talkingTo.isNotEmpty)
          card.id: card.activity.talkingTo.toSet(),
    };
    if (talking.isEmpty) return const {};
    final address = {for (final card in cards) card.id: card.address};
    return {
      for (final link in links)
        if (talking[link.a]?.contains(address[link.b]) ?? false)
          link: aToB
        else if (talking[link.b]?.contains(address[link.a]) ?? false)
          link: bToA,
    };
  }
}
